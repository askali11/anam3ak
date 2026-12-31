-- Inscription par e-mail et mot de passe, vérifiée par un code à 6 chiffres reçu par e-mail.
-- En mode essai, rien n'est vérifié : ces comptes sont marqués et ne comptent plus comme vérifiés une fois l'essai arrêté.
-- À arrêter avant l'ouverture au public (Administration, Réglages) : les vérifications reprennent aussitôt.

alter table public.reglages add column essai boolean not null default false;

-- numero_ok() dit si le numéro est vraiment vérifié ; compte_ok() dit si le compte a accès au site.
create function public.compte_ok(p_compte uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select (exists (select 1 from public.profils where id = p_compte) and (select essai from public.reglages)) or public.numero_ok(p_compte)
    or exists (select 1 from auth.users u where u.id = p_compte and nullif(u.email, '') is not null and u.email_confirmed_at is not null
      and coalesce(u.raw_app_meta_data ->> 'essai', '') <> 'true');
$$;

create or replace function public.compte_verifie() returns boolean
language sql stable security definer set search_path = '' as $$
  select (public.est_admin() or public.compte_ok(auth.uid()))
    and not exists (select 1 from public.profils where id = auth.uid() and bloque);
$$;

create or replace function public.artisan_concerne(p_demande uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select a.id from public.demandes d
  join public.artisans a on a.metier = d.metier and a.ville = d.ville and a.user_id = auth.uid() and a.statut = 'valide'
  join public.profils c on c.id = d.client_id and not c.bloque
  where d.id = p_demande and d.etape = 'publiee' and d.client_id <> auth.uid() and public.compte_ok(c.id) and public.compte_verifie();
$$;

create or replace function public.admin_demandes(p_exemples boolean default false) returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select d.*, c.nom as client, c.telephone as client_tel, public.compte_ok(c.id) as client_verifie, a.nom as artisan, ap.telephone as artisan_tel, c.exemple,
      (select count(*)::int from public.reponses r where r.demande_id = d.id) as reponses
    from public.demandes d join public.profils c on c.id = d.client_id
    left join public.artisans a on a.id = d.artisan_id left join public.profils ap on ap.id = a.user_id
    where p_exemples or not c.exemple order by d.cree_le desc limit 1000) x);
end $$;

create or replace function public.admin_comptes(p_exemples boolean default false) returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select p.id, p.nom, p.telephone, p.bloque, p.exemple, p.cree_le, u.email, public.compte_ok(p.id) as tel_verifie, a.metier as artisan,
      exists (select 1 from public.codes_numero c where c.compte = p.id and c.expire_le > now() and c.essais < 5) as code_envoye,
      exists (select 1 from public.administrateurs where user_id = p.id) as admin,
      (select count(*)::int from public.demandes where client_id = p.id) as demandes,
      (select count(*)::int from public.parrainages where parrain_id = p.id and valide_le is not null) as filleuls,
      public.trophee_de(p.id) as trophee
    from public.profils p join auth.users u on u.id = p.id left join public.artisans a on a.user_id = p.id
    where p_exemples or not p.exemple order by p.cree_le desc limit 2000) x);
end $$;

create function public.admin_essai(p_actif boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  update public.reglages set essai = coalesce(p_actif, false) where seul;
  perform public.noter_journal(case when p_actif then 'Mode essai activé' else 'Mode essai arrêté' end, '');
end $$;

-- La fonction « inscription » ne crée des comptes sans vérification qu'en mode essai, et 30 par heure au plus.
create function public.essai_ouvert() returns boolean
language sql stable security definer set search_path = '' as $$
  select (select essai from public.reglages) and (select count(*) < 30 from auth.users where created_at > now() - interval '1 hour');
$$;

-- Les comptes créés par e-mail pourront aussi vérifier leur numéro par message WhatsApp.
create or replace function public.code_a_envoyer() returns text
language plpgsql security definer set search_path = '' as $$
declare v_code text;
begin
  if (select numero_whatsapp from public.reglages) is null or public.compte_ok(auth.uid())
    or not exists (select 1 from public.profils where id = auth.uid() and not bloque) then return null; end if;
  v_code := (('x' || substr(md5(gen_random_uuid()::text || gen_random_uuid()::text), 1, 8))::bit(32)::bigint % 900000 + 100000)::text;
  insert into public.codes_a_envoyer as c values (auth.uid(), v_code, now() + interval '24 hours')
    on conflict (compte) do update set code = case when c.expire_le > now() + interval '1 hour' then c.code else excluded.code end,
      expire_le = case when c.expire_le > now() + interval '1 hour' then c.expire_le else excluded.expire_le end
    returning code into v_code;
  return v_code;
end $$;

create or replace function public.message_whatsapp_recu(p_numero text, p_texte text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare v_comptes uuid[];
begin
  with x as (delete from public.codes_a_envoyer c using public.profils p
    where p.id = c.compte and not p.bloque and c.expire_le > now()
      and ltrim(p.telephone, '+') = p_numero and p_texte ~ ('(^|[^0-9])' || c.code || '([^0-9]|$)')
    returning c.compte) select array_agg(compte) into v_comptes from x;
  if v_comptes is null then return false; end if;
  update public.profils set numero_verifie = true where id = any (v_comptes);
  delete from public.codes_numero where compte = any (v_comptes);
  return true;
end $$;

revoke all on function public.compte_ok(uuid), public.admin_essai(boolean), public.essai_ouvert() from public, anon, authenticated;
grant execute on function public.admin_essai(boolean) to authenticated;
grant execute on function public.essai_ouvert() to service_role;

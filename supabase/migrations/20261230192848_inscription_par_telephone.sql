-- Inscription par numéro WhatsApp et mot de passe, sans e-mail.
-- Le numéro est vérifié par un code à 6 chiffres :
--   envoi automatique (reglages.whatsapp vrai) : Supabase crée et compare le code ;
--   envoi à la main (faux) : l'administrateur crée le code, l'envoie depuis son WhatsApp, et la personne le tape sur le site.

alter table public.profils add column numero_verifie boolean not null default false;
alter table public.reglages add column whatsapp_depuis timestamptz;

create table public.codes_numero (
  compte uuid primary key references public.profils (id) on delete cascade,
  code text not null,
  essais int not null default 0,
  expire_le timestamptz not null
);
alter table public.codes_numero enable row level security;
revoke all on public.codes_numero from public, anon, authenticated;

-- Un numéro confirmé par Supabase ne compte que depuis l'activation de l'envoi automatique :
-- avant, Supabase accepte les numéros sans les contrôler.
create function public.numero_ok(p_compte uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profils where id = p_compte and numero_verifie)
    or exists (select 1 from auth.users u, public.reglages r where u.id = p_compte and r.whatsapp and u.phone_confirmed_at >= r.whatsapp_depuis);
$$;

create or replace function public.compte_verifie() returns boolean
language sql stable security definer set search_path = '' as $$
  select (public.est_admin() or public.numero_ok(auth.uid()))
    and not exists (select 1 from public.profils where id = auth.uid() and bloque);
$$;

create or replace function public.refuser_compte_bloque() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.profils where id = auth.uid() and bloque) then
    raise exception 'Votre compte est bloqué. Contactez Anam3ak';
  end if;
  if auth.uid() is not null and not public.compte_verifie() then
    raise exception 'Vérifiez d''abord votre numéro WhatsApp';
  end if;
  return new;
end $$;

-- Changer de numéro à la main annule la vérification.
create or replace function public.garder_numero_verifie() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_tel text;
begin
  select '+' || ltrim(phone, '+') into v_tel from auth.users where id = new.id and nullif(phone, '') is not null;
  if v_tel is not null then new.telephone := v_tel; end if;
  if tg_op = 'UPDATE' and new.telephone <> old.telephone then new.numero_verifie := false; end if;
  return new;
end $$;

create function public.admin_code_numero(p_compte uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare v_code text; v_nom text;
begin
  perform public.exiger_admin();
  select nom into v_nom from public.profils where id = p_compte and not bloque;
  if v_nom is null then raise exception 'Compte introuvable ou bloqué'; end if;
  if public.numero_ok(p_compte) then raise exception 'Ce numéro est déjà vérifié'; end if;
  v_code := (('x' || substr(md5(gen_random_uuid()::text || gen_random_uuid()::text), 1, 8))::bit(32)::bigint % 900000 + 100000)::text;
  insert into public.codes_numero values (p_compte, v_code, 0, now() + interval '24 hours')
    on conflict (compte) do update set code = excluded.code, essais = 0, expire_le = excluded.expire_le;
  perform public.noter_journal('Code WhatsApp créé', v_nom);
  return v_code;
end $$;

-- Renvoie « ok », « faux » ou « expire ». Pas d'erreur SQL ici : elle annulerait le compte des essais.
create function public.verifier_numero(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare v public.codes_numero;
begin
  update public.codes_numero set essais = essais + 1 where compte = auth.uid() returning * into v;
  if v.compte is null or v.expire_le < now() or v.essais > 5 then return 'expire'; end if;
  if v.code is distinct from trim(p_code) then return 'faux'; end if;
  update public.profils set numero_verifie = true where id = auth.uid();
  delete from public.codes_numero where compte = auth.uid();
  return 'ok';
end $$;

create or replace function public.admin_comptes(p_exemples boolean default false) returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select p.id, p.nom, p.telephone, p.bloque, p.exemple, p.cree_le, u.email, public.numero_ok(p.id) as tel_verifie, a.metier as artisan,
      exists (select 1 from public.codes_numero c where c.compte = p.id and c.expire_le > now() and c.essais < 5) as code_envoye,
      exists (select 1 from public.administrateurs where user_id = p.id) as admin,
      (select count(*)::int from public.demandes where client_id = p.id) as demandes,
      (select count(*)::int from public.parrainages where parrain_id = p.id and valide_le is not null) as filleuls,
      public.trophee_de(p.id) as trophee
    from public.profils p join auth.users u on u.id = p.id left join public.artisans a on a.user_id = p.id
    where p_exemples or not p.exemple order by p.cree_le desc limit 2000) x);
end $$;

create or replace function public.admin_whatsapp(p_actif boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  -- À l'arrêt, les numéros déjà vérifiés par Supabase le restent.
  if not p_actif then update public.profils set numero_verifie = true where not numero_verifie and public.numero_ok(id); end if;
  update public.reglages set whatsapp = p_actif, whatsapp_depuis = case when p_actif then now() end where seul;
  perform public.noter_journal(case when p_actif then 'Envoi automatique des codes activé' else 'Envoi automatique des codes arrêté' end, '');
end $$;

revoke all on function public.numero_ok(uuid), public.admin_code_numero(uuid), public.verifier_numero(text) from public, anon, authenticated;
grant execute on function public.admin_code_numero(uuid), public.verifier_numero(text) to authenticated;

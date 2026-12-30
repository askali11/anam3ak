-- Nouveau fonctionnement : le client publie son besoin, les artisans du métier et de la ville répondent
-- avec leur prix, et le client choisit. Les téléphones ne s'échangent qu'après ce choix.

-- ---------- Demandes ----------
update public.demandes set etape = 'publiee', artisan_id = null where etape = 'artisan_choisi';
alter table public.demandes drop constraint demandes_etape_check;
alter table public.demandes add constraint demandes_etape_check check (etape in ('publiee','acceptee','terminee','notee'));
alter table public.demandes add column budget_dh integer check (budget_dh between 1 and 10000000);
grant insert (budget_dh) on public.demandes to authenticated;

-- L'administrateur n'a pas à vérifier son propre numéro.
create or replace function public.numero_ok(p_compte uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profils where id = p_compte and numero_verifie)
    or exists (select 1 from public.administrateurs where user_id = p_compte)
    or exists (select 1 from auth.users u, public.reglages r where u.id = p_compte and r.whatsapp and u.phone_confirmed_at >= r.whatsapp_depuis);
$$;

-- Une demande peut être écrite avant la vérification du numéro : les artisans ne la voient qu'après.
create or replace function public.refuser_compte_bloque() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.profils where id = auth.uid() and bloque) then
    raise exception 'Votre compte est bloqué. Contactez Anam3ak';
  end if;
  if tg_table_name = 'demandes' then
    if tg_op = 'INSERT' and auth.uid() is not null
      and (select count(*) from public.demandes where client_id = auth.uid() and etape = 'publiee') >= 10 then
      raise exception 'Vous avez déjà 10 demandes ouvertes. Supprimez-en une avant d''en publier une autre';
    end if;
  elsif auth.uid() is not null and not public.compte_verifie() then
    raise exception 'Vérifiez d''abord votre numéro WhatsApp';
  end if;
  return new;
end $$;

-- ---------- Réponses ----------
create table public.reponses (
  demande_id uuid not null references public.demandes (id) on delete cascade,
  artisan_id uuid not null references public.artisans (id) on delete cascade,
  prix_dh integer check (prix_dh between 1 and 10000000), -- vide : prix à voir sur place
  message text not null check (char_length(message) between 3 and 500),
  cree_le timestamptz not null default now(),
  primary key (demande_id, artisan_id)
);
create index reponses_artisan on public.reponses (artisan_id);
alter table public.reponses enable row level security;
revoke all on public.reponses from public, anon, authenticated;
grant select on public.reponses to authenticated;
create policy "lire les réponses à mes demandes" on public.reponses for select to authenticated using (
  exists (select 1 from public.demandes d where d.id = demande_id and d.client_id = (select auth.uid())));

-- Les artisans passent par demandes_pour_moi(), qui ne montre ni le nom complet ni l'identifiant du client.
drop policy "lire les demandes qui me concernent" on public.demandes;
create policy "lire mes demandes" on public.demandes for select to authenticated using (client_id = (select auth.uid()));
drop function public.choisir_artisan(uuid, uuid);
drop function public.repondre_demande(uuid, boolean);
drop function public.est_artisan_pour(text, text);
drop function public.est_mon_profil_artisan(uuid);

-- La fiche de la personne connectée, si elle peut répondre à cette demande.
create function public.artisan_concerne(p_demande uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select a.id from public.demandes d
  join public.artisans a on a.metier = d.metier and a.ville = d.ville and a.user_id = auth.uid() and a.statut = 'valide'
  join public.profils c on c.id = d.client_id and not c.bloque
  where d.id = p_demande and d.etape = 'publiee' and d.client_id <> auth.uid() and public.numero_ok(c.id) and public.compte_verifie();
$$;

create function public.demandes_pour_moi() returns json
language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(x order by x.cree_le desc), '[]') from (
    select d.id, d.metier, d.ville, d.secteur, d.quartier, d.description, d.delai, d.budget_dh, d.cree_le, public.nom_court(c.nom) as client,
      (select count(*)::int from public.reponses r where r.demande_id = d.id) as reponses, m.prix_dh as mon_prix, m.message as mon_message,
      case when d.artisan_id = a.id then 'choisi' when d.etape <> 'publiee' then 'perdue' when m.artisan_id is not null then 'repondu' else 'ouverte' end as etat, d.etape
    from public.artisans a
    join public.demandes d on d.metier = a.metier and d.ville = a.ville or d.artisan_id = a.id
      or exists (select 1 from public.reponses r where r.demande_id = d.id and r.artisan_id = a.id)
    join public.profils c on c.id = d.client_id
    left join public.reponses m on m.demande_id = d.id and m.artisan_id = a.id
    where a.user_id = auth.uid() and (d.artisan_id = a.id or m.artisan_id is not null or public.artisan_concerne(d.id) is not null)
    order by d.cree_le desc limit 100) x;
$$;

create function public.repondre(p_demande uuid, p_prix int, p_message text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_artisan uuid;
begin
  perform 1 from public.demandes where id = p_demande for share;
  v_artisan := public.artisan_concerne(p_demande);
  if v_artisan is null then raise exception 'Cette demande n''est plus ouverte'; end if;
  insert into public.reponses (demande_id, artisan_id, prix_dh, message) values (p_demande, v_artisan, p_prix, trim(p_message))
    on conflict (demande_id, artisan_id) do update set prix_dh = excluded.prix_dh, message = excluded.message;
end $$;

create function public.retirer_reponse(p_demande uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.reponses r using public.artisans a, public.demandes d
    where r.demande_id = p_demande and a.id = r.artisan_id and a.user_id = auth.uid() and d.id = r.demande_id and d.etape = 'publiee';
  if not found then raise exception 'Cette réponse ne peut plus être retirée'; end if;
end $$;

create function public.choisir_reponse(p_demande uuid, p_artisan uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.compte_verifie() then raise exception 'Vérifiez d''abord votre numéro WhatsApp'; end if;
  update public.demandes d set artisan_id = p_artisan, etape = 'acceptee'
    where d.id = p_demande and d.client_id = auth.uid() and d.etape = 'publiee'
      and exists (select 1 from public.reponses r join public.artisans a on a.id = r.artisan_id
        where r.demande_id = d.id and r.artisan_id = p_artisan and a.statut = 'valide');
  if not found then raise exception 'Cet artisan n''est plus disponible pour cette demande'; end if;
end $$;

-- Le client ou l'artisan choisi revient en arrière : la demande est de nouveau ouverte aux autres.
create function public.annuler_accord(p_demande uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_artisan uuid;
begin
  select d.artisan_id into v_artisan from public.demandes d join public.artisans a on a.id = d.artisan_id
    where d.id = p_demande and d.etape = 'acceptee' and auth.uid() in (d.client_id, a.user_id) for update of d;
  if v_artisan is null then raise exception 'Cette demande ne peut plus être modifiée'; end if;
  update public.demandes set etape = 'publiee', artisan_id = null where id = p_demande;
  delete from public.reponses where demande_id = p_demande and artisan_id = v_artisan;
end $$;

create or replace function public.terminer_demande(p_demande uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.demandes set etape = 'terminee', terminee_le = now()
    where id = p_demande and client_id = auth.uid() and etape = 'acceptee' and artisan_id is not null;
  if not found then raise exception 'Choisissez d''abord un artisan'; end if;
end $$;

-- ---------- Administration ----------
create or replace function public.admin_resume() returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return json_build_object(
    'a_verifier', (select count(*) from public.artisans where statut = 'en_attente' and not exemple),
    'en_ligne', (select count(*) from public.artisans where statut = 'valide' and not exemple),
    'comptes', (select count(*) from public.profils where not exemple),
    'comptes_7j', (select count(*) from public.profils where not exemple and cree_le > now() - interval '7 days'),
    'demandes', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple),
    'demandes_7j', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple and d.cree_le > now() - interval '7 days'),
    'sans_reponse', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple and d.etape = 'publiee'
      and not exists (select 1 from public.reponses r where r.demande_id = d.id)),
    'ouvertes', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple and d.etape = 'publiee'),
    'exemples', (select count(*) from public.artisans where exemple),
    'manques', (select coalesce(json_agg(x), '[]') from (
      select d.metier, d.ville, count(*)::int as nombre from public.demandes d join public.profils p on p.id = d.client_id
      where not p.exemple and d.etape = 'publiee' and not exists (select 1 from public.artisans a
        where a.metier = d.metier and a.ville = d.ville and a.statut = 'valide' and not a.exemple)
      group by d.metier, d.ville order by count(*) desc limit 10) x));
end $$;

create or replace function public.admin_demandes(p_exemples boolean default false) returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select d.*, c.nom as client, c.telephone as client_tel, public.numero_ok(c.id) as client_verifie, a.nom as artisan, ap.telephone as artisan_tel, c.exemple,
      (select count(*)::int from public.reponses r where r.demande_id = d.id) as reponses
    from public.demandes d join public.profils c on c.id = d.client_id
    left join public.artisans a on a.id = d.artisan_id left join public.profils ap on ap.id = a.user_id
    where p_exemples or not c.exemple order by d.cree_le desc limit 1000) x);
end $$;

create or replace function public.admin_liberer_demande(p_demande uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_artisan uuid; v_d public.demandes;
begin
  perform public.exiger_admin();
  select artisan_id into v_artisan from public.demandes where id = p_demande and etape = 'acceptee' for update;
  if v_artisan is null then raise exception 'Seule une demande avec un artisan choisi peut être rouverte'; end if;
  update public.demandes set etape = 'publiee', artisan_id = null where id = p_demande returning * into v_d;
  delete from public.reponses where demande_id = p_demande and artisan_id = v_artisan;
  perform public.noter_journal('Demande rouverte', v_d.metier || ', ' || v_d.ville);
end $$;

-- ---------- Droits ----------
revoke all on function public.artisan_concerne(uuid), public.demandes_pour_moi(), public.repondre(uuid, int, text), public.retirer_reponse(uuid),
  public.choisir_reponse(uuid, uuid), public.annuler_accord(uuid) from public, anon, authenticated;
grant execute on function public.demandes_pour_moi(), public.repondre(uuid, int, text), public.retirer_reponse(uuid),
  public.choisir_reponse(uuid, uuid), public.annuler_accord(uuid) to authenticated;

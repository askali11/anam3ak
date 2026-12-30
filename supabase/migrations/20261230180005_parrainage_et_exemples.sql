-- Parrainage avec trophées, accord de l'artisan avant un chantier, et fiches d'exemple.

-- ---------- Fiches d'exemple (démonstration) ----------
alter table public.profils add column exemple boolean not null default false;
alter table public.artisans add column exemple boolean not null default false;

-- ---------- Accord de l'artisan ----------
-- Sans cet accord, un client pourrait inventer un chantier, le noter et valider un parrainage tout seul.
alter table public.demandes drop constraint demandes_etape_check;
alter table public.demandes add constraint demandes_etape_check
  check (etape in ('publiee','artisan_choisi','acceptee','terminee','notee'));

create or replace function public.choisir_artisan(p_demande uuid, p_artisan uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_exemple boolean;
begin
  select a.exemple into v_exemple from public.artisans a join public.demandes d on d.id = p_demande
    where a.id = p_artisan and a.statut = 'valide' and a.metier = d.metier and a.user_id <> d.client_id;
  if v_exemple is null then raise exception 'Cet artisan ne peut pas être choisi pour cette demande'; end if;
  -- Un artisan d'exemple accepte tout seul, pour pouvoir essayer le parcours.
  update public.demandes set artisan_id = p_artisan, etape = case when v_exemple then 'acceptee' else 'artisan_choisi' end
    where id = p_demande and client_id = auth.uid() and etape = 'publiee';
  if not found then raise exception 'Demande introuvable ou déjà attribuée'; end if;
end $$;

create function public.repondre_demande(p_demande uuid, p_accepte boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.demandes set
    etape = case when p_accepte then 'acceptee' else 'publiee' end,
    artisan_id = case when p_accepte then artisan_id end
  where id = p_demande and etape = 'artisan_choisi' and public.est_mon_profil_artisan(artisan_id);
  if not found then raise exception 'Demande introuvable ou déjà traitée'; end if;
end $$;

create or replace function public.terminer_demande(p_demande uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.demandes set etape = 'terminee', terminee_le = now()
    where id = p_demande and client_id = auth.uid() and etape = 'acceptee' and artisan_id is not null;
  if not found then raise exception 'L''artisan doit d''abord accepter la demande'; end if;
end $$;

-- ---------- Parrainage ----------
alter table public.profils add column code_parrainage text not null unique
  default upper(substr(md5(gen_random_uuid()::text), 1, 7));
alter table public.profils add column classement_visible boolean not null default false;

create table public.paliers (
  trophee text primary key,
  rang smallint not null unique,
  seuil integer not null unique check (seuil > 0)
);
insert into public.paliers values ('Bronze', 1, 1), ('Argent', 2, 3), ('Or', 3, 10), ('Diamant', 4, 25);

create table public.parrainages (
  filleul_id uuid primary key references public.profils (id) on delete cascade,
  parrain_id uuid not null references public.profils (id) on delete cascade,
  cree_le timestamptz not null default now(),
  valide_le timestamptz,
  check (filleul_id <> parrain_id)
);
create index parrainages_parrain on public.parrainages (parrain_id) where valide_le is not null;

create function public.trophee_de(p_user uuid) returns text
language sql stable security definer set search_path = '' as $$
  select trophee from public.paliers
  where seuil <= (select count(*) from public.parrainages where parrain_id = p_user and valide_le is not null)
  order by rang desc limit 1;
$$;

-- « Youssef Bennani » devient « Youssef B. »
create function public.nom_court(p_nom text) returns text
language sql immutable set search_path = '' as $$
  select case when position(' ' in trim(p_nom)) = 0 then trim(p_nom)
    else split_part(trim(p_nom), ' ', 1) || ' ' || upper(left(regexp_replace(trim(p_nom), '^.*\s', ''), 1)) || '.' end;
$$;

-- Vrai si le code a été accepté. Un seul parrain, dans les 7 jours après l'inscription.
create function public.ajouter_parrain(p_code text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare v_parrain uuid;
begin
  select id into v_parrain from public.profils where code_parrainage = upper(trim(p_code)) and not exemple;
  if v_parrain is null or v_parrain = auth.uid()
    or not exists (select 1 from public.profils where id = auth.uid() and cree_le > now() - interval '7 days')
    or exists (select 1 from public.parrainages where filleul_id = v_parrain and parrain_id = auth.uid())
    or exists (select 1 from public.demandes where client_id = auth.uid() and etape = 'notee')
    or exists (select 1 from public.artisans where user_id = auth.uid() and statut = 'valide')
  then return false; end if;
  insert into public.parrainages (filleul_id, parrain_id) values (auth.uid(), v_parrain) on conflict do nothing;
  return found;
end $$;

-- Validé quand le filleul client note son premier vrai chantier, fait par un autre artisan que son parrain.
create function public.valider_parrainage_client() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.parrainages p set valide_le = now()
  from public.demandes d, public.artisans a
  where d.id = new.demande_id and a.id = new.artisan_id and not a.exemple
    and p.filleul_id = d.client_id and p.valide_le is null and a.user_id <> p.parrain_id;
  return null;
end $$;
create trigger notes_parrainage after insert on public.notes
  for each row execute function public.valider_parrainage_client();

-- Validé aussi quand le filleul artisan est accepté par un administrateur.
create function public.valider_parrainage_artisan() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.statut = 'valide' and old.statut <> 'valide' then
    update public.parrainages set valide_le = now() where filleul_id = new.user_id and valide_le is null;
  end if;
  return null;
end $$;
create trigger artisans_parrainage after update of statut on public.artisans
  for each row execute function public.valider_parrainage_artisan();

create function public.mon_parrainage() returns table (code text, inscrits int, valides int, trophee text,
  prochain text, seuil int, visible boolean, peut_ajouter_parrain boolean)
language sql stable security definer set search_path = '' as $$
  with n as (select count(*)::int as inscrits, count(valide_le)::int as valides
    from public.parrainages where parrain_id = auth.uid())
  select p.code_parrainage, n.inscrits, n.valides, public.trophee_de(p.id), s.trophee, s.seuil, p.classement_visible,
    p.cree_le > now() - interval '7 days' and not exists (select 1 from public.parrainages where filleul_id = p.id)
  from public.profils p cross join n
  left join lateral (select trophee, seuil from public.paliers where seuil > n.valides order by rang limit 1) s on true
  where p.id = auth.uid();
$$;

-- Seules les personnes qui l'ont accepté apparaissent, sous leur nom court.
create view public.classement_parrains as
select public.nom_court(p.nom) as nom, count(*)::int as valides, public.trophee_de(p.id) as trophee, p.exemple
from public.profils p join public.parrainages r on r.parrain_id = p.id and r.valide_le is not null
where p.classement_visible
group by p.id
order by p.exemple, count(*) desc, min(r.valide_le)
limit 20;

-- ---------- Annuaire et administration ----------
create or replace view public.artisans_publics as
select a.id, a.nom, a.metier, a.ville, a.secteur, a.quartier, a.experience, a.deplacement_dh, a.presentation,
  a.identite_verifiee, a.metier_verifie, a.references_verifiees,
  n.nombre as chantiers_notes, n.qualite, n.ponctualite, n.prix_respecte, n.proprete,
  round(15 * a.identite_verifiee::int + 15 * a.metier_verifie::int + 10 * a.references_verifiees::int
    + 60 * coalesce((n.qualite + n.ponctualite + n.prix_respecte + n.proprete) / 4, 0) / 5 * least(1, n.nombre / 10.0))::int as score,
  a.exemple, public.trophee_de(a.user_id) as trophee
from public.artisans a
cross join lateral (
  select count(*) as nombre, avg(qualite) as qualite, avg(ponctualite) as ponctualite,
    avg(prix_respecte) as prix_respecte, avg(proprete) as proprete
  from public.notes where artisan_id = a.id
) n
where a.statut = 'valide';

create function public.artisans_a_verifier() returns table (id uuid, nom text, nom_complet text, telephone text, metier text,
  ville text, quartier text, experience smallint, presentation text, statut text,
  identite_verifiee boolean, metier_verifie boolean, references_verifiees boolean)
language sql stable security definer set search_path = '' as $$
  select a.id, a.nom, p.nom, p.telephone, a.metier, a.ville, coalesce(a.quartier, a.secteur), a.experience, a.presentation,
    a.statut, a.identite_verifiee, a.metier_verifie, a.references_verifiees
  from public.artisans a join public.profils p on p.id = a.user_id
  where public.est_admin() and not a.exemple
  order by a.statut <> 'en_attente', a.cree_le;
$$;

-- ---------- Droits ----------
alter table public.paliers enable row level security;
alter table public.parrainages enable row level security;
revoke all on public.paliers, public.parrainages, public.classement_parrains from public, anon, authenticated;
revoke all on all functions in schema public from public, anon;
revoke all on function public.trophee_de(uuid), public.nom_court(text), public.valider_parrainage_client(),
  public.valider_parrainage_artisan(), public.repondre_demande(uuid, boolean), public.ajouter_parrain(text),
  public.mon_parrainage(), public.artisans_a_verifier() from authenticated;

grant select on public.paliers, public.classement_parrains to anon, authenticated;
create policy "lire les paliers" on public.paliers for select to anon, authenticated using (true);
grant update (classement_visible) on public.profils to authenticated;
-- Une vue appelle ses fonctions avec les droits du visiteur : ces deux-là ne révèlent qu'un trophée et un nom court.
grant execute on function public.trophee_de(uuid), public.nom_court(text) to anon, authenticated;
grant execute on function public.repondre_demande(uuid, boolean), public.ajouter_parrain(text),
  public.mon_parrainage(), public.artisans_a_verifier() to authenticated;

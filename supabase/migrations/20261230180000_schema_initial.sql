-- Anam3ak : schéma initial
-- Principe : personne n'écrit directement une vérification, une étape ou une note.
-- Ces changements passent par des fonctions qui contrôlent qui a le droit de les faire.

-- ---------- Tables ----------

-- Coordonnées privées : visibles par leur propriétaire et les administrateurs.
create table public.profils (
  id uuid primary key references auth.users (id) on delete cascade,
  nom text not null check (char_length(nom) between 2 and 60),
  telephone text not null check (telephone ~ '^\+?[0-9]{9,15}$'),
  cree_le timestamptz not null default now()
);

create table public.administrateurs (
  user_id uuid primary key references auth.users (id) on delete cascade
);

create table public.artisans (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique default auth.uid() references public.profils (id) on delete cascade,
  nom text not null check (char_length(nom) between 2 and 40),
  metier text not null check (metier in ('Plombier','Électricien','Peintre','Menuisier','Maçon','Carreleur','Climatisation','Serrurier')),
  ville text not null check (ville in ('Agadir','Casablanca','Fès','Marrakech','Meknès','Oujda','Rabat','Tanger','Témara')),
  secteur text,
  quartier text,
  experience smallint not null default 0 check (experience between 0 and 60),
  deplacement_dh integer not null default 0 check (deplacement_dh between 0 and 5000),
  presentation text not null default '' check (char_length(presentation) <= 300),
  statut text not null default 'en_attente' check (statut in ('en_attente','valide','refuse')),
  identite_verifiee boolean not null default false,
  metier_verifie boolean not null default false,
  references_verifiees boolean not null default false,
  cree_le timestamptz not null default now()
);
create index artisans_recherche on public.artisans (ville, metier) where statut = 'valide';

create table public.demandes (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null default auth.uid() references public.profils (id) on delete cascade,
  artisan_id uuid references public.artisans (id) on delete set null,
  metier text not null check (metier in ('Plombier','Électricien','Peintre','Menuisier','Maçon','Carreleur','Climatisation','Serrurier')),
  ville text not null check (ville in ('Agadir','Casablanca','Fès','Marrakech','Meknès','Oujda','Rabat','Tanger','Témara')),
  secteur text,
  quartier text,
  description text not null check (char_length(description) between 3 and 500),
  delai text not null default 'Date à convenir' check (char_length(delai) <= 40),
  etape text not null default 'publiee' check (etape in ('publiee','artisan_choisi','terminee','notee')),
  cree_le timestamptz not null default now(),
  terminee_le timestamptz
);
create index demandes_client on public.demandes (client_id);
create index demandes_artisan on public.demandes (artisan_id);
create index demandes_ouvertes on public.demandes (ville, metier) where etape = 'publiee';

-- Une seule note par demande terminée.
create table public.notes (
  demande_id uuid primary key references public.demandes (id) on delete cascade,
  artisan_id uuid not null references public.artisans (id) on delete cascade,
  qualite smallint not null check (qualite between 1 and 5),
  ponctualite smallint not null check (ponctualite between 1 and 5),
  prix_respecte smallint not null check (prix_respecte between 1 and 5),
  proprete smallint not null check (proprete between 1 and 5),
  commentaire text not null default '' check (char_length(commentaire) <= 500),
  cree_le timestamptz not null default now()
);
create index notes_artisan on public.notes (artisan_id);

-- ---------- Fonctions d'aide ----------

create function public.est_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.administrateurs where user_id = auth.uid());
$$;

-- Vrai si la personne connectée est un artisan validé pour ce métier dans cette ville.
create function public.est_artisan_pour(p_metier text, p_ville text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.artisans
    where user_id = auth.uid() and statut = 'valide' and metier = p_metier and ville = p_ville);
$$;

create function public.est_mon_profil_artisan(p_artisan uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.artisans where id = p_artisan and user_id = auth.uid());
$$;

-- Un artisan validé qui change de nom ou de métier repasse en vérification.
create function public.revoir_artisan_modifie() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.metier <> old.metier then
    new.metier_verifie := false;
    new.references_verifiees := false;
    new.statut := 'en_attente';
  end if;
  if new.nom <> old.nom then
    new.identite_verifiee := false;
    new.statut := 'en_attente';
  end if;
  return new;
end $$;
create trigger artisans_modifies before update of nom, metier on public.artisans
  for each row execute function public.revoir_artisan_modifie();

-- ---------- Actions ----------

create function public.choisir_artisan(p_demande uuid, p_artisan uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.artisans a join public.demandes d on d.id = p_demande
    where a.id = p_artisan and a.statut = 'valide' and a.metier = d.metier and a.user_id <> d.client_id) then
    raise exception 'Cet artisan ne peut pas être choisi pour cette demande';
  end if;
  update public.demandes set artisan_id = p_artisan, etape = 'artisan_choisi'
    where id = p_demande and client_id = auth.uid() and etape = 'publiee';
  if not found then raise exception 'Demande introuvable ou déjà attribuée'; end if;
end $$;

create function public.terminer_demande(p_demande uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.demandes set etape = 'terminee', terminee_le = now()
    where id = p_demande and client_id = auth.uid() and etape = 'artisan_choisi' and artisan_id is not null;
  if not found then raise exception 'Cette demande ne peut pas être terminée'; end if;
end $$;

create function public.noter_artisan(p_demande uuid, p_qualite int, p_ponctualite int, p_prix int, p_proprete int, p_commentaire text default '')
returns void language plpgsql security definer set search_path = '' as $$
declare v_artisan uuid;
begin
  update public.demandes set etape = 'notee'
    where id = p_demande and client_id = auth.uid() and etape = 'terminee' and artisan_id is not null
    returning artisan_id into v_artisan;
  if v_artisan is null then raise exception 'Seul un chantier terminé peut être noté, une seule fois'; end if;
  insert into public.notes (demande_id, artisan_id, qualite, ponctualite, prix_respecte, proprete, commentaire)
    values (p_demande, v_artisan, p_qualite, p_ponctualite, p_prix, p_proprete, coalesce(p_commentaire, ''));
end $$;

-- Le client et l'artisan choisi voient le nom et le téléphone l'un de l'autre, personne d'autre.
create function public.contact_demande(p_demande uuid) returns table (nom text, telephone text)
language sql stable security definer set search_path = '' as $$
  select p.nom, p.telephone
  from public.demandes d
  join public.artisans a on a.id = d.artisan_id
  join public.profils p on p.id = case when d.client_id = auth.uid() then a.user_id else d.client_id end
  where d.id = p_demande and auth.uid() in (d.client_id, a.user_id);
$$;

create function public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.est_admin() then raise exception 'Réservé aux administrateurs'; end if;
  update public.artisans set statut = p_statut, identite_verifiee = p_identite,
    metier_verifie = p_metier, references_verifiees = p_references where id = p_artisan;
  if not found then raise exception 'Artisan introuvable'; end if;
end $$;

-- ---------- Ce que tout le monde peut lire ----------

-- Score sur 100 : 40 points de vérifications, 60 points de notes, réduits sous 10 chantiers notés.
create view public.artisans_publics as
select a.id, a.nom, a.metier, a.ville, a.secteur, a.quartier, a.experience, a.deplacement_dh, a.presentation,
  a.identite_verifiee, a.metier_verifie, a.references_verifiees,
  n.nombre as chantiers_notes, n.qualite, n.ponctualite, n.prix_respecte, n.proprete,
  round(15 * a.identite_verifiee::int + 15 * a.metier_verifie::int + 10 * a.references_verifiees::int
    + 60 * coalesce((n.qualite + n.ponctualite + n.prix_respecte + n.proprete) / 4, 0) / 5 * least(1, n.nombre / 10.0))::int as score
from public.artisans a
cross join lateral (
  select count(*) as nombre, avg(qualite) as qualite, avg(ponctualite) as ponctualite,
    avg(prix_respecte) as prix_respecte, avg(proprete) as proprete
  from public.notes where artisan_id = a.id
) n
where a.statut = 'valide';

create view public.avis_publics as
select n.artisan_id, n.qualite, n.ponctualite, n.prix_respecte, n.proprete, n.commentaire, n.cree_le::date as date
from public.notes n join public.artisans a on a.id = n.artisan_id
where a.statut = 'valide';

-- ---------- Droits ----------

alter table public.profils enable row level security;
alter table public.administrateurs enable row level security;
alter table public.artisans enable row level security;
alter table public.demandes enable row level security;
alter table public.notes enable row level security;

revoke all on public.profils, public.administrateurs, public.artisans, public.demandes, public.notes,
  public.artisans_publics, public.avis_publics from public, anon, authenticated;
revoke all on all functions in schema public from public, anon, authenticated;

grant select on public.artisans_publics, public.avis_publics to anon, authenticated;

grant select, insert (id, nom, telephone), update (nom, telephone) on public.profils to authenticated;
create policy "lire son profil" on public.profils for select to authenticated using (id = (select auth.uid()) or (select public.est_admin()));
create policy "créer son profil" on public.profils for insert to authenticated with check (id = (select auth.uid()));
create policy "modifier son profil" on public.profils for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

grant select, insert (nom, metier, ville, secteur, quartier, experience, deplacement_dh, presentation),
  update (nom, metier, ville, secteur, quartier, experience, deplacement_dh, presentation) on public.artisans to authenticated;
create policy "lire sa fiche artisan" on public.artisans for select to authenticated using (user_id = (select auth.uid()) or (select public.est_admin()));
create policy "créer sa fiche artisan" on public.artisans for insert to authenticated with check (user_id = (select auth.uid()));
create policy "modifier sa fiche artisan" on public.artisans for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

grant select, delete, insert (metier, ville, secteur, quartier, description, delai) on public.demandes to authenticated;
create policy "lire les demandes qui me concernent" on public.demandes for select to authenticated using (
  client_id = (select auth.uid()) or (select public.est_admin()) or public.est_mon_profil_artisan(artisan_id)
  or (etape = 'publiee' and public.est_artisan_pour(metier, ville)));
create policy "publier une demande" on public.demandes for insert to authenticated with check (client_id = (select auth.uid()));
create policy "supprimer une demande non attribuée" on public.demandes for delete to authenticated using (client_id = (select auth.uid()) and etape = 'publiee');

grant execute on function public.est_admin(), public.est_artisan_pour(text, text), public.est_mon_profil_artisan(uuid),
  public.choisir_artisan(uuid, uuid), public.terminer_demande(uuid), public.noter_artisan(uuid, int, int, int, int, text),
  public.contact_demande(uuid), public.verifier_artisan(uuid, text, boolean, boolean, boolean) to authenticated;

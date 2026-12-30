-- Administration : tout passe par des fonctions qui vérifient que la personne est administrateur,
-- et chaque changement est écrit dans un journal.

alter table public.artisans add column motif text not null default '' check (char_length(motif) <= 300);
alter table public.notes add column masque boolean not null default false;
alter table public.profils add column bloque boolean not null default false;

-- Notes internes, séparées de la fiche : l'artisan peut lire sa fiche, pas ces notes.
create table public.notes_internes (
  artisan_id uuid primary key references public.artisans (id) on delete cascade,
  texte text not null check (char_length(texte) <= 1000)
);
create table public.journal (
  id bigint generated always as identity primary key,
  admin_id uuid references auth.users (id) on delete set null,
  action text not null,
  cible text not null default '',
  cree_le timestamptz not null default now()
);
alter table public.notes_internes enable row level security;
alter table public.journal enable row level security;
revoke all on public.notes_internes, public.journal from public, anon, authenticated;

create function public.exiger_admin() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.est_admin() then raise exception 'Réservé aux administrateurs'; end if;
end $$;

create function public.noter_journal(p_action text, p_cible text) returns void
language sql security definer set search_path = '' as $$
  insert into public.journal (admin_id, action, cible) values (auth.uid(), p_action, coalesce(p_cible, ''));
$$;

-- ---------- Comptes bloqués ----------
create function public.refuser_compte_bloque() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.profils where id = auth.uid() and bloque) then
    raise exception 'Votre compte est bloqué. Contactez Anam3ak';
  end if;
  return new;
end $$;
create trigger demandes_bloque before insert or update on public.demandes for each row execute function public.refuser_compte_bloque();
create trigger artisans_bloque before insert or update on public.artisans for each row execute function public.refuser_compte_bloque();
create trigger notes_bloque before insert on public.notes for each row execute function public.refuser_compte_bloque();

-- Une correction faite par un administrateur ne remet pas la fiche en vérification.
create or replace function public.revoir_artisan_modifie() returns trigger
language plpgsql set search_path = '' as $$
begin
  if public.est_admin() and old.user_id is distinct from auth.uid() then return new; end if;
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

-- ---------- Un avis masqué ne compte plus ----------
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
  from public.notes where artisan_id = a.id and not masque
) n
where a.statut = 'valide';

create or replace view public.avis_publics as
select n.artisan_id, n.qualite, n.ponctualite, n.prix_respecte, n.proprete, n.commentaire, n.cree_le::date as date
from public.notes n join public.artisans a on a.id = n.artisan_id
where a.statut = 'valide' and not n.masque;

-- ---------- Lectures ----------
create function public.admin_resume() returns json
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
    'sans_reponse', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple and d.etape = 'artisan_choisi'),
    'sans_artisan', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple and d.etape = 'publiee'),
    'exemples', (select count(*) from public.artisans where exemple),
    'manques', (select coalesce(json_agg(x), '[]') from (
      select d.metier, d.ville, count(*)::int as nombre from public.demandes d join public.profils p on p.id = d.client_id
      where not p.exemple and d.etape = 'publiee' and not exists (select 1 from public.artisans a
        where a.metier = d.metier and a.ville = d.ville and a.statut = 'valide' and not a.exemple)
      group by d.metier, d.ville order by count(*) desc limit 10) x));
end $$;

create function public.admin_artisans() returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select a.*, p.nom as nom_complet, p.telephone, p.bloque, u.email, coalesce(i.texte, '') as note_interne, s.score, s.chantiers_notes
    from public.artisans a join public.profils p on p.id = a.user_id join auth.users u on u.id = a.user_id
    left join public.notes_internes i on i.artisan_id = a.id left join public.artisans_publics s on s.id = a.id
    order by a.exemple, a.statut <> 'en_attente', a.cree_le desc limit 2000) x);
end $$;

create function public.admin_demandes(p_exemples boolean default false) returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select d.*, c.nom as client, c.telephone as client_tel, a.nom as artisan, ap.telephone as artisan_tel, c.exemple
    from public.demandes d join public.profils c on c.id = d.client_id
    left join public.artisans a on a.id = d.artisan_id left join public.profils ap on ap.id = a.user_id
    where p_exemples or not c.exemple order by d.cree_le desc limit 1000) x);
end $$;

create function public.admin_avis(p_exemples boolean default false) returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select n.*, a.nom as artisan, c.nom as client, c.exemple
    from public.notes n join public.artisans a on a.id = n.artisan_id
    join public.demandes d on d.id = n.demande_id join public.profils c on c.id = d.client_id
    where p_exemples or not c.exemple order by n.cree_le desc limit 1000) x);
end $$;

create function public.admin_comptes(p_exemples boolean default false) returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select p.id, p.nom, p.telephone, p.bloque, p.exemple, p.cree_le, u.email, a.metier as artisan,
      exists (select 1 from public.administrateurs where user_id = p.id) as admin,
      (select count(*)::int from public.demandes where client_id = p.id) as demandes,
      (select count(*)::int from public.parrainages where parrain_id = p.id and valide_le is not null) as filleuls,
      public.trophee_de(p.id) as trophee
    from public.profils p join auth.users u on u.id = p.id left join public.artisans a on a.user_id = p.id
    where p_exemples or not p.exemple order by p.cree_le desc limit 2000) x);
end $$;

create function public.admin_equipe() returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return json_build_object(
    'admins', (select coalesce(json_agg(x), '[]') from (select u.id, u.email, u.id = auth.uid() as moi
      from public.administrateurs a join auth.users u on u.id = a.user_id order by u.email) x),
    'journal', (select coalesce(json_agg(x), '[]') from (select j.action, j.cible, j.cree_le, coalesce(u.email, 'compte supprimé') as email
      from public.journal j left join auth.users u on u.id = j.admin_id order by j.id desc limit 200) x));
end $$;

-- ---------- Actions ----------
drop function public.artisans_a_verifier();
drop function public.verifier_artisan(uuid, text, boolean, boolean, boolean);

create function public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean, p_motif text default '')
returns void language plpgsql security definer set search_path = '' as $$
declare v_nom text;
begin
  perform public.exiger_admin();
  if p_statut = 'valide' and exists (select 1 from public.artisans a join public.profils p on p.id = a.user_id where a.id = p_artisan and p.bloque) then
    raise exception 'Débloquez d''abord ce compte'; end if;
  update public.artisans set statut = p_statut, identite_verifiee = p_identite, metier_verifie = p_metier, references_verifiees = p_references,
    motif = case when p_statut = 'refuse' then trim(coalesce(p_motif, '')) else '' end where id = p_artisan returning nom into v_nom;
  if v_nom is null then raise exception 'Artisan introuvable'; end if;
  perform public.noter_journal(case p_statut when 'valide' then 'Artisan mis en ligne' when 'refuse' then 'Artisan retiré ou refusé' else 'Artisan remis en vérification' end, v_nom);
end $$;

create function public.admin_modifier_artisan(p_artisan uuid, p_nom text, p_metier text, p_ville text, p_secteur text, p_quartier text,
  p_experience int, p_deplacement int, p_presentation text, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  update public.artisans set nom = trim(p_nom), metier = p_metier, ville = p_ville, secteur = nullif(p_secteur, ''), quartier = nullif(p_quartier, ''),
    experience = p_experience, deplacement_dh = p_deplacement, presentation = trim(p_presentation) where id = p_artisan;
  if not found then raise exception 'Artisan introuvable'; end if;
  if trim(coalesce(p_note, '')) = '' then delete from public.notes_internes where artisan_id = p_artisan;
  else insert into public.notes_internes values (p_artisan, trim(p_note)) on conflict (artisan_id) do update set texte = excluded.texte; end if;
  perform public.noter_journal('Fiche modifiée', trim(p_nom));
end $$;

create function public.admin_masquer_avis(p_demande uuid, p_masque boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nom text;
begin
  perform public.exiger_admin();
  update public.notes n set masque = p_masque from public.artisans a where n.demande_id = p_demande and a.id = n.artisan_id returning a.nom into v_nom;
  if v_nom is null then raise exception 'Avis introuvable'; end if;
  perform public.noter_journal(case when p_masque then 'Avis masqué' else 'Avis affiché' end, 'Artisan : ' || v_nom);
end $$;

-- L'artisan ne répond pas : la demande redevient ouverte à tous.
create function public.admin_liberer_demande(p_demande uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_d public.demandes;
begin
  perform public.exiger_admin();
  update public.demandes set etape = 'publiee', artisan_id = null where id = p_demande and etape = 'artisan_choisi' returning * into v_d;
  if v_d.id is null then raise exception 'Seule une demande sans réponse peut être rouverte'; end if;
  perform public.noter_journal('Demande rouverte', v_d.metier || ', ' || v_d.ville);
end $$;

create function public.admin_supprimer_demande(p_demande uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_d public.demandes;
begin
  perform public.exiger_admin();
  delete from public.demandes where id = p_demande and etape <> 'notee' returning * into v_d;
  if v_d.id is null then raise exception 'Une demande notée ne se supprime pas : masquez plutôt son avis'; end if;
  perform public.noter_journal('Demande supprimée', v_d.metier || ', ' || v_d.ville);
end $$;

create function public.admin_bloquer(p_compte uuid, p_bloque boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nom text;
begin
  perform public.exiger_admin();
  if exists (select 1 from public.administrateurs where user_id = p_compte) then raise exception 'Un administrateur ne peut pas être bloqué'; end if;
  update public.profils set bloque = p_bloque where id = p_compte returning nom into v_nom;
  if v_nom is null then raise exception 'Compte introuvable'; end if;
  if p_bloque then update public.artisans set statut = 'refuse', motif = 'Compte bloqué' where user_id = p_compte; end if;
  perform public.noter_journal(case when p_bloque then 'Compte bloqué' else 'Compte débloqué' end, v_nom);
end $$;

create function public.admin_paliers(p_bronze int, p_argent int, p_or int, p_diamant int) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  if not coalesce(0 < p_bronze and p_bronze < p_argent and p_argent < p_or and p_or < p_diamant and p_diamant <= 10000, false) then
    raise exception 'Chaque trophée doit demander plus de filleuls que le précédent'; end if;
  update public.paliers set seuil = seuil + 1000000 where true;
  update public.paliers set seuil = case trophee when 'Bronze' then p_bronze when 'Argent' then p_argent when 'Or' then p_or else p_diamant end where true;
  perform public.noter_journal('Trophées modifiés', format('%s, %s, %s, %s filleuls', p_bronze, p_argent, p_or, p_diamant));
end $$;

create function public.admin_ajouter_admin(p_email text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.exiger_admin();
  select id into v_id from auth.users where lower(email) = lower(trim(p_email)) and email_confirmed_at is not null and email not like '%@exemple.invalid';
  if v_id is null then raise exception 'Aucun compte confirmé avec cet e-mail. La personne doit d''abord s''inscrire sur le site'; end if;
  insert into public.administrateurs values (v_id) on conflict do nothing;
  if not found then raise exception 'Cette personne est déjà administrateur'; end if;
  perform public.noter_journal('Administrateur ajouté', lower(trim(p_email)));
end $$;

create function public.admin_retirer_admin(p_compte uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  if p_compte = auth.uid() then raise exception 'Vous ne pouvez pas retirer votre propre accès'; end if;
  delete from public.administrateurs where user_id = p_compte;
  if not found then raise exception 'Administrateur introuvable'; end if;
  perform public.noter_journal('Administrateur retiré', (select email from auth.users where id = p_compte));
end $$;

create function public.admin_supprimer_exemples() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  delete from auth.users where email like '%@exemple.invalid';
  perform public.noter_journal('Exemples supprimés', '');
end $$;

-- ---------- Droits ----------
-- Supabase donne par défaut l'accès à toute nouvelle fonction : on retire tout, puis on rouvre une par une.
revoke all on function public.exiger_admin(), public.noter_journal(text, text), public.refuser_compte_bloque(), public.admin_resume(),
  public.admin_artisans(), public.admin_demandes(boolean), public.admin_avis(boolean), public.admin_comptes(boolean), public.admin_equipe(),
  public.verifier_artisan(uuid, text, boolean, boolean, boolean, text),
  public.admin_modifier_artisan(uuid, text, text, text, text, text, int, int, text, text), public.admin_masquer_avis(uuid, boolean),
  public.admin_liberer_demande(uuid), public.admin_supprimer_demande(uuid), public.admin_bloquer(uuid, boolean),
  public.admin_paliers(int, int, int, int), public.admin_ajouter_admin(text), public.admin_retirer_admin(uuid),
  public.admin_supprimer_exemples() from public, anon, authenticated;
grant execute on function public.admin_resume(), public.admin_artisans(), public.admin_demandes(boolean), public.admin_avis(boolean),
  public.admin_comptes(boolean), public.admin_equipe(), public.verifier_artisan(uuid, text, boolean, boolean, boolean, text),
  public.admin_modifier_artisan(uuid, text, text, text, text, text, int, int, text, text), public.admin_masquer_avis(uuid, boolean),
  public.admin_liberer_demande(uuid), public.admin_supprimer_demande(uuid), public.admin_bloquer(uuid, boolean),
  public.admin_paliers(int, int, int, int), public.admin_ajouter_admin(text), public.admin_retirer_admin(uuid),
  public.admin_supprimer_exemples() to authenticated;

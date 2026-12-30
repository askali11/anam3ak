-- L'annuaire et les avis sont réservés aux personnes inscrites dont l'adresse e-mail est confirmée.
-- Un visiteur ne reçoit que des nombres : combien d'artisans par métier et par ville.

create function public.compte_verifie() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from auth.users where id = auth.uid() and email_confirmed_at is not null)
    and not exists (select 1 from public.profils where id = auth.uid() and bloque);
$$;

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
where a.statut = 'valide' and (select public.compte_verifie());

create or replace view public.avis_publics as
select n.artisan_id, n.qualite, n.ponctualite, n.prix_respecte, n.proprete, n.commentaire, n.cree_le::date as date
from public.notes n join public.artisans a on a.id = n.artisan_id
where a.statut = 'valide' and not n.masque and (select public.compte_verifie());

create function public.apercu_annuaire() returns table (metier text, ville text, nombre int, exemples int)
language sql stable security definer set search_path = '' as $$
  select metier, ville, count(*)::int, (count(*) filter (where exemple))::int
  from public.artisans where statut = 'valide' group by metier, ville order by metier, ville;
$$;

revoke all on public.artisans_publics, public.avis_publics from anon;
revoke all on function public.compte_verifie(), public.apercu_annuaire() from public, anon, authenticated;
grant execute on function public.compte_verifie() to authenticated;
grant execute on function public.apercu_annuaire() to anon, authenticated;

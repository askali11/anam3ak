-- P : parrain (0), filleuls clients 1 à 25, X : artisan réel, ad : administrateur, E : artisan d'exemple
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.moi(n int) returns void language sql as $$ select set_config('request.jwt.claim.sub', pg_temp.u(n)::text, false) $$;
insert into auth.users (id) select pg_temp.u(n) from generate_series(0, 60) n;
insert into administrateurs values (pg_temp.u(60));
insert into profils (id, nom, telephone) select pg_temp.u(n), 'Personne ' || n, '0600000000' from generate_series(0, 52) n;
insert into artisans (user_id, nom, metier, ville, statut) values (pg_temp.u(50), 'Artisan X', 'Plombier', 'Casablanca', 'valide');
insert into artisans (user_id, nom, metier, ville, statut, exemple) values (pg_temp.u(51), 'Artisan E', 'Plombier', 'Casablanca', 'valide', true);
create table public.t_code as select code_parrainage as c, id from profils;
grant select on public.t_code to authenticated;

-- Fait passer une demande par toutes les étapes, chacun avec ses propres droits.
create function pg_temp.chantier(n int, p_artisan int) returns void language plpgsql as $$
declare d uuid; a uuid;
begin
  select x.id into a from public.artisans_publics x where x.nom = case p_artisan when 50 then 'Artisan X' else 'Artisan E' end;
  perform pg_temp.moi(n);
  insert into public.demandes (metier, ville, description) values ('Plombier', 'Casablanca', 'Fuite') returning id into d;
  perform public.choisir_artisan(d, a);
  if p_artisan = 50 then perform pg_temp.moi(50); perform public.repondre_demande(d, true); perform pg_temp.moi(n); end if;
  perform public.terminer_demande(d);
  perform public.noter_artisan(d, 5, 5, 5, 5);
end $$;

set role authenticated;
select pg_temp.moi(0);
select pg_temp.egal((select trophee from mon_parrainage()), null, 'pas de trophée au départ');
select pg_temp.egal(ajouter_parrain((select c from t_code where id = auth.uid())), false, 'pas de parrainage de soi-même');
select pg_temp.refuse($$insert into parrainages (filleul_id, parrain_id, valide_le) values (pg_temp.u(1), auth.uid(), now())$$);
select pg_temp.refuse($$update profils set exemple = true$$);
select pg_temp.refuse($$update profils set code_parrainage = 'AAAAAAA'$$);
select pg_temp.refuse($$select * from parrainages$$);

select pg_temp.moi(1);
select pg_temp.egal(ajouter_parrain('INCONNU'), false, 'code inconnu');
select pg_temp.egal(ajouter_parrain(lower((select c from t_code where id = pg_temp.u(0)))), true, 'code en minuscules accepté');
select pg_temp.egal(ajouter_parrain((select c from t_code where id = pg_temp.u(2))), false, 'un seul parrain');
select pg_temp.moi(0);
select pg_temp.egal(ajouter_parrain((select c from t_code where id = pg_temp.u(1))), false, 'pas de parrainage croisé');
select pg_temp.egal((select inscrits || '/' || valides from mon_parrainage()), '1/0', 'inscrit mais pas validé');

-- Un chantier avec un artisan d'exemple ne valide rien ; un vrai chantier valide.
select pg_temp.chantier(1, 51);
select pg_temp.moi(0);
select pg_temp.egal((select valides from mon_parrainage()), 0, 'exemple sans effet');
select pg_temp.chantier(1, 50);
select pg_temp.chantier(1, 50);
select pg_temp.moi(0);
select pg_temp.egal((select valides || trophee || prochain || seuil from mon_parrainage()), '1BronzeArgent3', 'bronze à 1');
select pg_temp.moi(1);
select pg_temp.egal((select count(*) from classement_parrains), 0::bigint, 'classement : rien sans accord');

-- Les paliers, de part et d'autre de chaque seuil.
create function pg_temp.jusqua(debut int, fin int) returns void language plpgsql as $$
begin
  for n in debut..fin loop
    perform pg_temp.moi(n);
    if not public.ajouter_parrain((select c from public.t_code where id = pg_temp.u(0))) then raise exception 'parrain refusé pour %', n; end if;
    perform pg_temp.chantier(n, 50);
  end loop;
  perform pg_temp.moi(0);
end $$;
select pg_temp.jusqua(2, 2);   select pg_temp.egal((select trophee from mon_parrainage()), 'Bronze', '2');
select pg_temp.jusqua(3, 3);   select pg_temp.egal((select trophee from mon_parrainage()), 'Argent', '3');
select pg_temp.jusqua(4, 9);   select pg_temp.egal((select trophee from mon_parrainage()), 'Argent', '9');
select pg_temp.jusqua(10, 10); select pg_temp.egal((select trophee from mon_parrainage()), 'Or', '10');
select pg_temp.jusqua(11, 24); select pg_temp.egal((select trophee from mon_parrainage()), 'Or', '24');
select pg_temp.jusqua(25, 25); select pg_temp.egal((select trophee || coalesce(prochain, '-') from mon_parrainage()), 'Diamant-', '25');

update profils set classement_visible = true;
select pg_temp.egal((select nom || valides || trophee from classement_parrains), 'Personne 0.25Diamant', 'classement');

-- Filleul artisan : validé par l'administrateur.
select pg_temp.moi(52);
select pg_temp.egal(ajouter_parrain((select c from t_code where id = pg_temp.u(2))), true, 'filleul artisan');
insert into artisans (nom, metier, ville) values ('Artisan Y', 'Peintre', 'Rabat');
select pg_temp.refuse('select admin_artisans()');
select pg_temp.moi(60);
select pg_temp.egal((select count(*) from json_array_elements(admin_artisans()) x where not (x->>'exemple')::boolean), 2::bigint, 'liste des artisans, sans exemple');
select verifier_artisan((select (x->>'id')::uuid from json_array_elements(admin_artisans()) x where x->>'nom' = 'Artisan Y'), 'valide', true, false, false);
select pg_temp.moi(2);
select pg_temp.egal((select trophee from mon_parrainage()), 'Bronze', 'artisan validé compte');

-- Parrain et artisan du chantier : ne compte pas.
reset role;
insert into profils (id, nom, telephone) values (pg_temp.u(53), 'Personne 53', '0600000000');
set role authenticated;
select pg_temp.moi(53);
select pg_temp.egal(ajouter_parrain((select c from t_code where id = pg_temp.u(50))), true, 'parrain artisan');
select pg_temp.chantier(53, 50);
select pg_temp.moi(50);
select pg_temp.egal((select valides from mon_parrainage()), 0, 'l''artisan ne valide pas son propre filleul');

-- Refus d'un artisan : la demande redevient publiée.
select pg_temp.moi(40);
insert into demandes (metier, ville, description) values ('Plombier', 'Casablanca', 'Autre');
select choisir_artisan((select id from demandes where client_id = auth.uid()), (select id from artisans_publics where nom = 'Artisan X'));
select pg_temp.moi(50);
select repondre_demande((select id from demandes where etape = 'artisan_choisi'), false);
select pg_temp.moi(40);
select pg_temp.egal((select etape from demandes), 'publiee', 'refus');

select set_config('request.jwt.claim.sub', '', false);
set role anon;
select pg_temp.egal((select count(*) from classement_parrains), 1::bigint, 'visiteur : classement');
select pg_temp.refuse('select * from parrainages');
select pg_temp.refuse('select * from mon_parrainage()');
reset role;
drop table public.t_code;
truncate auth.users cascade;
\echo Parrainage et trophées : OK

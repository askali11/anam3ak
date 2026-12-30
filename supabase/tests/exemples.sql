set role anon;
select pg_temp.egal((select sum(nombre) from apercu_annuaire()), 14::bigint, 'visiteur : 14 artisans comptés');
reset role;
update profils set numero_verifie = true;
select set_config('request.jwt.claim.sub', (select id::text from auth.users limit 1), false) \g /dev/null
set role authenticated;
select pg_temp.egal((select count(*) from artisans_publics where exemple), 14::bigint, '14 artisans');
select pg_temp.egal((select string_agg(score::text, ',' order by nom) from artisans_publics),
  (select '81,69,95,95,96,84,19,97,73,82,82,54,82,96'), 'scores');
select pg_temp.egal((select string_agg(trophee || valides, ',') from classement_parrains), 'Diamant25,Or10,Argent3,Bronze1', 'trophées');
reset role;
delete from auth.users where email like '%@exemple.invalid';
select pg_temp.egal((select count(*) from demandes) + (select count(*) from notes) + (select count(*) from artisans), 0::bigint, 'suppression complète');
\echo Exemples : OK

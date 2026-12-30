-- Vérifie les droits et le score. S'arrête à la première erreur.
\set ON_ERROR_STOP on
create function pg_temp.refuse(p text) returns void language plpgsql as $$
begin
  begin execute p; exception when others then return; end;
  raise exception 'AURAIT DÛ ÊTRE REFUSÉ : %', p;
end $$;
create function pg_temp.egal(a anyelement, b anyelement, m text) returns void language plpgsql as $$
begin if a is distinct from b then raise exception 'ÉCHEC % : % au lieu de %', m, a, b; end if; end $$;

-- Ces tests partent de numéros déjà vérifiés ; la vérification elle-même est testée dans whatsapp.sql.
create function public.t_verifie() returns trigger language plpgsql as $$ begin new.numero_verifie := true; return new; end $$;
create trigger t_verifie before insert on profils for each row execute function public.t_verifie();

-- c1 : client, c2 : autre client, a1 : artisan, ad : administrateur
insert into auth.users (id) values ('00000000-0000-0000-0000-0000000000c1'), ('00000000-0000-0000-0000-0000000000c2'),
  ('00000000-0000-0000-0000-0000000000a1'), ('00000000-0000-0000-0000-0000000000ad');
insert into administrateurs values ('00000000-0000-0000-0000-0000000000ad');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
insert into profils (id, nom, telephone) values (auth.uid(), 'Artisan Test', '+212600000001');
insert into artisans (nom, metier, ville, secteur, quartier) values ('Artisan T.', 'Plombier', 'Casablanca', 'Hay Hassani', 'Oulfa');
select pg_temp.refuse($$update artisans set statut = 'valide'$$);
select pg_temp.refuse($$update artisans set identite_verifiee = true$$);
select pg_temp.refuse($$insert into administrateurs values (auth.uid())$$);
select pg_temp.refuse($$select verifier_artisan((select id from artisans), 'valide', true, true, true)$$);
select pg_temp.egal((select count(*) from artisans_publics), 0::bigint, 'artisan non validé invisible');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select verifier_artisan((select id from artisans), 'valide', true, true, false);
select pg_temp.egal((select score from artisans_publics), 30, 'score sans note');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into profils (id, nom, telephone) values (auth.uid(), 'Client Test', '+212600000002');
insert into demandes (metier, ville, description) values ('Plombier', 'Casablanca', 'Fuite cuisine');
select pg_temp.egal((select count(*) from profils), 1::bigint, 'un client ne voit que son profil');
select pg_temp.refuse($$select noter_artisan((select id from demandes), 5, 5, 5, 5)$$);
select pg_temp.refuse($$update demandes set etape = 'terminee'$$);
select pg_temp.refuse($$insert into demandes (metier, ville, description, etape) values ('Plombier', 'Casablanca', 'x test', 'terminee')$$);

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select pg_temp.egal((select count(*) from demandes), 1::bigint, 'l''artisan voit la demande ouverte');
select pg_temp.egal((select count(*) from contact_demande((select id from demandes))), 0::bigint, 'téléphone caché avant le choix');
insert into demandes (metier, ville, description) values ('Plombier', 'Casablanca', 'Fausse demande');
select pg_temp.refuse($$select choisir_artisan((select id from demandes where client_id = auth.uid()), (select id from artisans))$$);
delete from demandes where client_id = auth.uid();

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select choisir_artisan((select id from demandes), (select id from artisans_publics));
select pg_temp.egal((select telephone from contact_demande((select id from demandes))), '+212600000001', 'le client voit le téléphone');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select pg_temp.egal((select telephone from contact_demande((select id from demandes))), '+212600000002', 'l''artisan choisi voit le téléphone');
select pg_temp.refuse($$select terminer_demande((select id from demandes))$$);

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.refuse($$select terminer_demande((select id from demandes))$$);
select pg_temp.refuse($$select repondre_demande((select id from demandes), true)$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select repondre_demande((select id from demandes), true);

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.egal((select count(*) from demandes), 0::bigint, 'un autre client ne voit rien');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select terminer_demande((select id from demandes));
select pg_temp.refuse($$select noter_artisan((select id from demandes), 6, 5, 5, 5)$$);
select noter_artisan((select id from demandes), 5, 5, 5, 5, 'Très bien');
select pg_temp.refuse($$select noter_artisan((select id from demandes), 5, 5, 5, 5)$$);
select pg_temp.egal((select score from artisans_publics), 36, 'score avec une note parfaite');

set request.jwt.claim.sub = '';
set role anon;
select pg_temp.refuse('select * from artisans_publics');
select pg_temp.refuse('select * from avis_publics');
select pg_temp.refuse('select compte_verifie()');
select pg_temp.egal((select row_to_json(x)::text from apercu_annuaire() x), '{"metier":"Plombier","ville":"Casablanca","nombre":1,"exemples":0}', 'visiteur : seulement des nombres');
select pg_temp.refuse('select * from profils');
select pg_temp.refuse('select * from artisans');
select pg_temp.refuse('select * from demandes');
select pg_temp.refuse('select * from notes');
select pg_temp.refuse('select est_admin()');
select pg_temp.refuse('delete from artisans_publics');

-- Numéro non vérifié, compte inconnu ou bloqué : rien. Numéro vérifié : tout l'annuaire.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.egal((select count(*) from artisans_publics) + (select count(*) from avis_publics), 0::bigint, 'numéro non vérifié');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ff';
select pg_temp.egal((select count(*) from artisans_publics), 0::bigint, 'compte inconnu');
reset role; insert into profils (id, nom, telephone) values ('00000000-0000-0000-0000-0000000000c2', 'Client Deux', '0600000003'); set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.egal((select count(*) from artisans_publics) + (select count(*) from avis_publics), 2::bigint, 'numéro vérifié');
reset role; update profils set bloque = true where id = '00000000-0000-0000-0000-0000000000c1'; set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.egal((select count(*) from artisans_publics), 0::bigint, 'compte bloqué');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
update artisans set metier = 'Peintre';
select pg_temp.egal((select statut from artisans), 'en_attente', 'changer de métier relance la vérification');
reset role;
set request.jwt.claim.sub = '';
truncate auth.users cascade;
\echo Droits et score : OK

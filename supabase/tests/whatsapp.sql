-- Numéro vérifié par un code. c1 et c2 : clients par téléphone, c3 : e-mail seul, ad : administrateur
insert into auth.users (id, email, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000c1', null, '212600000011', now()), ('00000000-0000-0000-0000-0000000000c2', null, '212600000022', now()),
  ('00000000-0000-0000-0000-0000000000c3', 'm@test.ma', null, null), ('00000000-0000-0000-0000-0000000000ad', 'ad@test.ma', null, null);
insert into administrateurs values ('00000000-0000-0000-0000-0000000000ad');
create temp table k (c text); grant all on k to authenticated;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into profils (id, nom, telephone) values (auth.uid(), 'Client Un', '0699999999');
select pg_temp.egal((select telephone from profils), '+212600000011', 'le numéro du compte remplace le numéro saisi');
select pg_temp.egal(compte_verifie(), false, 'pas encore vérifié');
select pg_temp.egal(verifier_numero('123456'), 'expire', 'aucun code créé');
select pg_temp.refuse($$insert into demandes (metier, ville, description) values ('Plombier', 'Rabat', 'Fuite')$$);
select pg_temp.refuse('select admin_code_numero(auth.uid())'); select pg_temp.refuse('select * from codes_numero'); select pg_temp.refuse('select numero_ok(auth.uid())');
select pg_temp.refuse('update profils set numero_verifie = true'); select pg_temp.refuse('select admin_whatsapp(true)');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
insert into profils (id, nom, telephone) values (auth.uid(), 'Client Deux', '0600000022');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3';
insert into profils (id, nom, telephone) values (auth.uid(), 'Par Mail', '0600000033');
select pg_temp.egal(compte_verifie(), false, 'un e-mail confirmé ne suffit pas');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.egal(compte_verifie(), true, 'l''administrateur garde son accès');
insert into k select admin_code_numero('00000000-0000-0000-0000-0000000000c1');
select pg_temp.egal((select c ~ '^[1-9][0-9]{5}$' from k), true, 'code à 6 chiffres');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.egal(verifier_numero((select c from k)), 'expire', 'le code d''un autre ne marche pas');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.egal(verifier_numero('000000'), 'faux', 'faux code'); select pg_temp.egal(verifier_numero('000000'), 'faux', 'faux code');
select verifier_numero('000000'); select verifier_numero('000000'); select verifier_numero('000000');
select pg_temp.egal(verifier_numero((select c from k)), 'expire', 'cinq essais au plus');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
update k set c = admin_code_numero('00000000-0000-0000-0000-0000000000c1');
reset role; update codes_numero set expire_le = now() - interval '1 minute'; set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.egal(verifier_numero((select c from k)), 'expire', 'code périmé');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
update k set c = admin_code_numero('00000000-0000-0000-0000-0000000000c1');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.egal(verifier_numero((select c from k)), 'ok', 'bon code');
select pg_temp.egal(compte_verifie(), true, 'numéro vérifié');
insert into demandes (metier, ville, description) values ('Plombier', 'Rabat', 'Fuite');
update profils set telephone = '0688888888';
select pg_temp.egal((select telephone || numero_verifie from profils), '+212600000011true', 'le numéro du compte ne se change pas à la main');

-- Envoi automatique : seuls les numéros confirmés après l'activation comptent.
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.refuse($$select admin_code_numero('00000000-0000-0000-0000-0000000000c1')$$);
reset role; update auth.users set phone_confirmed_at = now() - interval '1 day'; set role authenticated;
select admin_whatsapp(true);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.egal(compte_verifie(), false, 'confirmé avant l''activation');
reset role; update auth.users set phone_confirmed_at = now() + interval '1 second' where id = '00000000-0000-0000-0000-0000000000c2'; set role authenticated;
select pg_temp.egal(compte_verifie(), true, 'confirmé après l''activation');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select admin_whatsapp(false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.egal(compte_verifie(), true, 'reste vérifié après l''arrêt');
set request.jwt.claim.sub = ''; set role anon;
select pg_temp.refuse('select admin_whatsapp(false)'); select pg_temp.refuse($$select verifier_numero('123456')$$); select pg_temp.refuse('select * from codes_numero');
reset role;
set request.jwt.claim.sub = '';
truncate auth.users cascade;
\echo Vérification du numéro : OK

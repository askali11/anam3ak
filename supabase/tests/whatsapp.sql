-- Vérification du numéro par WhatsApp. m : compte par e-mail, w : par WhatsApp, n : code jamais tapé, ad : administrateur
insert into auth.users (id, email, email_confirmed_at, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000c1', 'm@test.ma', now(), null, null), ('00000000-0000-0000-0000-0000000000c2', null, null, '212600000022', now()),
  ('00000000-0000-0000-0000-0000000000c3', null, null, '212600000033', null), ('00000000-0000-0000-0000-0000000000ad', 'ad@test.ma', now(), null, null);
insert into administrateurs values ('00000000-0000-0000-0000-0000000000ad');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into profils (id, nom, telephone) values (auth.uid(), 'Par Mail', '0600000001');
select pg_temp.egal(compte_verifie(), true, 'WhatsApp arrêté : l''e-mail suffit');
select pg_temp.refuse('select admin_whatsapp(true)');
select pg_temp.refuse('update reglages set whatsapp = true');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select admin_whatsapp(true);
select pg_temp.egal(compte_verifie(), true, 'l''administrateur garde son accès');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.egal(compte_verifie(), false, 'WhatsApp actif : l''e-mail ne suffit plus');
select pg_temp.refuse($$insert into demandes (metier, ville, description) values ('Plombier', 'Rabat', 'Fuite')$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3';
select pg_temp.egal(compte_verifie(), false, 'code jamais tapé');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
insert into profils (id, nom, telephone) values (auth.uid(), 'Par Whatsapp', '0699999999');
select pg_temp.egal((select telephone from profils), '+212600000022', 'le numéro vérifié remplace le numéro saisi');
update profils set telephone = '0688888888';
select pg_temp.egal((select telephone from profils), '+212600000022', 'le numéro vérifié ne se change pas à la main');
select pg_temp.egal(compte_verifie(), true, 'numéro vérifié');
insert into demandes (metier, ville, description) values ('Plombier', 'Rabat', 'Fuite');
set request.jwt.claim.sub = ''; set role anon;
select pg_temp.egal((select whatsapp from reglages), true, 'le visiteur connaît le mode d''inscription');
select pg_temp.refuse('select admin_whatsapp(false)');
reset role;
update reglages set whatsapp = false;
truncate auth.users cascade;
\echo Vérification WhatsApp : OK

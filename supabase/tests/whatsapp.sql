-- Numéro vérifié par un code. c1 et c2 : clients par téléphone, c3 : e-mail seul, ad : administrateur
insert into auth.users (id, email, phone, phone_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000c1', null, '212600000011', now()), ('00000000-0000-0000-0000-0000000000c2', null, '212600000022', now()),
  ('00000000-0000-0000-0000-0000000000c3', 'm@test.ma', null, null), ('00000000-0000-0000-0000-0000000000ad', 'ad@test.ma', null, null);
update auth.users set raw_app_meta_data = '{"essai": true}' where id = '00000000-0000-0000-0000-0000000000c3';
insert into administrateurs values ('00000000-0000-0000-0000-0000000000ad');
create temp table k (c text); grant all on k to authenticated;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into profils (id, nom, telephone) values (auth.uid(), 'Client Un', '0699999999');
select pg_temp.egal((select telephone from profils), '+212600000011', 'le numéro du compte remplace le numéro saisi');
select pg_temp.egal(compte_verifie(), false, 'pas encore vérifié');
select pg_temp.egal(verifier_numero('123456'), 'expire', 'aucun code créé');
select pg_temp.refuse($$insert into artisans (nom, metier, ville) values ('Pas Vérifié', 'Plombier', 'Rabat')$$);
select pg_temp.refuse('select admin_code_numero(auth.uid())'); select pg_temp.refuse('select * from codes_numero'); select pg_temp.refuse('select numero_ok(auth.uid())');
select pg_temp.refuse('update profils set numero_verifie = true'); select pg_temp.refuse('select admin_whatsapp(true)');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
insert into profils (id, nom, telephone) values (auth.uid(), 'Client Deux', '0600000022');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3';
insert into profils (id, nom, telephone) values (auth.uid(), 'Par Mail', '0600000033');
select pg_temp.egal(compte_verifie(), false, 'un e-mail accepté pendant l''essai ne suffit pas');
reset role; update auth.users set raw_app_meta_data = null where id = auth.uid(); set role authenticated;
select pg_temp.egal(compte_verifie(), true, 'un e-mail confirmé par code suffit');
reset role; update auth.users set email_confirmed_at = null where id = auth.uid(); set role authenticated;
select pg_temp.egal(compte_verifie(), false, 'e-mail pas confirmé');
reset role; update auth.users set email_confirmed_at = now(), raw_app_meta_data = '{"essai": true}' where id = auth.uid(); set role authenticated;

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

-- Message reçu : c4 envoie son code depuis son propre numéro.
reset role; insert into auth.users (id, email, phone) values ('00000000-0000-0000-0000-0000000000c4', null, '212600000044'); set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c4';
insert into profils (id, nom, telephone) values (auth.uid(), 'Client Quatre', '0600000044');
select pg_temp.egal(code_a_envoyer(), null, 'pas de code sans numéro Anam3ak');
select pg_temp.refuse($$select admin_numero_whatsapp('212600000099')$$); select pg_temp.refuse($$select message_whatsapp_recu('212600000044', '123456')$$); select pg_temp.refuse('select * from codes_a_envoyer');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.refuse($$select admin_numero_whatsapp('12')$$); select admin_numero_whatsapp('+212 600 000 099');
select pg_temp.egal((select numero_whatsapp from reglages), '212600000099', 'numéro nettoyé');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c4';
update k set c = code_a_envoyer();
select pg_temp.egal((select c ~ '^[1-9][0-9]{5}$' from k), true, 'code à 6 chiffres'); select pg_temp.egal(code_a_envoyer(), (select c from k), 'le même code est gardé');
reset role; grant all on k to service_role; set role service_role;
select pg_temp.egal(message_whatsapp_recu('212600000011', (select c from k)), false, 'envoyé depuis un autre numéro');
select pg_temp.egal(message_whatsapp_recu('212600000044', '9' || (select c from k)), false, 'code noyé dans un autre nombre');
reset role; update codes_a_envoyer set expire_le = now() - interval '1 minute'; set role service_role;
select pg_temp.egal(message_whatsapp_recu('212600000044', (select c from k)), false, 'code périmé');
set role authenticated; update k set c = code_a_envoyer(); set role service_role;
select pg_temp.egal(message_whatsapp_recu('212600000044', 'Mon code Anam3ak : ' || (select c from k)), true, 'bon numéro, bon code');
select pg_temp.egal(message_whatsapp_recu('212600000044', (select c from k)), false, 'le code ne sert qu''une fois');
set role authenticated; select pg_temp.egal(compte_verifie(), true, 'compte vérifié par message'); select pg_temp.egal(code_a_envoyer(), null, 'plus rien à vérifier');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad'; select admin_numero_whatsapp('');
select pg_temp.egal((select numero_whatsapp from reglages), null, 'arrêt');

-- Mode essai : accès sans vérification, puis retour à la normale.
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3';
select pg_temp.egal(compte_verifie(), false, 'e-mail seul, hors essai'); select pg_temp.refuse('select admin_essai(true)'); select pg_temp.refuse('select essai_ouvert()');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad'; select admin_essai(true);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3'; select pg_temp.egal(compte_verifie(), true, 'accès en mode essai');
set role service_role; select pg_temp.egal(essai_ouvert(), true, 'inscriptions ouvertes');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad'; select admin_essai(false); select admin_numero_whatsapp('212600000099');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3'; select pg_temp.egal(compte_verifie(), false, 'essai arrêté');
update k set c = code_a_envoyer(); set role service_role;
select pg_temp.egal(essai_ouvert(), false, 'inscriptions sans vérification fermées'); select pg_temp.egal(message_whatsapp_recu('212600000033', (select c from k)), false, 'numéro saisi autrement');
set role authenticated; update profils set telephone = '+212600000033'; set role service_role;
select pg_temp.egal(message_whatsapp_recu('212600000033', (select c from k)), true, 'compte par e-mail vérifié par message');

set request.jwt.claim.sub = ''; set role anon;
select pg_temp.refuse('select code_a_envoyer()'); select pg_temp.refuse($$select message_whatsapp_recu('212600000044', '123456')$$);
select pg_temp.refuse('select admin_whatsapp(false)'); select pg_temp.refuse($$select verifier_numero('123456')$$); select pg_temp.refuse('select * from codes_numero');
reset role;
set request.jwt.claim.sub = '';
truncate auth.users cascade;
\echo Vérification du numéro : OK

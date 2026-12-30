-- Administration : droits, blocage, avis masqués, journal.
-- c1 : client, a1 : artisan, ad : administrateur, a2 : futur administrateur
insert into auth.users (id, email, email_confirmed_at) values ('00000000-0000-0000-0000-0000000000c1', 'c1@test.ma', now()), ('00000000-0000-0000-0000-0000000000a1', 'a1@test.ma', now()),
  ('00000000-0000-0000-0000-0000000000ad', 'ad@test.ma', now()), ('00000000-0000-0000-0000-0000000000a2', 'a2@test.ma', now()), ('00000000-0000-0000-0000-0000000000a3', 'a3@test.ma', null);
insert into administrateurs values ('00000000-0000-0000-0000-0000000000ad');
create temp table t (cle text primary key, id uuid); grant all on t to authenticated;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
insert into profils (id, nom, telephone) values (auth.uid(), 'Artisan Un', '0600000001');
insert into artisans (nom, metier, ville) values ('Artisan U.', 'Plombier', 'Rabat');
insert into t select 'a', id from artisans;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into profils (id, nom, telephone) values (auth.uid(), 'Client Un', '0600000002');

-- Un compte normal n'a accès à rien, un visiteur non plus.
create function pg_temp.tout_refuse() returns void language plpgsql as $$
declare f text;
begin
  foreach f in array array['admin_resume()', 'admin_artisans()', 'admin_demandes(true)', 'admin_avis(true)', 'admin_comptes(true)', 'admin_equipe()',
    'verifier_artisan((select id from t), ''valide'', true, true, true)', 'admin_modifier_artisan((select id from t), ''X Y'', ''Plombier'', ''Rabat'', '''', '''', 1, 1, '''', '''')',
    'admin_masquer_avis(auth.uid(), true)', 'admin_liberer_demande(auth.uid())', 'admin_supprimer_demande(auth.uid())', 'admin_bloquer(auth.uid(), true)',
    'admin_paliers(1, 2, 3, 4)', 'admin_ajouter_admin(''c1@test.ma'')', 'admin_retirer_admin(auth.uid())', 'admin_supprimer_exemples()', 'exiger_admin()', 'noter_journal(''x'', ''y'')'] loop
    perform pg_temp.refuse('select ' || f);
  end loop;
  perform pg_temp.refuse('select * from journal'); perform pg_temp.refuse('select * from notes_internes');
  perform pg_temp.refuse('update profils set bloque = false'); perform pg_temp.refuse('update artisans set motif = ''''');
end $$;
select pg_temp.tout_refuse();
set request.jwt.claim.sub = ''; set role anon;
select pg_temp.refuse('select admin_resume()'); select pg_temp.refuse('select admin_comptes(true)'); select pg_temp.refuse('select admin_supprimer_exemples()');
set role authenticated;

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.egal((admin_resume()->>'a_verifier'), '1', 'un artisan à vérifier');
select verifier_artisan((select id from t), 'refuse', false, false, false, 'Photo de CIN illisible');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select pg_temp.egal((select motif from artisans), 'Photo de CIN illisible', 'motif visible par l''artisan');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select verifier_artisan((select id from t), 'valide', true, true, true);
select admin_modifier_artisan((select id from t), 'Artisan Un', 'Peintre', 'Casablanca', 'Hay Hassani', 'Oulfa', 5, 100, 'Bonjour', 'Rappeler lundi');
select pg_temp.egal((select statut || metier || motif from artisans), 'validePeintre', 'une correction ne relance pas la vérification');
select pg_temp.egal((select admin_artisans()->0->>'note_interne'), 'Rappeler lundi', 'note interne');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into demandes (metier, ville, description) values ('Peintre', 'Casablanca', 'Salon');
insert into t select 'd', id from demandes;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.egal((admin_resume()->>'sans_reponse'), '1', 'demande sans réponse');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1'; select repondre((select id from t where cle = 'd'), 100, 'Bonjour');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1'; select choisir_reponse((select id from t where cle = 'd'), (select id from t where cle = 'a'));
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.egal((admin_resume()->>'sans_reponse'), '0', 'demande avec réponse');
select admin_liberer_demande((select id from t where cle = 'd'));
select pg_temp.refuse($$select admin_liberer_demande((select id from t where cle = 'd'))$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1'; select repondre((select id from t where cle = 'd'), 100, 'Bonjour');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1'; select choisir_reponse((select id from t where cle = 'd'), (select id from t where cle = 'a'));
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1'; select terminer_demande((select id from t where cle = 'd'));
select noter_artisan((select id from t where cle = 'd'), 5, 5, 5, 5, 'Insulte');
select pg_temp.egal((select score from artisans_publics), 46, 'score avec avis');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select admin_masquer_avis((select id from t where cle = 'd'), true);
select pg_temp.egal((select score from artisans_publics), 40, 'avis masqué hors du score');
select pg_temp.egal((select count(*) from avis_publics), 0::bigint, 'avis masqué invisible');
select pg_temp.refuse($$select admin_supprimer_demande((select id from t where cle = 'd'))$$);

-- Blocage
select admin_bloquer('00000000-0000-0000-0000-0000000000a1', true);
select pg_temp.egal((select count(*) from artisans_publics), 0::bigint, 'artisan bloqué hors ligne');
select pg_temp.refuse($$select verifier_artisan((select id from t where cle = 'a'), 'valide', true, true, true)$$);
select pg_temp.refuse($$select admin_bloquer('00000000-0000-0000-0000-0000000000ad', true)$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select pg_temp.refuse($$insert into demandes (metier, ville, description) values ('Peintre', 'Rabat', 'test')$$);
select pg_temp.refuse($$update artisans set nom = 'Autre Nom'$$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select admin_bloquer('00000000-0000-0000-0000-0000000000a1', false);

-- Trophées et équipe
select admin_paliers(2, 3, 10, 30);
select pg_temp.egal((select string_agg(seuil::text, ',' order by rang) from paliers), '2,3,10,30', 'paliers');
select pg_temp.refuse('select admin_paliers(5, 3, 10, 30)'); select pg_temp.refuse('select admin_paliers(null, 3, 10, 30)');
select admin_paliers(1, 3, 10, 25);
select pg_temp.refuse($$select admin_ajouter_admin('a3@test.ma')$$); select pg_temp.refuse($$select admin_ajouter_admin('inconnu@test.ma')$$);
select admin_ajouter_admin(' A2@test.ma ');
select pg_temp.refuse($$select admin_retirer_admin('00000000-0000-0000-0000-0000000000ad')$$);
select admin_retirer_admin('00000000-0000-0000-0000-0000000000a2');
select pg_temp.egal(json_array_length(admin_equipe()->'admins'), 1, 'un seul administrateur');
select pg_temp.egal(json_array_length(admin_equipe()->'journal'), 11, 'journal');
select admin_supprimer_exemples();
reset role;
set request.jwt.claim.sub = '';
truncate auth.users cascade; truncate journal; drop table t;
drop trigger t_verifie on profils; drop function public.t_verifie();
\echo Administration : OK

-- Données de démonstration, toutes inventées et marquées « exemple ».
-- Les comptes n'ont ni mot de passe ni adresse réelle : personne ne peut s'y connecter.
-- Pour tout retirer en une fois : delete from auth.users where email like '%@exemple.invalid';

begin;

create temp table ex_artisans (n int, nom text, metier text, ville text, secteur text, quartier text, exp int, prix int,
  v_id bool, v_met bool, v_ref bool, nb int, q numeric, po numeric, pr numeric, pp numeric) on commit drop;
insert into ex_artisans values
  (1,'Youssef B.','Plombier','Casablanca','Hay Hassani','Oulfa',14,150,true,true,true,42,4.8,4.6,4.7,4.5),
  (2,'Rachid M.','Plombier','Casablanca','Sidi Moumen','Hay Anassi',6,100,true,false,false,9,3.9,3.2,3.6,3.8),
  (3,'Hamza E.','Électricien','Casablanca','Maârif','Derb Ghallef',9,150,true,true,true,31,4.7,4.8,4.5,4.6),
  (4,'Said O.','Électricien','Rabat','Yacoub El Mansour','Hay El Fath',18,200,true,true,false,27,4.6,4.1,4.3,4.4),
  (5,'Khalid T.','Peintre','Marrakech',null,null,11,100,true,true,true,36,4.5,4.7,4.8,4.9),
  (6,'Brahim A.','Menuisier','Fès','Zouagha','Bensouda',22,120,true,true,true,54,4.9,4.2,4.6,4.5),
  (7,'Mustapha L.','Maçon','Tanger','Beni Makada','Bendibane',15,200,true,false,true,18,4.3,3.8,4.0,3.9),
  (8,'Omar Z.','Carreleur','Casablanca','Aïn Chock','Sidi Maârouf',8,120,true,true,false,22,4.4,4.5,4.2,4.3),
  (9,'Anas K.','Climatisation','Agadir',null,null,5,180,true,true,false,7,4.6,4.9,4.4,4.8),
  (10,'Driss F.','Serrurier','Rabat','Agdal-Ryad','Agdal',12,150,true,true,true,25,4.7,4.6,4.1,4.8),
  (11,'Abdellah H.','Plombier','Meknès','Hamria','Hamria (Ville Nouvelle)',10,100,true,true,false,16,4.4,4.0,4.5,4.2),
  (12,'Karim N.','Peintre','Oujda',null,null,3,80,false,false,false,4,4.0,3.5,4.2,3.7),
  (13,'Nabil S.','Électricien','Témara','Témara','Massira 1',7,120,true,true,false,13,4.3,4.4,4.1,4.5),
  (14,'Hassan D.','Maçon','Casablanca','Hay Hassani','Oulfa',12,150,true,true,false,15,4.5,4.3,4.4,4.6);

-- 43 clients : 4 parrains (diamant, or, argent, bronze) et leurs 39 filleuls.
create temp table ex_clients on commit drop as
select g as n, (array['Salma','Mehdi','Khadija','Amine','Imane','Othmane','Nadia','Zakaria','Hind','Reda','Sanaa','Ilyas'])[(g - 1) % 12 + 1]
  || ' ' || (array['Alami','Berrada','Chraibi','Daoudi','El Fassi','Filali','Guessous'])[(g - 1) % 7 + 1] as nom
from generate_series(1, 43) g;

insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at,
  raw_app_meta_data, raw_user_meta_data, confirmation_token, recovery_token, email_change_token_new, email_change, banned_until)
select '00000000-0000-0000-0000-000000000000', md5('anam3ak-' || cle)::uuid, 'authenticated', 'authenticated',
  cle || '@exemple.invalid', '', now(), now(), now(), '{}', '{}', '', '', '', '', now() + interval '100 years'
from (select 'artisan' || n as cle from ex_artisans union all select 'client' || n from ex_clients) t;

insert into public.profils (id, nom, telephone, exemple, classement_visible)
select md5('anam3ak-artisan' || n)::uuid, nom, '000000000', true, false from ex_artisans
union all select md5('anam3ak-client' || n)::uuid, nom, '000000000', true, n <= 4 from ex_clients;

insert into public.artisans (id, user_id, nom, metier, ville, secteur, quartier, experience, deplacement_dh,
  statut, identite_verifiee, metier_verifie, references_verifiees, exemple)
select md5('anam3ak-fiche' || n)::uuid, md5('anam3ak-artisan' || n)::uuid, nom, metier, ville, secteur, quartier, exp, prix,
  'valide', v_id, v_met, v_ref, true from ex_artisans;

insert into public.demandes (id, client_id, artisan_id, metier, ville, secteur, quartier, description, etape, terminee_le)
select md5('anam3ak-demande' || a.n || '-' || i)::uuid, md5('anam3ak-client' || ((a.n * 7 + i) % 43 + 1))::uuid,
  md5('anam3ak-fiche' || a.n)::uuid, a.metier, a.ville, a.secteur, a.quartier, 'Demande d''exemple', 'notee', now()
from ex_artisans a, generate_series(1, a.nb) i;

-- Notes entières dont la moyenne retombe sur celle de la fiche.
insert into public.notes (demande_id, artisan_id, qualite, ponctualite, prix_respecte, proprete)
select md5('anam3ak-demande' || a.n || '-' || i)::uuid, md5('anam3ak-fiche' || a.n)::uuid,
  floor(q) + (i <= round((q - floor(q)) * nb))::int, floor(po) + (i <= round((po - floor(po)) * nb))::int,
  floor(pr) + (i <= round((pr - floor(pr)) * nb))::int, floor(pp) + (i <= round((pp - floor(pp)) * nb))::int
from ex_artisans a, generate_series(1, a.nb) i;

insert into public.parrainages (filleul_id, parrain_id, valide_le)
select md5('anam3ak-client' || n)::uuid,
  md5('anam3ak-client' || case when n <= 29 then 1 when n <= 39 then 2 when n <= 42 then 3 else 4 end)::uuid, now()
from ex_clients where n >= 5;

commit;

# Anam3ak (أنا معاك)

Application web pour chercher et qualifier les artisans au Maroc.

## Ce que fait l'application

- Recherche par métier, ville et quartier (Casablanca, Rabat, Témara, Tanger, Fès, Meknès)
- Score de confiance sur 100 : 40 points de vérifications, 60 points de notes clients
- Comptes clients et artisans, demandes de travaux, accord de l'artisan, puis note après chantier
- Fiches et avis des artisans réservés aux comptes confirmés ; un visiteur ne voit que le nombre d'artisans
- Vérification du numéro par un code à 6 chiffres sur WhatsApp, à activer dans l'administration
- Administration sur `/admin/` : artisans, demandes, avis, comptes, trophées, administrateurs, journal
- Parrainage avec trophées : Bronze (1 filleul validé), Argent (3), Or (10), Diamant (25)

Un filleul est validé quand il note son premier vrai chantier (fait par un autre artisan que son parrain), ou quand sa fiche d'artisan est vérifiée. Pour changer les seuils, modifier la table `paliers`.

## Données d'exemple

`supabase/exemples.sql` crée 14 artisans et 43 clients inventés, marqués « Exemple » sur le site. Pour tout retirer avant le lancement :

```sql
delete from auth.users where email like '%@exemple.invalid';
```

## Fichiers

- `index.html` : pages et styles
- `quartiers.js` : quartiers des six villes, par secteur (à compléter si besoin)
- `api.js` : accès à Supabase
- `app.js` : affichage et interactions
- `logo.svg` : logo

## Base de données (Supabase / PostgreSQL)

- `supabase/migrations/` : la structure de la base, à exécuter dans l'ordre
- `supabase/dumps/schema.sql` : dump de la structure, régénéré à chaque changement
- `supabase/tests/` : tests des droits d'accès et du score
- `supabase/dump.sh` : rejoue les migrations en local, lance les tests et refait le dump

La base est installée sur Supabase (projet anam3ak, région Paris) et le site y est relié.

Pour tester le site en local avec un PostgreSQL local : `supabase/tests/serveur.js`.

**Ne jamais mettre un dump des données dans ce dépôt.** Il est public, et les données contiennent des noms et des téléphones.

La page `/admin/` n'a aucun droit particulier : la base vérifie chaque action.
Après avoir créé son compte sur le site, ajouter le premier administrateur dans l'éditeur SQL de Supabase (les suivants s'ajoutent dans Réglages) :

```sql
insert into public.administrateurs select id from auth.users where email = 'VOTRE_EMAIL';
```

## Code WhatsApp

Supabase Auth crée et compare le code. La fonction `supabase/functions/code-whatsapp` l'envoie par l'API officielle de Meta.

1. Meta : une application avec WhatsApp, un numéro, un jeton permanent et un modèle « authentification » nommé `code_anam3ak`, en français, avec bouton « copier le code »
2. Supabase, Edge Functions > Secrets : `WHATSAPP_TOKEN`, `WHATSAPP_PHONE_ID`, `SEND_SMS_HOOK_SECRET`
3. Supabase, Authentication : activer la connexion par téléphone et le « Send SMS hook » vers la fonction, avec un code de 6 chiffres
4. Administration, Réglages : activer la vérification par WhatsApp

Ces clés ne vont jamais dans ce dépôt. Test : `node --experimental-strip-types supabase/tests/code-whatsapp.mjs`

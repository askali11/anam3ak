# Anam3ak (أنا معاك)

Application web pour chercher et qualifier les artisans au Maroc.

## Ce que fait l'application

- Recherche par métier, ville et quartier (Casablanca, Rabat, Témara, Tanger, Fès, Meknès)
- Score de confiance sur 100 : 40 points de vérifications, 60 points de notes clients
- Comptes clients et artisans, demandes de travaux, accord de l'artisan, puis note après chantier
- Fiches et avis des artisans réservés aux comptes confirmés ; un visiteur ne voit que le nombre d'artisans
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

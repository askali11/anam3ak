# Anam3ak (أنا معاك)

Application web pour chercher et qualifier les artisans au Maroc.

## Ce que fait cette première version

- Recherche par métier, par ville et par quartier (Casablanca, Rabat, Témara, Tanger, Fès, Meknès), avec tri et filtre « entièrement vérifiés »
- Score de confiance sur 100 : 40 points de vérifications, 60 points de notes clients
- Publication d'une demande de travaux et choix d'un artisan
- Note possible seulement après un chantier déclaré terminé
- Inscription d'un artisan

## Limites

C'est un prototype. Les artisans, notes et tarifs sont des exemples inventés. Les données saisies restent dans le navigateur (`localStorage`). Il n'y a pas encore de serveur, de comptes, ni de vérification réelle des justificatifs.

## Lancer

Ouvrir `index.html` dans un navigateur. Aucune installation.

## Fichiers

- `index.html` : pages et styles
- `quartiers.js` : quartiers des six villes, par secteur (à compléter si besoin)
- `app.js` : données d'exemple, calcul du score, interactions
- `logo.svg` : logo

## Base de données (Supabase / PostgreSQL)

- `supabase/migrations/` : la structure de la base, à exécuter dans l'ordre
- `supabase/dumps/schema.sql` : dump de la structure, régénéré à chaque changement
- `supabase/tests/` : tests des droits d'accès et du score
- `supabase/dump.sh` : rejoue les migrations en local, lance les tests et refait le dump

La base est installée sur Supabase (projet anam3ak, région Paris). L'application n'y est pas encore reliée.

**Ne jamais mettre un dump des données dans ce dépôt.** Il est public, et les données contiennent des noms et des téléphones.

Après avoir créé son compte, ajouter le premier administrateur dans l'éditeur SQL de Supabase :

```sql
insert into public.administrateurs select id from auth.users where email = 'VOTRE_EMAIL';
```

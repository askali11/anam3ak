#!/usr/bin/env bash
# Rejoue les migrations sur un PostgreSQL local vide, lance les tests,
# puis enregistre la structure de la base dans supabase/dumps/schema.sql (sans aucune donnée).
# Usage : PGHOST=... PGPORT=... PGUSER=postgres supabase/dump.sh
set -euo pipefail
cd "$(dirname "$0")"
base="anam3ak_test_$$"
createdb "$base"
trap 'dropdb --if-exists "$base"; for r in anon authenticated service_role; do dropuser --if-exists "$r"; done' EXIT
export PGOPTIONS='-c client_min_messages=warning'
psql -qX -v ON_ERROR_STOP=1 -d "$base" -f tests/environnement.sql
for m in migrations/*.sql; do psql -qX -v ON_ERROR_STOP=1 -d "$base" -f "$m"; done
mkdir -p dumps
pg_dump --schema-only --schema=public --no-owner -d "$base" | grep -v -E '^\\(un)?restrict ' > dumps/schema.sql
psql -qXAt -v ON_ERROR_STOP=1 -d "$base" -f tests/droits.sql -f tests/parrainage.sql -f tests/administration.sql -f tests/whatsapp.sql -f tests/reponses.sql -f exemples.sql -f tests/exemples.sql | grep OK$

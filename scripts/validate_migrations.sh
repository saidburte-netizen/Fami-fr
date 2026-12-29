#!/usr/bin/env bash
# Validates the Supabase migrations, seed and RLS policies against a disposable
# PostgreSQL 16 database using the local shim in supabase/tests/00_shim.sql.
#
# Usage:
#   PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres ./scripts/validate_migrations.sh
#
# WARNING: the target must be a disposable local/CI PostgreSQL instance. The shim
# creates the anon/authenticated/service_role roles and the auth/storage schemas;
# never point this at a real Supabase project.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PGHOST="${PGHOST:-127.0.0.1}"
export PGPORT="${PGPORT:-5432}"
export PGUSER="${PGUSER:-postgres}"
export PGCONNECT_TIMEOUT="${PGCONNECT_TIMEOUT:-10}"
export PGOPTIONS="${PGOPTIONS:--c client_min_messages=warning}"
DB="${PMP_TEST_DB:-pmp_validation}"

psql_admin() { psql -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
psql_db() { psql -d "$DB" -v ON_ERROR_STOP=1 "$@"; }

echo "==> PostgreSQL $(psql -d postgres -tAc 'show server_version')  db=$DB"
psql_admin -c "drop database if exists $DB with (force);"
psql_admin -c "create database $DB;"

echo "==> 00_shim.sql (Supabase auth/storage stand-ins for local testing)"
psql_db -q -f "$ROOT/supabase/tests/00_shim.sql"

for f in "$ROOT"/supabase/migrations/*.sql; do
  echo "==> migration $(basename "$f")"
  psql_db -q -f "$f"
done

echo "==> seed.sql (first run)"
psql_db -q -f "$ROOT/supabase/seed.sql" >/dev/null
echo "==> seed.sql (second run, must be idempotent)"
psql_db -q -f "$ROOT/supabase/seed.sql" >/dev/null

echo "==> 01_rls_test.sql"
psql_db -q -f "$ROOT/supabase/tests/01_rls_test.sql"

echo "==> row counts"
psql -d "$DB" -tAc "select 'tables', count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind = 'r'
union all select 'guides', count(*) from public.repair_guides
union all select 'procedures', count(*) from public.diagnostic_procedures
union all select 'processors', count(*) from public.processors
union all select 'devices', count(*) from public.devices
union all select 'firmware', count(*) from public.firmware
union all select 'steps', count(*) from public.repair_guide_steps"

echo "==> dropping disposable database $DB"
psql_admin -c "drop database if exists $DB with (force);"
echo "OK: migrations, seed idempotency and RLS tests passed."

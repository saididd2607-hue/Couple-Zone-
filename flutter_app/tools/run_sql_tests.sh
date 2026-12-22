#!/usr/bin/env bash
# Runs the schema + security tests against a throw-away database on a local PostgreSQL.
# Usage: PGHOST=/tmp PGPORT=5432 PGUSER=postgres tools/run_sql_tests.sh
set -euo pipefail
cd "$(dirname "$0")/../supabase"
DB=cz_test_$$
createdb "$DB"; trap 'dropdb --if-exists "$DB"' EXIT
psql -v ON_ERROR_STOP=1 -q -d "$DB" -f tests/00_supabase_stubs.sql -f migrations/20260101000000_couple_zone_schema.sql -f tests/rls_tests.sql

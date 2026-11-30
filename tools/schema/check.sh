#!/bin/sh
# Loads every migration in supabase/migrations into a throwaway Postgres and
# runs the RLS checks. No Docker and no Supabase project needed.
# Usage: tools/schema/check.sh   (initdb, pg_ctl and psql on PATH, or PG_BIN)
set -eu

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
BIN=${PG_BIN:-$(dirname "$(command -v psql)")}
TMP=$(mktemp -d)
PORT=${PG_PORT:-54329}

cleanup() {
  "$BIN/pg_ctl" -D "$TMP/data" -m immediate stop >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT

"$BIN/initdb" -D "$TMP/data" -U postgres -A trust >/dev/null
"$BIN/pg_ctl" -D "$TMP/data" -o "-p $PORT -k $TMP -c listen_addresses=''" \
  -l "$TMP/log" -w start >/dev/null

run() {
  "$BIN/psql" -h "$TMP" -p "$PORT" -U postgres -d postgres -X -q -o /dev/null \
    -v ON_ERROR_STOP=1 -f "$1"
}
run "$ROOT/tools/schema/supabase_stub.sql"
for f in "$ROOT"/supabase/migrations/*.sql; do run "$f"; done
run "$ROOT/tools/schema/rls_tests.sql"
echo "Schema checks passed."

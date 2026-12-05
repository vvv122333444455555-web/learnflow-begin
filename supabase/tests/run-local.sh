#!/usr/bin/env bash
# Runs SQL tests against a THROWAWAY local Postgres. Never touches a real database.
#
# Usage: supabase/tests/run-local.sh [test-file.sql ...]
#   With no arguments every supabase/tests/*.test.sql file is run.
#
# Load order (mirrors the effective order evidenced in the repo):
#   1. stubs (roles, auth schema, helpers)
#   2. supabase/migrations/*.sql   (timestamp order)
#   3. drizzle/migrations/*.sql    (Phase 1 hardening, applied after 20260726)
#   4. supabase/migrations/2026120*.sql is part of (2); new migrations sort last.
#
# Requires: Postgres 16 server binaries, and root or the postgres OS user.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PGBIN="${PGBIN:-/usr/lib/postgresql/16/bin}"
WORK="${WORK:-/tmp/learnflow-pgtest}"
PORT="${PGTEST_PORT:-54329}"
STUBS="$ROOT/supabase/tests/harness/stubs.sql"

run_as_pg() { if [ "$(id -un)" = "postgres" ]; then "$@"; else runuser -u postgres -- "$@"; fi; }
psql_q() { run_as_pg "$PGBIN/psql" -h "$WORK" -p "$PORT" -U postgres -X -q -v ON_ERROR_STOP=1 "$@"; }

cleanup() { run_as_pg "$PGBIN/pg_ctl" -D "$WORK/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$WORK"; }
trap cleanup EXIT

rm -rf "$WORK"; mkdir -p "$WORK"; chown postgres:postgres "$WORK"
run_as_pg "$PGBIN/initdb" -D "$WORK/data" -U postgres --auth=trust >/dev/null
run_as_pg "$PGBIN/pg_ctl" -D "$WORK/data" -o "-p $PORT -k $WORK -c listen_addresses=''" -l "$WORK/pg.log" -w start >/dev/null

# Build one template database holding the full chain, then clone it per test file
# so tests cannot affect each other.
psql_q -d postgres -c "CREATE DATABASE tmpl" >/dev/null
psql_q -d tmpl -f "$STUBS"
for f in $(ls "$ROOT"/supabase/migrations/*.sql | sort); do
  case "$(basename "$f")" in
    # Files dated after the Phase 1 drizzle work must load AFTER drizzle.
    2026120*|2027*) continue ;;
    # Two functions used by this file are missing from the repo (see gap-shims.sql).
    20260715101211*) psql_q -d tmpl -f "$ROOT/supabase/tests/harness/gap-shims.sql" ;;
  esac
  psql_q -d tmpl -f "$f" >/dev/null 2>"$WORK/err.txt" || { echo "MIGRATION FAILED: $f"; cat "$WORK/err.txt"; exit 1; }
done
for f in $(ls "$ROOT"/drizzle/migrations/*.sql | sort); do
  psql_q -d tmpl -f "$f" >/dev/null 2>"$WORK/err.txt" || { echo "DRIZZLE FAILED: $f"; cat "$WORK/err.txt"; exit 1; }
done
# Baseline template = repo state BEFORE any new migration. Tests apply the new
# migration(s) themselves so they can compare before/after.
psql_q -d postgres -c "UPDATE pg_database SET datistemplate = true WHERE datname = 'tmpl'" >/dev/null

TESTS=("$@")
if [ ${#TESTS[@]} -eq 0 ]; then TESTS=("$ROOT"/supabase/tests/*.test.sql); fi

FAIL=0
for t in "${TESTS[@]}"; do
  name="$(basename "$t" .test.sql)"
  db="t_${name//[^a-zA-Z0-9_]/_}"
  psql_q -d postgres -c "CREATE DATABASE $db TEMPLATE tmpl" >/dev/null
  echo "=== $name ==="
  if out=$(psql_q -d "$db" -v "root=$ROOT" -f "$t" 2>&1); then
    echo "$out" | grep -E "PASS|NOTICE:  (INFO)" | sed -E 's/^psql:[^:]+:[0-9]+: NOTICE:  //' || true
    echo "--> OK ($(echo "$out" | grep -c 'PASS') assertions)"
  else
    echo "$out" | sed -E 's/^psql:[^:]+:[0-9]+: //' | grep -vE "^$" | tail -15
    echo "--> FAILED"; FAIL=1
  fi
done
# Multi-session tests (real parallel connections). Each gets its own clone.
if [ $# -eq 0 ]; then
  for t in "$ROOT"/supabase/tests/*.test.sh; do
    [ -e "$t" ] || continue
    name="$(basename "$t" .test.sh)"; db="t_${name//[^a-zA-Z0-9_]/_}"
    psql_q -d postgres -c "CREATE DATABASE $db TEMPLATE tmpl" >/dev/null
    echo "=== $name (parallel sessions) ==="
    if PGBIN="$PGBIN" WORK="$WORK" PORT="$PORT" DB="$db" ROOT="$ROOT" RUNAS="$(id -un)" bash "$t" 2>&1; then echo "--> OK"; else echo "--> FAILED"; FAIL=1; fi
  done
fi
exit $FAIL

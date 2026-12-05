#!/usr/bin/env bash
# Real parallel sessions against the migrated schema. Env from run-local.sh.
set -uo pipefail
q() { if [ "$RUNAS" = postgres ]; then "$PGBIN/psql" "$@"; else runuser -u postgres -- "$PGBIN/psql" "$@"; fi; }
sql() { q -h "$WORK" -p "$PORT" -U postgres -d "$DB" -X -q -t -A "$@"; }
MIG="$ROOT/supabase/migrations/20261203090000_teacher_invitation_only.sql"
FAILS=0
ok()   { echo "PASS [$1]"; }
bad()  { echo "FAIL [$1] (got: $2, want: $3)"; FAILS=1; }
eq()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "$2" "$3"; fi; }

sql -v ON_ERROR_STOP=1 -f "$MIG" >/dev/null || { echo "migration failed"; exit 1; }
mkuser() { sql -c "select test.make_user('$1@t.local','{\"track\":\"adults\",\"account_type\":\"adult\"}')"; }
claim() { # uid code -> status
  sql -c "select test.call_as('$1','authenticated',\$q\$select public.claim_teacher_invitation('$2')\$q\$)" ; }
mkcode() { sql -c "select (select code from public.teacher_codes where id=(select id from public.teacher_codes order by created_at desc limit 1))" >/dev/null
  sql -c "select test.call_as(a.id,'authenticated','select 1') from auth.users a limit 0" >/dev/null
  sql -c "insert into public.teacher_codes(code,created_by,max_uses) select 'TCH-'||'$1'||'-0000-0000', (select id from auth.users limit 1), $2 returning code" ; }

# --- A: two sessions, one single-use code, fired simultaneously, 20 rounds
wins_total=0; bad_rounds=0
for r in $(seq 1 20); do
  u1=$(mkuser "a1_$r"); u2=$(mkuser "a2_$r")
  code=$(sql -c "insert into public.teacher_codes(code,created_by,max_uses) values ('TCH-R$(printf %03d $r)-AAAA-BBBB',(select id from auth.users limit 1),1) returning code")
  claim "$u1" "$code" > /tmp/cc1_$$ & p1=$!
  claim "$u2" "$code" > /tmp/cc2_$$ & p2=$!
  wait $p1 $p2
  oks=$(cat /tmp/cc1_$$ /tmp/cc2_$$ | grep -c '^ok$')
  uses=$(sql -c "select use_count from public.teacher_codes where code='$code'")
  roles=$(sql -c "select count(*) from public.user_roles where role='teacher' and user_id in ('$u1','$u2')")
  [ "$oks" = 1 ] && [ "$uses" = 1 ] && [ "$roles" = 1 ] || bad_rounds=$((bad_rounds+1))
done
eq "A: 20 races, two sessions, one single-use code: exactly one winner every round" "$bad_rounds" "0"

# --- B: 8 sessions, code with 3 uses
for i in $(seq 1 8); do eval "b$i=$(mkuser "b$i")"; done
code=$(sql -c "insert into public.teacher_codes(code,created_by,max_uses) values ('TCH-MULT-AAAA-BBBB',(select id from auth.users limit 1),3) returning code")
for i in $(seq 1 8); do eval "u=\$b$i"; claim "$u" "$code" > /tmp/cb_${i}_$$ & done; wait
oks=$(cat /tmp/cb_*_$$ | grep -c '^ok$')
eq "B: 8 parallel sessions on a 3-use code: exactly 3 succeed" "$oks" "3"
eq "B: use_count == 3 (never over-consumed)" "$(sql -c "select use_count from public.teacher_codes where code='$code'")" "3"

# --- C: same user, same code, two sessions at once
u=$(mkuser c1)
code=$(sql -c "insert into public.teacher_codes(code,created_by,max_uses) values ('TCH-SAME-AAAA-BBBB',(select id from auth.users limit 1),5) returning code")
claim "$u" "$code" > /tmp/cs1_$$ & claim "$u" "$code" > /tmp/cs2_$$ & wait
eq "C: same user twice in parallel consumes the code once" "$(sql -c "select use_count from public.teacher_codes where code='$code'")" "1"
eq "C: results are one ok + one already_teacher" "$(cat /tmp/cs1_$$ /tmp/cs2_$$ | sort | tr '\n' ,)" "already_teacher,ok,"

# --- D: parallel wrong guesses by ONE user are capped at 5 (no race past the limit)
u=$(mkuser d1)
for i in $(seq 1 12); do claim "$u" "TCH-WRONG-$i" > /tmp/cd_${i}_$$ & done; wait
eq "D: 12 parallel wrong guesses -> exactly 5 logged" "$(sql -c "select count(*) from public.teacher_code_attempts where user_id='$u' and not succeeded")" "5"
eq "D: remaining 7 answered 'throttled'" "$(cat /tmp/cd_*_$$ | grep -c '^throttled$')" "7"

# --- E: parallel guesses from many users never block an unrelated genuine claim
for i in $(seq 1 10); do eval "e$i=$(mkuser "e$i")"; done
for i in $(seq 1 10); do eval "u=\$e$i"; for k in 1 2 3; do claim "$u" "TCH-NOPE-$i$k" >/dev/null & done; done; wait
g=$(mkuser genuine); code=$(sql -c "insert into public.teacher_codes(code,created_by,max_uses) values ('TCH-GOOD-AAAA-BBBB',(select id from auth.users limit 1),1) returning code")
eq "E: genuine new teacher succeeds during a multi-account guessing burst" "$(claim "$g" "$code")" "ok"

rm -f /tmp/cc?_$$ /tmp/cb_*_$$ /tmp/cs?_$$ /tmp/cd_*_$$
exit $FAILS

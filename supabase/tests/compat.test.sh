#!/usr/bin/env bash
# Existing-data safety: seeds realistic accounts, applies the migration, proves nothing
# about them changed; injects a mid-migration failure and proves all-or-nothing.
set -uo pipefail
q() { if [ "$RUNAS" = postgres ]; then "$PGBIN/psql" "$@"; else runuser -u postgres -- "$PGBIN/psql" "$@"; fi; }
sql() { q -h "$WORK" -p "$PORT" -U postgres -d "$DB" -X -q -t -A "$@"; }
MIG="$ROOT/supabase/migrations/20261203090000_teacher_invitation_only.sql"
FAILS=0
eq() { if [ "$2" = "$3" ]; then echo "PASS [$1]"; else echo "FAIL [$1] (got: $2, want: $3)"; FAILS=1; fi; }

# ---- seed: admin, teacher, adult, parent, student-role user + legacy codes ----
sql <<'SQL' >/dev/null
select test.make_user('admin@t.local','{"track":"adults","account_type":"adult"}');
select test.make_user('teacher@t.local','{"track":"adults","account_type":"adult"}');
select test.make_user('adult@t.local','{"track":"adults","account_type":"adult"}');
select test.make_user('parent@t.local','{"track":"kids","account_type":"parent"}');
insert into public.user_roles(user_id,role) select id,'admin'   from auth.users where email='admin@t.local';
insert into public.user_roles(user_id,role) select id,'teacher' from auth.users where email='teacher@t.local';
insert into public.teacher_codes(code,created_by,expires_at,active) values
  ('TCH-1A2B',(select id from auth.users where email='admin@t.local'),null,true),
  ('TN-AAAA-BBBB',(select id from auth.users where email='admin@t.local'),now()+interval '7 days',true);
insert into public.teacher_codes(code,created_by,used_by,used_at,active) values
  ('TCH-USED',(select id from auth.users where email='admin@t.local'),(select id from auth.users where email='teacher@t.local'),now(),true);
SQL

snap() { # stable fingerprint of everything that must not change
  sql <<'SQL'
select 'profiles '    || md5(string_agg(p::text, '|' order by id))        from public.profiles p;
select 'users '       || md5(string_agg(u.id::text||u.email||coalesce(u.raw_user_meta_data::text,''), '|' order by u.id)) from auth.users u;
select 'user_roles '  || md5(string_agg(r::text, '|' order by id))        from public.user_roles r;
select 'codes '       || md5(string_agg(concat_ws(',',c.id,c.code,c.created_by,c.used_by,c.used_at,c.expires_at,c.active), '|' order by c.id)) from public.teacher_codes c;
-- every function/ACL the migration is NOT supposed to touch
select 'funcs '       || md5(string_agg(pg_get_functiondef(p.oid)||coalesce(p.proacl::text,''), '|' order by p.oid::regprocedure::text))
  from pg_proc p where p.pronamespace='public'::regnamespace
   and p.proname not in ('claim_teacher_invitation','self_register_as_teacher','generate_teacher_code') and p.proname <> 'redeem_teacher_code';
select 'policies '    || md5(string_agg(policyname||tablename||coalesce(qual,'')||coalesce(with_check,''), '|' order by schemaname,tablename,policyname)) from pg_policies where schemaname='public';
select 'tbl_acl '     || md5(string_agg(relname||coalesce(relacl::text,''), '|' order by relname)) from pg_class where relnamespace='public'::regnamespace and relkind='r' and relname<>'teacher_code_attempts';
select 'triggers '    || md5(string_agg(tgname||tgrelid::regclass::text, '|' order by tgname,tgrelid::regclass::text)) from pg_trigger where not tgisinternal;
SQL
}

BEFORE=$(snap)
COLS_BEFORE=$(sql -c "select md5(string_agg(column_name||data_type,',' order by column_name)) from information_schema.columns where table_name='teacher_codes'")
USEDBY_BEFORE=$(sql -c "select string_agg(code||':'||coalesce(used_by::text,'-'),',' order by code) from public.teacher_codes")

# ---- mid-failure: inject a division by zero just before COMMIT ----
BROKEN=$(mktemp); sed 's/^COMMIT;/SELECT 1\/0;\nCOMMIT;/' "$MIG" > "$BROKEN"
grep -q '1/0' "$BROKEN" || { echo "FAIL [could not inject failure]"; exit 1; }
sql -v ON_ERROR_STOP=1 -f "$BROKEN" >/dev/null 2>&1; rc=$?
eq "mid-failure: migration exits non-zero" "$([ $rc -ne 0 ] && echo yes || echo no)" "yes"
eq "mid-failure: claim function not created"     "$(sql -c "select to_regprocedure('public.claim_teacher_invitation(text)') is null")" "t"
eq "mid-failure: attempts table not created"     "$(sql -c "select to_regclass('public.teacher_code_attempts') is null")" "t"
eq "mid-failure: self_register still the ORIGINAL open function" "$(sql -c "select prosrc like '%invitation code%' from pg_proc where proname='self_register_as_teacher'")" "f"
eq "mid-failure: teacher_codes columns identical" "$(sql -c "select md5(string_agg(column_name||data_type,',' order by column_name)) from information_schema.columns where table_name='teacher_codes'")" "$COLS_BEFORE"
eq "mid-failure: every fingerprint identical to before" "$(snap | md5sum)" "$(echo "$BEFORE" | md5sum)"
rm -f "$BROKEN"

# ---- real migration ----
sql -v ON_ERROR_STOP=1 -f "$MIG" >/dev/null 2>&1; eq "real migration applies" "$?" "0"
AFTER=$(snap)
for k in profiles users user_roles codes funcs policies tbl_acl triggers; do
  eq "unchanged after migration: $k" "$(echo "$AFTER" | grep "^$k ")" "$(echo "$BEFORE" | grep "^$k ")"
done
eq "code ownership columns (used_by) unchanged" "$(sql -c "select string_agg(code||':'||coalesce(used_by::text,'-'),',' order by code) from public.teacher_codes")" "$USEDBY_BEFORE"
eq "legacy codes only gained columns (count preserved)" "$(sql -c "select count(*) from public.teacher_codes")" "3"
eq "used legacy code backfilled use_count=1" "$(sql -c "select use_count from public.teacher_codes where code='TCH-USED'")" "1"
eq "unused legacy codes use_count=0" "$(sql -c "select sum(use_count) from public.teacher_codes where code in ('TCH-1A2B','TN-AAAA-BBBB')")" "0"

# ---- access after migration ----
as() { sql -c "select test.call_as((select id from auth.users where email='$1@t.local'),'authenticated',\$q\$$2\$q\$)"; }
eq "admin still has_role admin"   "$(as admin "select public.has_role(auth.uid(),'admin')")" "true"
eq "existing teacher still has_role teacher" "$(as teacher "select public.has_role(auth.uid(),'teacher')")" "true"
eq "admin can still read all teacher_codes (RLS)" "$(as admin "select count(*) from public.teacher_codes")" "3"
eq "admin can still generate a code" "$(as admin "select public.generate_teacher_code(null,1,'TCH') like 'TCH-____-____-____'")" "true"
eq "existing teacher claim is idempotent" "$(as teacher "select public.claim_teacher_invitation('TCH-1A2B')")" "already_teacher"
eq "plain adult can claim an outstanding LEGACY weak code" "$(as adult "select public.claim_teacher_invitation('tch-1a2b')")" "ok"
eq "legacy TN- code (with expiry) works for a new adult" "$(sql -c "select test.make_user('adult2@t.local','{\"track\":\"adults\",\"account_type\":\"adult\"}')" >/dev/null; as adult2 "select public.claim_teacher_invitation('TN-AAAA-BBBB')")" "ok"
eq "parent account cannot claim" "$(as parent "select public.claim_teacher_invitation('TCH-USED')")" "not_eligible"
eq "used legacy code cannot be reused" "$(sql -c "select test.make_user('adult3@t.local','{\"track\":\"adults\",\"account_type\":\"adult\"}')" >/dev/null; as adult3 "select public.claim_teacher_invitation('TCH-USED')")" "invalid"
exit $FAILS

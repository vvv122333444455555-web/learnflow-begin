# Database compatibility notes (nothing here has been applied anywhere)

The repository cannot rebuild the live database from scratch, and the live schema has not
been inspected by us. Everything below is either **evidence from the repo** or a
**read-only query for the project owner to run**. Do not treat a gap as fixed until the
query results are in.

## 1. Objects the repo uses but never creates
| Object | Evidence | Verdict |
|---|---|---|
| `is_exercise_owner(uuid, uuid)` | Used by policies in 20260715102030 and drizzle 0000/0001. Only commit mentioning it (`4790edc`) contains REVOKE/GRANT lines, no definition. Listed in the generated `types.ts`. | Pre-existing live object, absent from repo migrations |
| `is_exercise_assigned_to_user(uuid, uuid)` | Same | Same |
| `profiles.account_type = 'child'` | Compared and set in many migrations and the app, but no `profiles_account_type_check` definition exists anywhere in the history; the original table definition allows only adult/parent. | Unknown: the live constraint may differ from the repo |

No migration was ever deleted or renamed (checked across all 170 commits).
The local test harness uses **approximate stand-in bodies** for the two functions
(`supabase/tests/harness/gap-shims.sql`), so tests that depend on them prove nothing about
the live bodies.

Read-only queries to run in the SQL editor:
```sql
select proname, pg_get_function_identity_arguments(oid), prosecdef, proacl
from pg_proc where pronamespace='public'::regnamespace
and proname in ('is_exercise_owner','is_exercise_assigned_to_user','generate_teacher_code',
                'redeem_teacher_code','self_register_as_teacher','submit_exercise','handle_new_user');
select pg_get_functiondef('public.is_exercise_owner(uuid,uuid)'::regprocedure);
select pg_get_functiondef('public.is_exercise_assigned_to_user(uuid,uuid)'::regprocedure);
select conname, pg_get_constraintdef(oid) from pg_constraint where conrelid='public.profiles'::regclass;
select account_type, track, count(*) from public.profiles group by 1,2;
select md5(prosrc) from pg_proc where oid='public.submit_exercise(uuid,jsonb,integer)'::regprocedure;
select md5(prosrc) from pg_proc where oid='public.handle_new_user()'::regprocedure;
select policyname, cmd from pg_policies where tablename in ('exercises','ai_chat_messages') order by 1;
```
The last four queries decide whether the guarded migrations (below) can apply: they compare
function-body hashes with the repo versions and refuse to run on a mismatch.

## 2. Recommended fix (still read-only to start)
1. Owner exports a schema-only dump (`supabase db dump --schema-only`, read-only) and
   shares the two function bodies and the profiles constraints.
2. We add a **baseline migration** that creates the two functions `IF NOT EXISTS` with the
   exact live bodies, and widens/aligns the account_type constraint **only if** the live one
   differs. Impact if the constraint is widened: no row changes; it only permits a value the
   app already references. Not done now because it would be a guess.
3. Until then every new migration in this change set hard-fails on drift instead of guessing.

## 3. Other inconsistencies found
- `generate_teacher_code()` with 0/1 args is ambiguous between two overloads (fixed in the UI by
  passing `_max_uses`; Stage A removes the root cause by delegating the 1-arg form).
- `has_role(uuid, app_role)` is executable by `anon`/`authenticated` for **any** user id, so a
  caller who knows a UUID can learn whether it is an admin/teacher. Low severity (UUIDs are
  unguessable), and RLS policies rely on the grant, so it is left unchanged.
- `admin_exists()` is executable by anon (needed by the bootstrap page). Tied to Stage C.
- Two migration folders (`supabase/migrations` and `drizzle/migrations`) must be applied in a
  specific order (drizzle after 20260726130000); the harness assumes this. Confirm against live.
- `types.ts` is generated; entries for the new RPCs/columns were added by hand and should be
  regenerated after the migrations are applied.

# Admin setup and recovery

This runbook explains how to create an administrator account for LearnFlow **manually**, and how to recover if no administrator can log in. It uses only the Supabase SQL editor. It does not depend on the app, on RLS policies or on function grants.

> **Current status:** the in-app "first admin" bootstrap (`bootstrap_first_admin`) is still enabled. A later, separately approved change will lock it. Until then this procedure is the supported manual alternative. Do not rely on the bootstrap screen once a working admin exists.

Use placeholders only. Never paste real passwords, tokens or other people's personal data into this file, tickets or chat.

---

## 1. Who can do this

Only someone with **owner access to the Supabase project** (the SQL editor runs as the database owner). Nobody else can, and no app user can, which is the point.

## 2. Before you start

1. The person who will become admin needs a normal account whose **email is confirmed**.
   - If they have none, sign up at `/auth` (adult track) and confirm the email. Or add the user in the Supabase dashboard under Authentication, then confirm the email.
2. Decide the exact email. Below it is written as `ADMIN_EMAIL_HERE`. Replace it with the real address only inside the SQL editor, never in this file.

## 3. Check the current state (read-only)

Do any admins exist, and are they usable? This shows IDs and flags only, no emails.

```sql
select ur.user_id,
       u.email_confirmed_at is not null as confirmed,
       u.last_sign_in_at is not null    as has_signed_in,
       u.banned_until
from public.user_roles ur
join auth.users u on u.id = ur.user_id
where ur.role = 'admin';
```

- **One or more rows, `confirmed` true:** an admin exists. You do not need to create another unless you want redundancy (see section 7).
- **Zero rows:** no admin exists. Continue with section 4 now.

## 4. Dry run (changes nothing)

This block always ends with an error on purpose, so **nothing is saved**. It proves the SQL works against your real constraints and triggers.

```sql
do $$
declare v_id uuid;
begin
  select id into v_id from auth.users
   where lower(email) = lower('ADMIN_EMAIL_HERE')
     and email_confirmed_at is not null;
  if v_id is null then
    raise exception 'No confirmed auth user with that email';
  end if;
  insert into public.user_roles(user_id, role)
  values (v_id, 'admin') on conflict do nothing;
  raise exception 'DRY RUN OK - nothing was saved';
end $$;
```

Expected result: the error message `DRY RUN OK - nothing was saved`. Any other error means the real run would also fail. See section 8.

## 5. Real run

The same block **without** the final `raise exception`. It is safe to run more than once, because `on conflict do nothing` stops duplicates.

```sql
do $$
declare v_id uuid;
begin
  select id into v_id from auth.users
   where lower(email) = lower('ADMIN_EMAIL_HERE')
     and email_confirmed_at is not null;
  if v_id is null then
    raise exception 'No confirmed auth user with that email';
  end if;
  insert into public.user_roles(user_id, role)
  values (v_id, 'admin') on conflict do nothing;
end $$;
```

## 6. Verify

1. Re-run the query from section 3. You should see a row with `confirmed` = true.
2. Sign out, then log in at `/admin-login` with that account.
3. Confirm `/admin-dashboard` loads.

If the page says the account is not an admin, sign out fully, sign in again, and re-run the section 3 query to confirm the role row exists.

## 7. Redundancy (recommended)

- Keep **at least two** admin accounts, on separate emails, so one lost credential does not lock you out.
- Store a break-glass credential offline (for example in a password manager with a second trusted holder).
- There is currently **no in-app way to create or remove admins**. Role changes happen only through this SQL procedure. Regular users, teachers and admins cannot change roles from the app.

## 8. If something fails

| Symptom | Likely cause | What to do |
|---|---|---|
| `No confirmed auth user with that email` | Account missing, wrong email, or email not confirmed | Create or confirm the account (section 2), check the spelling, rerun |
| `permission denied` | Ran through the API or a restricted role instead of the SQL editor | Run it in the Supabase SQL editor as the project owner |
| A constraint or trigger error | Unexpected table state | Copy the message and run the checks below, then ask for help |
| Role row exists but login says "not admin" | Stale session, or role not visible | Sign out, sign in again, rerun section 3 |
| The SQL editor is unavailable | Supabase-side issue | Use the Supabase CLI with the database password, or Supabase support |

Diagnostics for a constraint or trigger error (read-only, no personal data):

```sql
select conname, pg_get_constraintdef(oid)
from pg_constraint where conrelid = 'public.user_roles'::regclass;

select tgname, pg_get_triggerdef(oid)
from pg_trigger where tgrelid = 'public.user_roles'::regclass and not tgisinternal;

select policyname, cmd, roles
from pg_policies where tablename = 'user_roles';
```

## 9. Undoing an admin you added

```sql
delete from public.user_roles
where user_id = 'USER_ID_HERE' and role = 'admin';
```

**Risk:** this can leave the system with **zero admins**. Run the section 3 query first and make sure another working admin remains.

## 10. Security notes

- Never put a shared or master password in code or documentation. Admin access is controlled by the account's role in the database, not by a secret in the app.
- Enable multi-factor authentication for admin accounts, turn on leaked-password protection and raise the minimum password length in the Supabase Auth dashboard settings.
- If a password was ever committed to this repository, even in a planning document, treat it as exposed. The repository is public and git history keeps old content. Rotate it anywhere it might have been used.

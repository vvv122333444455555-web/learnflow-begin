# Stage B plan: Google sign-in and adult/child registration (PLAN ONLY)

Status: not implemented. No SQL written, nothing applied. Separate from Stage A
(teacher invitations) and needs its own approval. Stage C (admin bootstrap lock) is
also separate and stays blocked.

## Problem
`handle_new_user` gives any signup without track metadata (Google, other OAuth) the
defaults adult / adults. Adult accounts get AI chat. So a child, or a parent who meant
to register a child, can land in an adult account with AI chat, with no choice offered.

## Design
1. Unknown track stays unknown. A signup with no track/account_type metadata gets
   `profiles.track = NULL` (setup incomplete) instead of "adults". Email signups that
   choose a track on the form behave as today.
2. `/account-setup` page. Every signed-in user with `track IS NULL` is sent here from
   `workspaceHome` and the `_authenticated` guard. Two choices:
   - "I am an adult (18+) learning for myself" -> checkbox "I confirm I am 18 or older".
   - "I am a parent/guardian registering for a child" -> parent account, kids track.
   No child self-registration. Managed child profiles are NOT part of this stage.
3. Adult confirmation, minimum safeguard only. New columns `profiles.adult_confirmed_at`
   (timestamptz) and `adult_confirmation_version` (int). Clients cannot write them
   (the existing profile-update trigger blocks privileged columns; extend its list).
   Set only through a SECURITY DEFINER `confirm_adult_account()` RPC that also sets
   track = adults. The UI never calls this verified age: it is a self-declaration that
   deters, it does not prove age.
4. AI chat gate. AI chat needs `adult_confirmed_at IS NOT NULL`:
   - `ai-chat` edge function returns 403 `age_confirmation_required` before any Gemini call.
   - `ai_chat_messages` insert policy requires the confirmation. Reading your own
     history is unchanged.
   - `canUseAdultAi` in `security-rules.ts` requires the confirmation too.
5. Existing users. Profiles that already have a track are NOT changed. Existing adults
   without a confirmation see a one-time confirmation prompt before AI chat; their
   account and data stay as they are. Profiles with NULL track (if any) get the chooser.
6. `handle_new_user`. Re-issue from the effective body (drizzle 0001), with exactly one
   change: no default track. The live definition must be read first (`pg_get_functiondef`),
   with grants and triggers checked, before anything replaces it.
7. UI details. Adult sign-up checkbox; clear "check your email" message after signup;
   Google button routes to `/account-setup` when the track is missing; the kids
   microphone and AI chat stay off.

## Files expected to change
`supabase/migrations/<new>_account_track_setup.sql`; `src/routes/account-setup.tsx` (new);
`src/lib/workspace-guard.ts`, `src/lib/security-rules.ts` (+ tests); `src/routes/auth.tsx`;
`supabase/functions/ai-chat/index.ts`; `types.ts`; SQL tests in `supabase/tests/`.

## Preflight before any Stage B migration (read-only, run by the project owner)
- `pg_get_functiondef` of `handle_new_user`, `set_my_student_track`,
  `profiles_block_privileged_updates`.
- The live `profiles` constraints, including `profiles_account_type_check`.
- Count of profiles by (track, account_type), and how many have NULL track.
- Policies and grants on `profiles` and `ai_chat_messages`.

## Rollback
Restore the previous `handle_new_user` body and the previous insert policy, and revert
the edge function. The new nullable columns can stay, since they are harmless.

## Tests
SQL: a no-metadata signup gets NULL track; the client cannot write `adult_confirmed_at`;
the RPC sets it once; the insert policy denies unconfirmed adults; existing profiles are
byte-identical before and after (same checksum approach as `compat.test.sh`).
Unit: guard routing for NULL track; `canUseAdultAi`.

## Honest limitation
Self-declared 18+ is a speed bump, not age verification. Child AI chat and microphone
remain disabled regardless.

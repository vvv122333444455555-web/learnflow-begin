# Development log

Nothing below has been committed, pushed or applied to the live Supabase database.

## 2026-12-03 / 04 — Stage 1 and Stage A
- `docs/ADMIN_SETUP.md` runbook; hardcoded password removed from `.lovable/plan.md` (rotate it if it was ever real; git history keeps it).
- Stage A: teacher registration by admin-issued invitation only (`20261203090000`), per-user throttle (5/h, 15/day, no global block), stronger codes, closed `self_register_as_teacher` and unthrottled `redeem_teacher_code`. 55 SQL assertions + parallel-session race tests + existing-data/mid-failure tests.

## 2026-12-05 — medium-priority security and Stage B
- **Exercise answers** (`20261205090000`, unapplied): students receive content through `list_my_exercises()` with answer keys removed; matching is shuffled per student and graded through a permutation; direct student SELECT on `exercises` dropped. App falls back to the old read until the RPC exists. Guarded by a hash of `submit_exercise`.
- **Video embeds**: strict allowlist (`src/lib/video-embed.ts`), https only, iframe rebuilt from a validated id, `sandbox`. Previously any URL (even `javascript:`) reached an iframe and `includes("youtube.com")` accepted lookalike hosts.
- **Edge functions** (`ai-chat`, `generate-image`): strict bearer parsing + `getUser(token)`, origin-allowlist CORS (no `*`), JSON errors, body size caps, durable per-user rate limits for chat (60 s/1 h/24 h counted from `ai_chat_messages`), in-memory limit for image generation, server-side chat history (client history ignored). `verify_jwt` stays `false` on purpose (token verified in code).
  - **Deployment note:** CORS allows `*.lovable.app`, `*.lovableproject.com`, `*.lovable.dev` and localhost by default. A custom production domain must be added to the `ALLOWED_ORIGINS` secret (comma-separated exact origins) or browsers will block the calls. That secret was NOT changed.
- **Stage B** (`20261205100000`, unapplied): `account_setup_required` flag for OAuth sign-ups, `/account-setup` chooser (adult + 18+ self-confirmation, or parent), `adult_confirmed_at`, chat gate in edge function and RLS insert policy. Existing accounts untouched; existing adults need one click to confirm before AI chat.
- **Kids prep**: Unit 1 content validator + tests (found no content errors), microphone-free allowlist test, activity keys, `20261205110000` per-account progress table (`learner_id` ready for managed child profiles).
- Compatibility findings: `docs/COMPATIBILITY.md`.

## Remaining task list
1. (Owner) Run the read-only queries in `docs/COMPATIBILITY.md`; verify a working admin live.
2. (Owner) Decide on applying Stage A, exercise protection, Stage B, progress — each independently, app deployed first for the exercise one.
3. (Owner) Install deps / run CI for the full typecheck and build (not possible in this sandbox).
4. Stage C: lock admin bootstrap — blocked until an admin is verified and recovery reviewed.
5. Baseline migration for the two live-only functions once their bodies are shared.
6. Unit 1: routes `/kids/unit-1/...`, activity components for the 16 kinds, progress hook calling `record_kids_activity`, results page, teacher guide/printables, QA.
7. Regenerate `types.ts` and `routeTree.gen.ts` with the real generators (both were hand-edited).
8. Optional: email-bound teacher invitations; revoke/reissue weak legacy teacher codes; server-side URL validation for `video_url`.

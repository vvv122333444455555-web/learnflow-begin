# Security architecture
- Maintain the existing authenticated AI endpoint rather than replacing working integrations; enforce the child gate there before inference or persistence.
- Child AI and checkout remain disabled until verified parental consent and guided content safeguards are operational.
- Browser updates cannot change protected profile fields; security-invoker triggers distinguish direct client writes from narrowly validated security-definer RPCs.
- Registration for the kids product creates a parent account; legacy child accounts retain their records and cannot self-convert to bypass safeguards.
- Parent relationships are provisioned by administrators using verified account IDs, never claimed by a child or teacher.
- Subscription activation RPCs stay disabled until a future integration verifies payment, prices and duration on the server.
- Complimentary access uses a separate administrator-checked RPC with fixed terms and no paid invoice so it cannot impersonate payment verification.
# Supplemental course units
- Keep supplemental unit lessons and completion separate from legacy numbered lessons and enrollment counters, so new content never reinterprets prior progress.
- Store curated unit exercise questions without keys in exercises, keys in staff-only unit_answer_keys, and submit through submit_unit_exercise into existing exercise_submissions; a submission trigger prevents the legacy grading path from bypassing this boundary.
- Course catalogue and course-detail pages are leaf routes; use non-nested lesson/unit routes with the same public URLs so parent pages cannot hide their content.

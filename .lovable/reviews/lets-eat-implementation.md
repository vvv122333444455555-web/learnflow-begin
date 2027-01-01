# Let's Eat! — implementation and verification

## Where to find it
- Learners: Courses → English A1 — Beginning → **Open Let's Eat!**. The courses catalogue also links to the unit.
- Teachers/admins: Teacher dashboard → **Let's Eat! · English A1 · Unit 1**.

## Added
- Five lessons in the supplied order: Food Words; Food We Can Make and Lunch Talk; Want and Need; A, An, Some and Any; Use English.
- Supplied vocabulary, examples, lunch dialogue, Mia and Ben readings, listening script, partner speaking prompts and writing tasks.
- Thirteen saved activity sets covering MCQ, matching, gap-fill, true/false, dialogue ordering, reading/listening comprehension and the supplied five-question unit quiz.
- Explanatory feedback after submission and retries (up to 100 attempts per activity).
- Saved writing with a staff feedback action. Speaking is practice only; neither speaking nor open writing is falsely auto-graded.
- Staff-only guide, suggested answer key and activity keys; links to the existing teacher results pages.
- Supplemental completion displayed as five unit lessons, with the latest results for the two parts of the supplied unit quiz aggregated together.

## Reused and extended
Existing courses, enrollments, exercises, exercise_submissions, ExercisePlayer, application shell, role checks, speech playback and teacher results tools are reused.

Additive course_units and unit_lessons identify supplemental content. unit_lesson_progress tracks it without changing enrollment counters. unit_answer_keys and unit_teacher_resources separate private keys from learner content. unit_writing persists teacher-reviewed practice. New authenticated actions validate access, submit into the existing submissions table, enforce sequential completion and save/review writing.

Original course content and the 24-lesson A1 course count remain intact. The test account's existing enrollment counter remained at 0 after it completed all five supplemental lessons. No real learner record was edited. Course pages' nesting was corrected while keeping their public URLs, because parent catalogue/detail screens previously intercepted the lesson and new unit screens.

## Passed checks
- Current type/build validation: build OK.
- Real temporary enrolled learner: all five lesson pages loaded and all 13 activity sets were answered through the running UI. Server-stored scores equaled their expected maxima.
- All five lesson completions saved; reloading showed 5/5 lesson progress and a 5/5 unit quiz result.
- Retry submission saved; guided writing saved for lessons 3 and 5.
- Learner answer-key and teacher-resource requests returned no private rows; anonymous key requests exposed no rows.
- Attempting to complete Lesson 5 before previous lessons was rejected.
- Learner access to the staff page was redirected away.
- Staff page opened under the owner's real account (teacher + admin): guide, private answer keys, five lesson navigation and Mia/Ben content were verified.
- Existing teacher results page opened the new unit quiz, under both the owner and a temporary teacher-only account.
- Staff writing feedback saved and persisted after reloading on a temporary fixture.
- Administrator access to the learner workspace was redirected away.
- Learner layout checked at 390px with no horizontal overflow.
- Temporary test submissions, unit progress, writing, enrollment and associated notifications were removed after checking.

Repeatable integration checks are retained in tests/lets-eat.integration.py and tests/lets-eat.teacher.py and tests/lets-eat.feedback.py. They require valid appropriate testing sessions; the learner check requires a fresh temporary account enrolled in English A1.

## Limitations and items not checked
- No media files were supplied. Picture matching remains clearly marked teacher-led with unfilled picture assets. A description-based matching activity was added; its descriptions are supplementary material, not claimed to be supplied images.
- Audio uses existing browser speech playback or the teacher reading the supplied script. Audible playback quality was not verified; no audio/video URL was invented.
- Curated unit lessons are read-only in the teacher interface. Existing teacher tools display unit submissions; editing and cloning curated unit lessons into the builder were not added, because the existing builder expects embedded answer keys. Writing review is available through the unit staff screen.
- Teacher-only access was also verified with a temporary teacher account, including private resources and denial of the learner workspace. Staff writing feedback was saved on a temporary fixture and remained after reloading; this save was tested as administrator, not as a classroom-linked teacher.
- Unenrolled learner access was not tested end-to-end; database rules require an enrollment for lesson reads and every learner write.
- The supplied answer key mentions checks that are absent from the supplied lessons. Those missing questions were not invented. Practice C remains teacher-discussed rather than falsely auto-marking one possible meaning as the only answer.
- This was not a full-platform security audit. Existing non-unit exercises' embedded keys were not changed; private-key isolation applies to the new curated unit.
- Earlier Hello, English! and Phase 1 work are outside this update. No payments or unrelated feature was implemented.

No publish or deployment action was taken. Lovable Cloud schema/content changes apply to the shared data service; publishing the changed learner and teacher pages still requires owner approval.

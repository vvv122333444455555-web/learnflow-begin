# Let's Eat! — inspection before integration

## Package reviewed
All seven files were read: the structured JSON, student lessons, practice activities, teacher guide, suggested answer key, integration prompt and README.

The five lessons are, in this order:
1. Food Words
2. Food We Can Make and Lunch Talk
3. Want and Need
4. A, An, Some and Any
5. Use English

The JSON is a summary, not the complete lesson material. Integration needs the examples, dialogues, Mia and Ben readings, listening script and practice tasks from the Markdown files as well.

## Destination is not yet unambiguous
The package identifies **Everybody Up 3 — Unit 1 themes**, but does not specify a LearnFlow course or CEFR level. The live platform has English courses A1 through C2; none is named Everybody Up 3. There is no stored mapping from Everybody Up 3 to those courses.

The English A1 course is **الإنجليزية - البداية** (English — Beginning), with 24 lesson slots. The English A2 course is **الإنجليزية - ما قبل المتوسط** (English — Pre-intermediate), with 28 slots. Either selection would be a guess. Existing lesson content must not be overwritten to make room for this unit.

**Implementation is held until you identify the intended course and level.** No course, enrollment, exercise, submission or progress row was changed during this inspection. Nothing was published or deployed.

## Existing pieces to reuse
- **Course and lesson pages:** existing course details and numbered lesson page, plus LessonContentView for vocabulary, examples, dialogue and quick checks. Rich content currently lives in a code-based lookup; there are no public units or lessons tables.
- **Exercises:** exercises and ExercisePlayer support matching, multiple choice, gap-fill, true/false, ordering and flashcards.
- **Quiz results:** submit_exercise stores attempts and scores in exercise_submissions, validates access, and applies each exercise's attempt limit.
- **Completion:** enrollments and mark_lesson_complete enforce sequential completion against each course's existing lesson count. They cannot independently identify completion of an additional unit yet.
- **Teachers:** exercise_collections/exercise_templates and the teacher library support copying templates into editable teacher exercises; the builder and results page support editing supported exercises and reviewing submissions.
- **Audio:** existing browser speech playback can read the provided listening scripts. No image, audio or video URL is supplied in the ZIP.

## Required changes once the destination is confirmed
These are inspection findings, not applied changes:
- Add a non-destructive unit/lesson-to-course mapping, or an equivalent supported extension, so the new material does not replace existing numbered lessons or reinterpret prior completion.
- Retain existing course completion semantics. If the new unit is supplemental rather than assigned to unused course slots, it needs independent unit completion records; existing enrollment counters alone are insufficient.
- Protect answer keys on the server. Existing exercises store correct answers in the same content JSON learners fetch, so hiding a visible answer-key panel would not satisfy the requirement. New-unit learner reads need sanitized questions and submission-time feedback without exposing the full key; teacher reads must remain authorized.
- Keep practice attempts/retries explicit. The existing exercise submission method returns a score but no per-question explanatory feedback; the new unit needs an authorized feedback response after submission.

## Activity coverage and limitations
- Matching, MCQ, gap-fill, true/false and dialogue ordering: supported by existing exercise types.
- Reading: supported as lesson material with follow-up supported questions; not a separately graded reading exercise type.
- Listening: provided scripts can use browser playback or be read by a teacher; audio files are unfilled.
- Speaking prompts and open writing: not automatically graded by the existing submission engine. They must be retained as practice and teacher-reviewed work, not given fake automatic scores. Persisting standalone writing or teacher speaking observations may require an additive review model.
- Picture matching: no picture assets are included. Media must remain explicitly unfilled until real assets are provided or local artwork is approved; no fabricated URLs.

## Content inconsistencies to handle transparently
- The suggested answer key mentions “potato” for Lesson 1 and “fruit salad” for Lesson 2, but the matching questions do not appear in the supplied student checks; do not silently invent them.
- Practice C's bare sentences can permit either want or need in context. Treat the suggested key as model answers or rewrite the task with clear context rather than falsely marking a valid alternative wrong.
- The final JSON true/false item refers to Ben, so it must display the Ben practice reading, not only the Mia lesson reading.

## Verification status
Archive and live schema inspection are complete. Learner access, quiz submission, new-unit completion and teacher access have **not** been tested because the unit has not been integrated. The earlier Hello, English! work remains separate and unwired; it is not used as the Let's Eat! destination.

import type { Activity, Lesson, MCQ } from "../../data/kids-unit1.ts";

/** Activities that listen/read/tap only. "speak" is intentionally included: it must stay microphone-free. */
export const MIC_FREE_KINDS = new Set<Activity["kind"]>([
  "flashcards", "listen-repeat", "match", "mcq", "order", "build", "fill", "memory", "speak",
  "alphabet-chart", "alphabet-train", "missing-letter", "trace", "sound-hunt", "spell", "card",
]);

/** Stable id for saving progress: lesson number + position + kind. Changing order changes ids, so append, don't reorder. */
export function activityKey(lessonN: number, index: number, kind: Activity["kind"]): string {
  return `l${lessonN}.a${index}.${kind}`;
}

function checkMcq(where: string, m: MCQ, errs: string[]) {
  if (!m.q?.trim()) errs.push(`${where}: empty question`);
  if (!Array.isArray(m.options) || m.options.length < 2) errs.push(`${where}: needs at least 2 options`);
  else {
    if (!Number.isInteger(m.answer) || m.answer < 0 || m.answer >= m.options.length) errs.push(`${where}: answer index out of range`);
    if (new Set(m.options.map((o) => o.trim())).size !== m.options.length) errs.push(`${where}: duplicate options`);
  }
  if (!m.why?.trim()) errs.push(`${where}: missing explanation`);
}

/** Returns a list of human-readable problems; empty means the content is internally consistent. */
export function validateLessons(lessons: readonly Lesson[]): string[] {
  const errs: string[] = [];
  const nums = lessons.map((l) => l.n);
  if (new Set(nums).size !== nums.length) errs.push("duplicate lesson numbers");
  for (const l of lessons) {
    const L = `lesson ${l.n}`;
    if (!l.title?.trim()) errs.push(`${L}: missing title`);
    if (!l.objectives?.length) errs.push(`${L}: no objectives`);
    if (!l.dialogue?.length) errs.push(`${L}: empty dialogue`);
    if (!l.activities?.length) errs.push(`${L}: no activities`);
    if (!l.quiz?.length) errs.push(`${L}: no quiz`);
    l.quiz?.forEach((m, i) => checkMcq(`${L} quiz ${i + 1}`, m, errs));
    l.activities.forEach((a, i) => {
      const W = `${L} activity ${i + 1} (${a.kind})`;
      if (!MIC_FREE_KINDS.has(a.kind)) errs.push(`${W}: kind not in the microphone-free allowlist`);
      if (!a.title?.trim()) errs.push(`${W}: missing title`);
      switch (a.kind) {
        case "mcq": a.items.forEach((m, j) => checkMcq(`${W} item ${j + 1}`, m, errs)); break;
        case "match": case "memory":
          if (a.pairs.length < 2) errs.push(`${W}: needs at least 2 pairs`);
          if (new Set(a.pairs.map((p) => p.right)).size !== a.pairs.length) errs.push(`${W}: duplicate right-hand values make matching ambiguous`);
          break;
        case "fill": a.items.forEach((it, j) => { if (!it.options.includes(it.answer)) errs.push(`${W} item ${j + 1}: answer not among options`); }); break;
        case "missing-letter": a.items.forEach((it, j) => { if (!it.options.includes(it.answer)) errs.push(`${W} item ${j + 1}: answer not among options`); }); break;
        case "sound-hunt": a.items.forEach((it, j) => { if (!Number.isInteger(it.answer) || it.answer < 0 || it.answer >= it.options.length) errs.push(`${W} item ${j + 1}: answer index out of range`); }); break;
        case "flashcards": if (!a.cards.length) errs.push(`${W}: no cards`); break;
        case "listen-repeat": case "speak": if (!a.phrases.length) errs.push(`${W}: no phrases`); break;
        case "build": if (!a.sentences.length) errs.push(`${W}: no sentences`); break;
        case "order": if (a.lines.length < 2) errs.push(`${W}: needs at least 2 lines`); break;
        case "alphabet-train": case "trace": if (!a.letters.length) errs.push(`${W}: no letters`); break;
        case "spell": if (!a.words.length) errs.push(`${W}: no words`); break;
      }
    });
  }
  return errs;
}

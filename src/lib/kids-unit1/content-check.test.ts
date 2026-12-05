import { describe, it as test } from "node:test";
import { strict as assert } from "node:assert";
import { LESSONS } from "../../data/kids-unit1.ts";
import { activityKey, validateLessons, MIC_FREE_KINDS } from "./content-check.ts";

describe("Kids Unit 1 content", () => {
  test("exactly the four approved lessons, in order", () => {
    assert.deepEqual(LESSONS.map((l) => [l.n, l.title]), [[1, "Hello!"], [2, "What's Your Name?"], [3, "The Alphabet"], [4, "Meet My Friends"]]);
  });
  test("content is internally consistent (answers in range, no duplicates, nothing empty)", () => {
    assert.deepEqual(validateLessons(LESSONS), []);
  });
  test("no activity can require a microphone", () => {
    for (const l of LESSONS) for (const a of l.activities) assert.ok(MIC_FREE_KINDS.has(a.kind), a.kind);
  });
  test("activity keys are unique within the unit", () => {
    const keys = LESSONS.flatMap((l) => l.activities.map((a, i) => activityKey(l.n, i, a.kind)));
    assert.equal(new Set(keys).size, keys.length);
  });
  test("validator actually catches bad content", () => {
    const bad: any = [{ n: 1, title: "x", objectives: ["o"], dialogue: [{ speaker: "adam", text: "a" }], quiz: [{ q: "q", options: ["a", "a"], answer: 5, why: "" }],
      activities: [{ kind: "match", title: "m", pairs: [{ left: "1", right: "r" }, { left: "2", right: "r" }] }, { kind: "record-voice", title: "v" }] }];
    const errs = validateLessons(bad).join("|");
    for (const needle of ["answer index out of range", "duplicate options", "missing explanation", "duplicate right-hand", "microphone-free allowlist"]) assert.ok(errs.includes(needle), needle);
  });
});

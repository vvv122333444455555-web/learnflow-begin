import { describe, it as test } from "node:test";
import { strict as assert } from "node:assert";
import { evaluateChatAccess } from "./chat-access.ts";
import { canUseAdultAi } from "../../../src/lib/security-rules.ts";

describe("chat access: server and client rules agree", () => {
  const cases: Array<[any, boolean]> = [
    [null, false], [{ account_type: "child", track: "kids" }, false], [{ account_type: "parent", track: "kids" }, false],
    [{ account_type: "adult", track: "kids" }, false], [{ account_type: "adult", track: "adults" }, true],
    [{ account_type: "adult", track: "adults", adult_confirmed_at: null }, false],
    [{ account_type: "adult", track: "adults", adult_confirmed_at: "2026-01-01T00:00:00Z" }, true],
    [{ account_type: "parent", track: "kids", adult_confirmed_at: "2026-01-01T00:00:00Z" }, false],
  ];
  for (const [p, want] of cases) test(JSON.stringify(p), () => {
    assert.equal(evaluateChatAccess(p).allowed, want);
    assert.equal(canUseAdultAi(p), want);
  });
  test("distinguishes the age-confirmation case for the UI", () => {
    assert.deepEqual(evaluateChatAccess({ account_type: "adult", track: "adults", adult_confirmed_at: null }), { allowed: false, code: "age_confirmation_required" });
  });
});

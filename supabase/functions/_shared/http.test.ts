import { describe, it as test } from "node:test";
import { strict as assert } from "node:assert";
import { allowedOrigin, corsHeaders, bearerToken, makeMemoryLimiter } from "./http.ts";

describe("edge CORS", () => {
  test("no wildcard, ever", () => {
    assert.equal(corsHeaders("https://evil.example")["Access-Control-Allow-Origin"], undefined);
    assert.equal(corsHeaders(null)["Access-Control-Allow-Origin"], undefined);
    assert.ok(!Object.values(corsHeaders("https://x.lovable.app")).includes("*"));
  });
  test("allows Lovable previews, localhost and explicit extras", () => {
    for (const o of ["https://app.lovable.app", "https://id-preview--abc.lovable.app", "https://abc.lovableproject.com", "http://localhost:8080"])
      assert.equal(allowedOrigin(o), o, o);
    assert.equal(allowedOrigin("https://learnflow.example", "https://learnflow.example, https://b.example"), "https://learnflow.example");
  });
  test("rejects lookalikes", () => {
    for (const o of ["https://lovable.app.evil.example", "https://evillovable.app", "http://app.lovable.app", "https://learnflow.example"])
      assert.equal(allowedOrigin(o), null, o);
  });
  test("always sends Vary: Origin", () => assert.equal(corsHeaders("https://evil.example").Vary, "Origin"));
});

describe("bearer parsing", () => {
  test("accepts only well-formed bearer tokens", () => {
    assert.equal(bearerToken("Bearer abc.def.ghi"), "abc.def.ghi");
    for (const h of [null, "", "abc", "Basic abc", "Bearer ", "Bearer a b", "bearer\tx y"]) assert.equal(bearerToken(h as any), null, String(h));
  });
});

describe("memory limiter", () => {
  test("blocks over the limit, reports retry, and recovers", () => {
    let t = 0; const check = makeMemoryLimiter([{ windowMs: 60_000, max: 3 }, { windowMs: 3_600_000, max: 5 }], () => t);
    for (let i = 0; i < 3; i++) assert.equal(check("u").allowed, true);
    const blocked = check("u"); assert.equal(blocked.allowed, false); assert.ok(blocked.retryAfterSec > 0);
    assert.equal(check("other").allowed, true, "keys are independent");
    t = 61_000; assert.equal(check("u").allowed, true);
    t = 62_000; assert.equal(check("u").allowed, true);
    t = 63_000; assert.equal(check("u").allowed, false, "hourly cap (5) reached");
    t = 3_700_000; assert.equal(check("u").allowed, true);
  });
});

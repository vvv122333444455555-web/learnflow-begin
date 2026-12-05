// Run with: bun test supabase/functions/generate-image
import { describe, it, expect, mock, beforeEach } from "bun:test";
const state: any = { user: { id: "t1" }, roles: [{ role: "teacher" }] };
mock.module("jsr:@supabase/supabase-js@2", () => ({
  createClient: () => ({
    auth: { getUser: async () => state.user ? { data: { user: state.user }, error: null } : { data: { user: null }, error: { message: "x" } } },
    from: () => ({ select: () => ({ eq: async () => ({ data: state.roles, error: null }) }) }),
  }),
}));
let handler: (r: Request) => Promise<Response>;
const env: Record<string, string> = { SUPABASE_URL: "http://x", SUPABASE_ANON_KEY: "a", GEMINI_API_KEY: "k" };
(globalThis as any).Deno = { serve: (h: any) => { handler = h; }, env: { get: (k: string) => env[k] } };
await import("./index.ts");
let calls = 0;
beforeEach(() => {
  state.user = { id: "t" + Math.random() }; state.roles = [{ role: "teacher" }]; calls = 0;
  (globalThis as any).fetch = async () => { calls++; return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ inlineData: { data: "AAA", mimeType: "image/png" } }] } }] }), { status: 200 }); };
});
const call = (body: any, headers: Record<string, string> = { authorization: "Bearer a.b.c", origin: "https://app.lovable.app" }) =>
  handler(new Request("https://f/gi", { method: "POST", headers, body: JSON.stringify(body) }));
describe("generate-image", () => {
  it("requires a bearer token and a valid user", async () => {
    expect((await call({ word: "cat" }, {})).status).toBe(401);
    state.user = null; expect((await call({ word: "cat" })).status).toBe(401); expect(calls).toBe(0);
  });
  it("teachers only", async () => {
    for (const roles of [[], [{ role: "admin" }], [{ role: "student" }]]) { state.roles = roles; expect((await call({ word: "cat" })).status).toBe(403); }
    expect(calls).toBe(0);
  });
  it("works for a teacher, CORS is allowlisted", async () => {
    const r = await call({ word: "cat" }); expect(r.status).toBe(200); expect((await r.json()).image).toStartWith("data:image/png");
    expect((await call({ word: "cat" }, { authorization: "Bearer a.b.c", origin: "https://evil.example" })).headers.get("access-control-allow-origin")).toBeNull();
  });
  it("per-user rate limit (7th request in a minute)", async () => {
    let last = 200; for (let i = 0; i < 7; i++) last = (await call({ word: "cat" })).status; expect(last).toBe(429);
  });
  it("rejects empty / long words", async () => {
    expect((await call({ word: "" })).status).toBe(400); expect((await call({ word: "a".repeat(61) })).status).toBe(400);
  });
});

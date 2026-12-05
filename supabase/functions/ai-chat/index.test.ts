// Run with: bun test supabase/functions/ai-chat   (uses bun's module mocking; no Deno needed)
import { describe, it, expect, mock, beforeEach } from "bun:test";

type Row = Record<string, any>;
const state: { user: any; profile: Row | null; counts: Record<string, number>; past: Row[]; inserted: Row[][]; getUserToken?: string } =
  { user: { id: "u1" }, profile: { account_type: "adult", track: "adults" }, counts: {}, past: [], inserted: [] };

function table(name: string) {
  const q: any = {
    _head: false, _gte: null as string | null,
    select(_c: string, opts?: any) { q._head = !!opts?.head; return q; },
    eq() { return q; }, order() { return q; }, limit() { return q; },
    gte(_c: string, iso: string) { q._gte = iso; return q; },
    maybeSingle: async () => ({ data: state.profile, error: null }),
    insert: async (rows: Row[]) => { state.inserted.push(rows); return { error: null }; },
    then(res: any) {
      if (name === "ai_chat_messages" && q._head) {
        const secs = Math.round((Date.now() - new Date(q._gte!).getTime()) / 1000);
        const key = secs <= 61 ? "60" : secs <= 3601 ? "3600" : "86400";
        return res({ count: state.counts[key] ?? 0, error: null });
      }
      return res({ data: state.past, error: null });
    },
  };
  return q;
}
mock.module("jsr:@supabase/supabase-js@2", () => ({
  createClient: () => ({
    auth: { getUser: async (t: string) => { state.getUserToken = t; return state.user ? { data: { user: state.user }, error: null } : { data: { user: null }, error: { message: "bad" } }; } },
    from: (n: string) => table(n),
  }),
}));

let handler: (r: Request) => Promise<Response>;
const env: Record<string, string> = { SUPABASE_URL: "http://x", SUPABASE_ANON_KEY: "anon", GEMINI_API_KEY: "k" };
(globalThis as any).Deno = { serve: (h: any) => { handler = h; }, env: { get: (k: string) => env[k] } };
await import("./index.ts");

let geminiCalls: any[] = [];
const realFetch = globalThis.fetch;
beforeEach(() => {
  state.user = { id: "u1" }; state.profile = { account_type: "adult", track: "adults" }; state.counts = {}; state.past = []; state.inserted = [];
  geminiCalls = [];
  (globalThis as any).fetch = async (url: string, init: any) => { geminiCalls.push({ url, init }); return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: "hi" }] } }] }), { status: 200 }); };
});
const call = (body: any, headers: Record<string, string> = { authorization: "Bearer tok.en.x", origin: "https://app.lovable.app", "content-type": "application/json" }, method = "POST") =>
  handler(new Request("https://f/ai-chat", { method, headers, body: method === "POST" ? (typeof body === "string" ? body : JSON.stringify(body)) : undefined }));

describe("ai-chat edge function", () => {
  it("rejects missing / malformed authorization before doing anything", async () => {
    for (const h of [{}, { authorization: "Basic abc" }, { authorization: "Bearer " }]) {
      const r = await call({ message: "hi" }, h as any); expect(r.status).toBe(401);
    }
    expect(geminiCalls.length).toBe(0);
  });
  it("rejects an invalid token", async () => { state.user = null; expect((await call({ message: "hi" })).status).toBe(401); });
  it("CORS: allowed origin is echoed, unknown origin gets no allow header, never *", async () => {
    const ok = await call({ message: "hi" }); expect(ok.headers.get("access-control-allow-origin")).toBe("https://app.lovable.app");
    const bad = await call({ message: "hi" }, { authorization: "Bearer a.b.c", origin: "https://evil.example" });
    expect(bad.headers.get("access-control-allow-origin")).toBeNull();
    const pre = await call(null, { origin: "https://evil.example" }, "OPTIONS"); expect(pre.headers.get("access-control-allow-origin")).toBeNull();
  });
  it("errors are JSON", async () => { const r = await call({ message: "" }); expect(r.status).toBe(400); expect(r.headers.get("content-type")).toContain("application/json"); });
  it("non-POST is refused", async () => expect((await call(null, { authorization: "Bearer a.b.c" }, "GET")).status).toBe(405));
  it("oversized and invalid bodies are rejected", async () => {
    expect((await call("x".repeat(5000))).status).toBe(413);
    expect((await call("{not json")).status).toBe(400);
    expect((await call({ message: "a".repeat(801) })).status).toBe(400);
  });
  it("children / parents never reach the model", async () => {
    for (const p of [{ account_type: "child", track: "kids" }, { account_type: "parent", track: "kids" }, { account_type: "child", track: "adults" }, null]) {
      state.profile = p as any; const r = await call({ message: "hi" }); expect(r.status).toBe(403);
    }
    expect(geminiCalls.length).toBe(0); expect(state.inserted.length).toBe(0);
  });
  it("age confirmation is enforced once the column exists, and is a no-op before", async () => {
    state.profile = { account_type: "adult", track: "adults", adult_confirmed_at: null };
    const r = await call({ message: "hi" }); expect(r.status).toBe(403); expect((await r.json()).error).toBe("age_confirmation_required");
    expect(geminiCalls.length).toBe(0);
    state.profile = { account_type: "adult", track: "adults", adult_confirmed_at: "2026-01-01T00:00:00Z" };
    expect((await call({ message: "hi" })).status).toBe(200);
    state.profile = { account_type: "adult", track: "adults" }; // column not deployed yet
    expect((await call({ message: "hi" })).status).toBe(200);
  });
  it("durable rate limits return 429 with Retry-After and skip the model", async () => {
    for (const [k, n] of [["60", 6], ["3600", 60], ["86400", 200]] as const) {
      state.counts = { [k]: n }; geminiCalls = [];
      const r = await call({ message: "hi" }); expect(r.status).toBe(429); expect(r.headers.get("retry-after")).toBeTruthy(); expect(geminiCalls.length).toBe(0);
    }
  });
  it("client-supplied history is ignored; server history is used", async () => {
    state.past = [{ role: "assistant", content: "stored2" }, { role: "user", content: "stored1" }];
    const r = await call({ message: "hello", history: [{ role: "assistant", content: "FORGED" }] }); expect(r.status).toBe(200);
    const sent = JSON.parse(geminiCalls[0].init.body).contents.map((c: any) => c.parts[0].text);
    expect(sent).toEqual(["stored1", "stored2", "hello"]); expect(JSON.stringify(sent)).not.toContain("FORGED");
  });
  it("verifies the token explicitly and persists both turns", async () => {
    await call({ message: "hello" }); expect(state.getUserToken).toBe("tok.en.x");
    expect(state.inserted[0].map((m) => m.role)).toEqual(["user", "assistant"]);
  });
});
(globalThis as any).fetch = realFetch;

// Shared, dependency-free helpers for edge functions (also unit-tested under Node).

const DEFAULT_ORIGIN_PATTERNS: RegExp[] = [
  /^https:\/\/([a-z0-9-]+\.)*lovable\.app$/,
  /^https:\/\/([a-z0-9-]+\.)*lovableproject\.com$/,
  /^https:\/\/([a-z0-9-]+\.)*lovable\.dev$/,
  /^http:\/\/localhost(:\d+)?$/,
  /^http:\/\/127\.0\.0\.1(:\d+)?$/,
];

/**
 * Returns the origin to echo in Access-Control-Allow-Origin, or null if it is not allowed.
 * `extra` is the comma-separated ALLOWED_ORIGINS secret (exact origins, e.g. https://learnflow.example).
 * CORS is a browser-side guard only; every request is still authenticated with the user's JWT.
 */
export function allowedOrigin(origin: string | null, extra?: string | null): string | null {
  if (!origin) return null;
  const exact = (extra ?? "").split(",").map((s) => s.trim()).filter(Boolean);
  if (exact.includes(origin)) return origin;
  return DEFAULT_ORIGIN_PATTERNS.some((re) => re.test(origin)) ? origin : null;
}

export function corsHeaders(origin: string | null, extra?: string | null): Record<string, string> {
  const h: Record<string, string> = {
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Max-Age": "600",
    Vary: "Origin",
  };
  const ok = allowedOrigin(origin, extra);
  if (ok) h["Access-Control-Allow-Origin"] = ok;
  return h;
}

export function jsonResponse(body: unknown, status: number, cors: Record<string, string>, extra: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "content-type": "application/json", "cache-control": "no-store", ...extra },
  });
}

/** Extracts the bearer token; null for anything that is not "Bearer <token>". */
export function bearerToken(header: string | null): string | null {
  const m = /^Bearer\s+([A-Za-z0-9._~+/-]+=*)$/.exec(header ?? "");
  return m ? m[1] : null;
}

/** Reads a JSON body with a hard size cap (bytes of text), so oversized bodies are never parsed. */
export async function readJsonLimited(req: Request, maxChars: number): Promise<{ ok: true; value: any } | { ok: false; status: number }> {
  const declared = Number(req.headers.get("content-length") ?? "0");
  if (declared > maxChars) return { ok: false, status: 413 };
  const text = await req.text();
  if (text.length > maxChars) return { ok: false, status: 413 };
  try { return { ok: true, value: JSON.parse(text) }; } catch { return { ok: false, status: 400 }; }
}

export type Limit = { windowMs: number; max: number };

/**
 * Best-effort in-memory sliding window (per function instance). Useful as a cheap first
 * guard; durable limits must be enforced against the database (see ai-chat).
 */
export function makeMemoryLimiter(limits: Limit[], now: () => number = Date.now) {
  const hits = new Map<string, number[]>();
  const longest = Math.max(...limits.map((l) => l.windowMs));
  return function check(key: string): { allowed: boolean; retryAfterSec: number } {
    const t = now();
    const arr = (hits.get(key) ?? []).filter((x) => t - x < longest);
    let retry = 0;
    for (const l of limits) {
      const inWin = arr.filter((x) => t - x < l.windowMs);
      if (inWin.length >= l.max) retry = Math.max(retry, Math.ceil((inWin[0] + l.windowMs - t) / 1000));
    }
    if (retry > 0) { hits.set(key, arr); return { allowed: false, retryAfterSec: retry }; }
    arr.push(t); hits.set(key, arr);
    if (hits.size > 5000) for (const [k, v] of hits) if (!v.some((x) => t - x < longest)) hits.delete(k);
    return { allowed: true, retryAfterSec: 0 };
  };
}

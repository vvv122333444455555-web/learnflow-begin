// Supabase Edge Function: generate-image
// Generates a simple, kid-safe illustration for a flashcard word using
// Gemini's image model (free tier). The prompt is always built by the
// server from a short word/phrase — the caller never controls the raw
// prompt text sent to the model, which keeps output predictable and safe.
// Only teachers may call this (checked via has_role).

//
// Security model (verify_jwt = false in config.toml because the token is verified here):
// strict bearer parsing + auth.getUser(token), teacher role required, size-capped body,
// origin-allowlist CORS (no "*"), and a best-effort in-memory per-user rate limit. The
// in-memory limit is per function instance only; the teacher-only gate is the real control.

import { createClient } from "jsr:@supabase/supabase-js@2";
import { bearerToken, corsHeaders, jsonResponse, makeMemoryLimiter, readJsonLimited } from "../_shared/http.ts";

const MAX_WORD_LEN = 60;
const limiter = makeMemoryLimiter([{ windowMs: 60_000, max: 6 }, { windowMs: 3_600_000, max: 60 }]);

Deno.serve(async (req) => {
  const cors = corsHeaders(req.headers.get("origin"), Deno.env.get("ALLOWED_ORIGINS"));
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, cors);

  try {
    const token = bearerToken(req.headers.get("Authorization"));
    if (!token) return jsonResponse({ error: "Not authenticated" }, 401, cors);

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: `Bearer ${token}` } } },
    );

    const { data: userData, error: userErr } = await supabase.auth.getUser(token);
    if (userErr || !userData.user) return jsonResponse({ error: "Not authenticated" }, 401, cors);

    // Only teachers can generate images (this is a content-authoring tool, not a student-facing one).
    const { data: roles } = await supabase.from("user_roles").select("role").eq("user_id", userData.user.id);
    if (!roles?.some((r: any) => r.role === "teacher")) return jsonResponse({ error: "Teachers only" }, 403, cors);

    const rl = limiter(userData.user.id);
    if (!rl.allowed) return jsonResponse({ error: "طلبات كثيرة، حاول بعد قليل" }, 429, cors, { "Retry-After": String(rl.retryAfterSec) });

    const parsed = await readJsonLimited(req, 1000);
    if (!parsed.ok) return jsonResponse({ error: parsed.status === 413 ? "Request too large" : "Invalid JSON" }, parsed.status, cors);
    const word = parsed.value?.word;
    if (typeof word !== "string" || !word.trim()) return jsonResponse({ error: "Empty word" }, 400, cors);
    if (word.length > MAX_WORD_LEN) return jsonResponse({ error: "الكلمة طويلة جدًا" }, 400, cors);

    // The server builds the entire prompt — the word is only ever inserted as a
    // plain noun phrase inside a fixed, safe template. This is what keeps
    // automatic (no-human-review) generation reasonably safe for a kids platform.
    const safeWord = word.replace(/[^\p{L}\p{N}\s'-]/gu, "").trim().slice(0, MAX_WORD_LEN);
    const prompt = `A simple, friendly, colorful cartoon illustration for a children's vocabulary flashcard depicting: "${safeWord}". Flat design, clean background, no text or letters in the image, safe and appropriate for young children, cheerful style.`;

    const apiKey = Deno.env.get("GEMINI_API_KEY");
    if (!apiKey) return jsonResponse({ error: "Image generation is not configured yet (missing API key)" }, 503, cors);

    const aiRes = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-image:generateContent`,
      {
        method: "POST",
        headers: { "content-type": "application/json", "x-goog-api-key": apiKey },
        body: JSON.stringify({
          contents: [{ role: "user", parts: [{ text: prompt }] }],
          generationConfig: { responseModalities: ["IMAGE"] },
        }),
      },
    );

    if (!aiRes.ok) {
      const errText = await aiRes.text();
      console.error("Gemini image API error:", aiRes.status, errText);
      return jsonResponse({ error: "تعذر توليد الصورة، حاول مرة أخرى" }, 502, cors);
    }

    const aiData = await aiRes.json();
    const part = aiData.candidates?.[0]?.content?.parts?.find((p: any) => p.inlineData);
    if (!part?.inlineData?.data) {
      return jsonResponse({ error: "لم يتم توليد صورة، جرّب كلمة أخرى" }, 502, cors);
    }

    const mime = part.inlineData.mimeType || "image/png";
    const dataUrl = `data:${mime};base64,${part.inlineData.data}`;

    return jsonResponse({ image: dataUrl }, 200, cors);
  } catch (e) {
    console.error("generate-image function error:", e);
    return jsonResponse({ error: "خطأ غير متوقع" }, 500, cors);
  }
});

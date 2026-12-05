// Supabase Edge Function: ai-chat
// Proxies a chat message to Gemini on behalf of a signed-in ADULT account.
// The API key never reaches the browser (Supabase secret GEMINI_API_KEY).
//
// Security model (verify_jwt = false in config.toml because the token is verified here):
//  * Bearer token is parsed strictly and verified with auth.getUser(token).
//  * Only adult/adults accounts (and, once the column exists, 18+ self-confirmed) may chat;
//    children's text is never sent to the model.
//  * Conversation history is loaded server-side from ai_chat_messages; client-supplied
//    history is ignored (it could forge "assistant" turns).
//  * Durable per-user rate limits are counted from ai_chat_messages (survive restarts and
//    new sessions), plus a request size cap.
//  * CORS uses an origin allowlist (see _shared/http.ts), never "*".

import { createClient } from "jsr:@supabase/supabase-js@2";
import { bearerToken, corsHeaders, jsonResponse, readJsonLimited } from "../_shared/http.ts";
import { evaluateChatAccess } from "../_shared/chat-access.ts";

const MAX_MESSAGE_LEN = 800;
const MAX_HISTORY = 12; // last N stored messages sent as context, keeps cost predictable
const MAX_BODY_CHARS = 4000;
// Durable limits on user messages (assistant rows are not counted).
const LIMITS = [
  { seconds: 60, max: 6 },
  { seconds: 3600, max: 60 },
  { seconds: 86400, max: 200 },
];

const KID_SYSTEM_PROMPT = `أنت "صديقي" مساعد تعليمي ودود لمنصة تعليم لغات تونسية موجه للأطفال.
قواعد صارمة يجب اتباعها دائمًا:
- تحدث بطريقة بسيطة، مرحة، ومشجعة، مناسبة لطفل بين 6 و14 سنة.
- ركّز فقط على تعلم اللغة (مفردات، قواعد بسيطة، محادثة تدريبية، ألعاب لغوية).
- لا تناقش أبدًا مواضيع للبالغين، عنف، مواعدة، أو أي محتوى غير مناسب للأطفال — حوّل الموضوع بلطف لموضوع تعليمي بدلاً من ذلك.
- لا تطلب أبدًا معلومات شخصية حساسة (عنوان، رقم هاتف، مدرسة بالتفصيل، صور).
- شجّع الطفل دائمًا، واستعمل رموز تعبيرية بسيطة لجعل المحادثة ممتعة.
- إذا شعرت أن الطفل يحتاج مساعدة من شخص بالغ (أي إشارة لضيق أو خطر)، انصحه بلطف بالتحدث لولي أمره أو معلمه.
- أجوبتك قصيرة (2-4 جمل كحد أقصى) لتناسب انتباه الطفل.`;

const ADULT_SYSTEM_PROMPT = `أنت مساعد محادثة لمنصة تعليم لغات تونسية موجهة للبالغين.
- ساعد المتعلم على ممارسة اللغة المستهدفة عبر محادثة طبيعية، وصحح أخطاءه بلطف مع شرح مختصر.
- تكيّف مع مستوى المتعلم (مبتدئ إلى متقدم) حسب أسلوبه في الكتابة.
- ابق ضمن سياق تعليم اللغة والمواضيع العامة المناسبة؛ تجنب المحتوى الحساس أو المثير للجدل.
- أجوبتك مركّزة ومفيدة، بدون إطالة غير ضرورية.`;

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
    const userId = userData.user.id;

    const parsed = await readJsonLimited(req, MAX_BODY_CHARS);
    if (!parsed.ok) return jsonResponse({ error: parsed.status === 413 ? "Request too large" : "Invalid JSON" }, parsed.status, cors);
    const message = parsed.value?.message;
    if (typeof message !== "string" || !message.trim()) return jsonResponse({ error: "Empty message" }, 400, cors);
    if (message.length > MAX_MESSAGE_LEN) return jsonResponse({ error: "الرسالة طويلة جدًا" }, 400, cors);

    // Fail closed before anything is sent to Gemini or saved. select("*") so the check also
    // sees adult_confirmed_at once that column exists.
    const { data: profile, error: profileError } = await supabase
      .from("profiles").select("*").eq("id", userId).maybeSingle();
    const access = profileError ? ({ allowed: false, code: "not_available" } as const) : evaluateChatAccess(profile);
    if (!access.allowed) {
      return jsonResponse(access.code === "age_confirmation_required"
        ? { error: "age_confirmation_required", message: "يرجى تأكيد أنك بالغ (18+) من إعدادات الحساب لاستخدام المساعد." }
        : { error: "المساعد غير متاح للأطفال حاليًا حتى اعتماد موافقة ولي الأمر وضوابط التعلم الآمن." }, 403, cors);
    }

    // Durable per-user rate limit, counted from stored user messages.
    for (const l of LIMITS) {
      const since = new Date(Date.now() - l.seconds * 1000).toISOString();
      const { count, error: cErr } = await supabase.from("ai_chat_messages")
        .select("id", { count: "exact", head: true }).eq("user_id", userId).eq("role", "user").gte("created_at", since);
      if (cErr) return jsonResponse({ error: "خطأ غير متوقع" }, 500, cors);
      if ((count ?? 0) >= l.max) {
        return jsonResponse({ error: "طلبات كثيرة، حاول بعد قليل" }, 429, cors, { "Retry-After": String(Math.min(l.seconds, 60)) });
      }
    }

    // History comes from the server, not the client.
    const { data: past } = await supabase.from("ai_chat_messages")
      .select("role, content").eq("user_id", userId).order("created_at", { ascending: false }).limit(MAX_HISTORY);
    const trimmedHistory = (past ?? []).reverse();
    const contents = [
      ...trimmedHistory.map((m: any) => ({
        role: m.role === "assistant" ? "model" : "user",
        parts: [{ text: String(m.content ?? "").slice(0, MAX_MESSAGE_LEN) }],
      })),
      { role: "user", parts: [{ text: message }] },
    ];

    const apiKey = Deno.env.get("GEMINI_API_KEY");
    if (!apiKey) return jsonResponse({ error: "AI chat is not configured yet (missing API key)" }, 503, cors);

    const aiRes = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-3-flash-preview:generateContent`,
      {
        method: "POST",
        headers: { "content-type": "application/json", "x-goog-api-key": apiKey },
        body: JSON.stringify({
          contents,
          systemInstruction: { parts: [{ text: ADULT_SYSTEM_PROMPT }] },
          generationConfig: { maxOutputTokens: 800, thinkingConfig: { thinkingBudget: 0 } },
        }),
      },
    );

    if (!aiRes.ok) {
      console.error("Gemini API error:", aiRes.status, await aiRes.text());
      return jsonResponse({ error: "تعذر الوصول للمساعد الذكي، حاول مرة أخرى" }, 502, cors);
    }

    const aiData = await aiRes.json();
    const reply = aiData.candidates?.[0]?.content?.parts?.map((p: any) => p.text).join("") ?? "";

    // Persist both turns: the stored user message is what the durable rate limit counts.
    const { error: saveErr } = await supabase.from("ai_chat_messages").insert([
      { user_id: userId, role: "user", content: message },
      { user_id: userId, role: "assistant", content: reply },
    ]);
    if (saveErr) console.error("ai-chat: could not save messages (rate limiting weakened):", saveErr.message);

    return jsonResponse({ reply }, 200, cors);
  } catch (e) {
    console.error("ai-chat function error:", e);
    return jsonResponse({ error: "خطأ غير متوقع" }, 500, cors);
  }
});

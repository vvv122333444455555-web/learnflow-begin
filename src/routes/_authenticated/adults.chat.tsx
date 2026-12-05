import { authorizeWorkspace } from "@/lib/workspace-guard";
import { pageHead } from "@/lib/page-head";
import { createFileRoute, Link } from "@tanstack/react-router";
import { useRoleGuard } from "@/hooks/use-role-guard";
import { useEffect, useState } from "react";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { AiChatWidget } from "@/components/ai-chat-widget";

export const Route = createFileRoute("/_authenticated/adults/chat")({
  beforeLoad: () => authorizeWorkspace(["student"]),
  head: () => pageHead("مساعد تعلم اللغات للكبار", "مساعد تعلم اللغات للكبار في منصة LearnFlow لتعلم اللغات."),
  component: AdultsChat,
});

function AdultsChat() {
  const ready = useRoleGuard(["student"], { track: "adults" });
  // null = unknown/not required (column not deployed yet); false = must confirm 18+ first.
  const [confirmed, setConfirmed] = useState<boolean | null>(null);
  const [box, setBox] = useState(false);
  useEffect(() => {
    if (!ready) return;
    (async () => {
      const { data: u } = await supabase.auth.getUser();
      if (!u.user) return;
      const { data: p } = await supabase.from("profiles").select("*").eq("id", u.user.id).maybeSingle();
      const row = p as { adult_confirmed_at?: string | null } | null;
      setConfirmed(row && "adult_confirmed_at" in row ? Boolean(row.adult_confirmed_at) : true);
    })();
  }, [ready]);
  if (!ready || confirmed === null) return null;

  if (!confirmed) {
    return (
      <div className="min-h-screen bg-background p-6" dir="rtl">
        <div className="max-w-md mx-auto space-y-4 mt-16">
          <h1 className="text-2xl font-bold">تأكيد العمر لاستخدام المساعد</h1>
          <p className="text-muted-foreground text-sm">المساعد الذكي مخصّص للبالغين. هذا إقرار ذاتي وليس تحققًا من العمر.</p>
          <label className="flex items-start gap-2 text-sm"><input type="checkbox" className="mt-1" checked={box} onChange={(e) => setBox(e.target.checked)} /> أُقرّ بأنني أبلغ 18 سنة أو أكثر.</label>
          <button disabled={!box} className="w-full py-3 rounded-xl text-white font-semibold disabled:opacity-50" style={{ background: "var(--gradient-hero)" }}
            onClick={async () => { const { error } = await supabase.rpc("confirm_adult_account"); if (error) toast.error(error.message); else setConfirmed(true); }}>
            تأكيد ومتابعة
          </button>
          <Link to="/adults" className="block text-sm text-muted-foreground">← لوحة التحكم</Link>
        </div>
      </div>
    );
  }

  return (
    <div className="min-h-screen bg-background p-6" dir="rtl">
      <div className="max-w-3xl mx-auto space-y-3">
        <Link to="/adults" className="text-sm text-muted-foreground">← لوحة التحكم</Link>
        <h1 className="text-2xl font-bold">محادثة مع المساعد الذكي</h1>
        <AiChatWidget palette="adult" />
      </div>
    </div>
  );
}

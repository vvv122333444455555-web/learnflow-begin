import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useEffect, useState } from "react";
import { Loader2 } from "lucide-react";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { pageHead } from "@/lib/page-head";
import { getWorkspaceRole, needsAccountSetup, workspaceHome } from "@/lib/security-rules";

export const Route = createFileRoute("/_authenticated/account-setup")({
  head: () => pageHead("إعداد الحساب", "اختر نوع حسابك في منصة LearnFlow."),
  component: AccountSetup,
});

type Choice = "adult" | "parent";

/**
 * One-time chooser for accounts created without a track (e.g. Google sign-in).
 * - "adult": requires the 18+ self-confirmation (a deterrent, NOT verified age).
 * - "parent": parent/guardian account for the Kids section. No child profile is created here.
 * Everything is decided server-side by complete_account_setup(); this page only asks.
 */
function AccountSetup() {
  const navigate = useNavigate();
  const [checking, setChecking] = useState(true);
  const [choice, setChoice] = useState<Choice | null>(null);
  const [confirmed, setConfirmed] = useState(false);
  const [busy, setBusy] = useState(false);

  // Anyone who does not need setup (existing users, teachers, admins) is sent to their normal home.
  useEffect(() => {
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      if (!auth.user) { await navigate({ to: "/auth" }); return; }
      const [roles, profile] = await Promise.all([
        supabase.from("user_roles").select("role").eq("user_id", auth.user.id),
        supabase.from("profiles").select("*").eq("id", auth.user.id).maybeSingle(),
      ]);
      if (roles.error || profile.error || !profile.data) { toast.error("تعذر التحقق من الحساب"); return; }
      const role = getWorkspaceRole((roles.data ?? []).map((r) => r.role));
      if (!needsAccountSetup(role, profile.data as { account_setup_required?: boolean | null })) {
        await navigate({ to: workspaceHome(role, profile.data.track) });
        return;
      }
      setChecking(false);
    })().catch(() => toast.error("تعذر التحقق من الحساب"));
  }, [navigate]);

  const submit = async () => {
    if (!choice || busy) return;
    if (choice === "adult" && !confirmed) { toast.error("يرجى تأكيد أنك بالغ (18 سنة فأكثر)"); return; }
    setBusy(true);
    try {
      const { data, error } = await supabase.rpc("complete_account_setup", { _choice: choice, _adult_confirmed: choice === "adult" ? confirmed : false });
      if (error) throw error;
      const profile = data as { track: string | null } | null;
      await navigate({ to: workspaceHome("student", profile?.track ?? null) });
    } catch (e) {
      toast.error(e instanceof Error ? e.message : "تعذر حفظ الاختيار");
    } finally { setBusy(false); }
  };

  if (checking) return <div className="min-h-screen flex items-center justify-center"><Loader2 className="w-6 h-6 animate-spin" /></div>;

  return (
    <div className="min-h-screen flex items-center justify-center p-6 bg-background" dir="rtl">
      <div className="w-full max-w-lg space-y-5">
        <div>
          <h1 className="text-3xl font-bold">أهلاً بك! لنُكمل إعداد حسابك</h1>
          <p className="text-muted-foreground mt-2">اختر نوع الحساب المناسب. لا يمكن تغيير هذا الاختيار لاحقًا من هذه الصفحة.</p>
        </div>

        <button type="button" onClick={() => setChoice("adult")}
          className={`w-full text-right p-4 rounded-2xl border-2 ${choice === "adult" ? "border-primary bg-primary/5" : "border-border"}`}>
          <div className="font-bold text-lg">💼 أنا بالغ وأتعلّم لنفسي</div>
          <div className="text-sm text-muted-foreground">مسارات الكبار والتمارين ومساعد المحادثة.</div>
        </button>
        {choice === "adult" && (
          <label className="flex items-start gap-3 p-3 rounded-xl bg-muted text-sm">
            <input type="checkbox" className="mt-1" checked={confirmed} onChange={(e) => setConfirmed(e.target.checked)} />
            <span>أُقرّ بأنني أبلغ 18 سنة أو أكثر. (إقرار ذاتي — لا يُعدّ تحققًا من العمر.)</span>
          </label>
        )}

        <button type="button" onClick={() => setChoice("parent")}
          className={`w-full text-right p-4 rounded-2xl border-2 ${choice === "parent" ? "border-pink-500 bg-pink-50" : "border-border"}`}>
          <div className="font-bold text-lg">🎨 أنا ولي أمر وأسجّل لطفلي</div>
          <div className="text-sm text-muted-foreground">حساب ولي أمر لقسم الأطفال. لا يُنشأ ملف للطفل هنا، والمحادثة الذكية والميكروفون غير مفعّلين للأطفال.</div>
        </button>

        <button type="button" onClick={submit} disabled={!choice || busy || (choice === "adult" && !confirmed)}
          className="w-full py-3 rounded-xl font-semibold text-white disabled:opacity-50 flex items-center justify-center gap-2"
          style={{ background: "var(--gradient-hero)" }}>
          {busy && <Loader2 className="w-4 h-4 animate-spin" />} متابعة
        </button>
      </div>
    </div>
  );
}

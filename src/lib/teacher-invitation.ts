/**
 * Teacher registration is invitation-only. The database function
 * `claim_teacher_invitation` returns one of these statuses instead of raising,
 * so failed attempts are recorded server-side for throttling.
 */
export type TeacherClaimStatus = "ok" | "already_teacher" | "invalid" | "throttled" | "not_eligible";

const STATUSES: readonly string[] = ["ok", "already_teacher", "invalid", "throttled", "not_eligible"];

export function isTeacherClaimStatus(value: unknown): value is TeacherClaimStatus {
  return typeof value === "string" && STATUSES.includes(value);
}

/** True when the account is now (or already was) a teacher account. */
export function claimGrantedTeacherAccess(status: TeacherClaimStatus): boolean {
  return status === "ok" || status === "already_teacher";
}

/** User-facing Arabic message. Deliberately does not say WHY a code is invalid. */
export function teacherClaimMessage(status: TeacherClaimStatus): string {
  switch (status) {
    case "ok":
      return "مرحبًا بك كمعلّم! أكمل ملفك الشخصي";
    case "already_teacher":
      return "حسابك معلّم بالفعل";
    case "throttled":
      return "محاولات كثيرة غير صحيحة. حاول مجددًا بعد نحو ساعة، أو تواصل مع الإدارة.";
    case "not_eligible":
      return "لا يمكن تحويل هذا الحساب إلى حساب معلّم. استخدم بريدًا إلكترونيًا آخر لحساب المعلّم.";
    case "invalid":
    default:
      return "الرمز غير صالح أو منتهي أو مستخدم. تحقق منه أو اطلب رمزًا جديدًا من الإدارة.";
  }
}

/** Normalise what the user typed; the server normalises again and is the authority. */
export function normalizeInvitationCode(raw: string): string {
  return raw.trim().toUpperCase();
}

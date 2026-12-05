export type ChatProfile = {
  account_type?: string | null;
  track?: string | null;
  adult_confirmed_at?: string | null;
} & Record<string, unknown>;

export type ChatAccess = { allowed: true } | { allowed: false; code: "not_available" | "age_confirmation_required" };

/**
 * AI chat is for adult accounts only. Once the database has the adult_confirmed_at column
 * (Stage B migration) the account must also have self-confirmed 18+. Until the column exists
 * the check behaves exactly as before. Self-confirmation is a deterrent, not age verification.
 */
export function evaluateChatAccess(profile: ChatProfile | null | undefined): ChatAccess {
  if (!profile || profile.account_type !== "adult" || profile.track !== "adults") return { allowed: false, code: "not_available" };
  if ("adult_confirmed_at" in profile && !profile.adult_confirmed_at) return { allowed: false, code: "age_confirmation_required" };
  return { allowed: true };
}

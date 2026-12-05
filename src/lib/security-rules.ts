export type WorkspaceRole = "admin" | "teacher" | "student";

export function getWorkspaceRole(roles: readonly string[]): WorkspaceRole {
  return roles.includes("admin") ? "admin" : roles.includes("teacher") ? "teacher" : "student";
}

/** New student accounts that signed up without choosing a track (e.g. Google) must finish setup first. */
export function needsAccountSetup(role: WorkspaceRole, profile: { account_setup_required?: boolean | null } | null | undefined) {
  return role === "student" && profile?.account_setup_required === true;
}

export function workspaceHome(role: WorkspaceRole, track: string | null, setupRequired = false) {
  if (role === "admin") return "/admin-dashboard";
  if (role === "teacher") return "/teach/dashboard";
  if (setupRequired) return "/account-setup";
  return track === "kids" ? "/kids" : "/adults";
}

/**
 * Adult AI chat: adult account on the adults track. Once the database has the
 * adult_confirmed_at column (Stage B migration) the account must also have self-confirmed
 * 18+. Before that column exists the rule is unchanged. A self-confirmation is a deterrent,
 * not verified age. Mirrors supabase/functions/_shared/chat-access.ts (the server enforces it).
 */
export function canUseAdultAi(profile: { account_type: string; track: string | null; adult_confirmed_at?: string | null } | null) {
  if (!profile || profile.account_type !== "adult" || profile.track !== "adults") return false;
  return !("adult_confirmed_at" in profile) || Boolean(profile.adult_confirmed_at);
}

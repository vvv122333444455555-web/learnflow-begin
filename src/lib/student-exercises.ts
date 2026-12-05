import type { Exercise } from "@/components/exercise-player";

type RpcResult = { data: unknown; error: { code?: string; message?: string } | null };
type ListClient = {
  rpc: (fn: "list_my_exercises") => PromiseLike<RpcResult>;
  from: (t: "exercises") => {
    select: (cols: string) => { eq: (c: string, v: boolean) => { order: (c: string, o: { ascending: boolean }) => PromiseLike<RpcResult> } };
  };
};

/** True when PostgREST says the function simply is not deployed (yet). */
export function isMissingRpc(error: { code?: string; message?: string } | null): boolean {
  if (!error) return false;
  return error.code === "PGRST202" || error.code === "42883" || /could not find the function|does not exist/i.test(error.message ?? "");
}

/**
 * Students must get exercises through list_my_exercises(), which strips answer keys on
 * the server. If that function is not deployed yet we fall back to the old direct read so
 * the app keeps working during rollout (answers stay exposed only until the migration
 * 20261205090000_exercise_answer_protection is applied).
 */
export async function loadStudentExercises(client: ListClient): Promise<{ list: Exercise[]; error: string | null; usedFallback: boolean }> {
  const rpc = await client.rpc("list_my_exercises");
  if (!rpc.error) return { list: (rpc.data ?? []) as Exercise[], error: null, usedFallback: false };
  if (!isMissingRpc(rpc.error)) return { list: [], error: rpc.error.message ?? "load failed", usedFallback: false };
  const direct = await client.from("exercises").select("id, title, type, content, video_url, target_language").eq("published", true).order("created_at", { ascending: false });
  if (direct.error) return { list: [], error: direct.error.message ?? "load failed", usedFallback: true };
  return { list: (direct.data ?? []) as Exercise[], error: null, usedFallback: true };
}

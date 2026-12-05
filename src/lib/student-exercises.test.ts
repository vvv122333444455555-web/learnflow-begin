import { describe, it as test } from "node:test";
import { strict as assert } from "node:assert";
import { loadStudentExercises, isMissingRpc } from "./student-exercises.ts";

const direct = (rows: unknown[]) => ({ select: () => ({ eq: () => ({ order: async () => ({ data: rows, error: null }) }) }) });

describe("student exercise loading", () => {
  test("uses the sanitising RPC and never touches the table when it exists", async () => {
    let touched = false;
    const client: any = { rpc: async () => ({ data: [{ id: "1" }], error: null }), from: () => { touched = true; return direct([]); } };
    const r = await loadStudentExercises(client);
    assert.equal(r.usedFallback, false); assert.equal(r.list.length, 1); assert.equal(touched, false);
  });
  test("falls back to the direct read only when the RPC is not deployed", async () => {
    const client: any = { rpc: async () => ({ data: null, error: { code: "PGRST202", message: "Could not find the function" } }), from: () => direct([{ id: "x" }]) };
    const r = await loadStudentExercises(client);
    assert.equal(r.usedFallback, true); assert.equal(r.list.length, 1);
  });
  test("a real RPC failure is reported and does NOT fall back to the direct read", async () => {
    let touched = false;
    const client: any = { rpc: async () => ({ data: null, error: { code: "42501", message: "permission denied" } }), from: () => { touched = true; return direct([]); } };
    const r = await loadStudentExercises(client);
    assert.equal(r.error, "permission denied"); assert.equal(touched, false); assert.equal(r.list.length, 0);
  });
  test("isMissingRpc", () => {
    assert.equal(isMissingRpc({ code: "PGRST202" }), true);
    assert.equal(isMissingRpc({ message: "permission denied" }), false);
    assert.equal(isMissingRpc(null), false);
  });
});

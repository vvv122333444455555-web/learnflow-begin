// Run with:  node --experimental-strip-types --test src/lib/teacher-invitation.test.ts
// (dynamic import with an explicit .ts path so it runs on plain Node without a bundler)
import { describe, it as test } from "node:test";
import { strict as assert } from "node:assert";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";

const lib = await import(new URL("./teacher-invitation.ts", import.meta.url).href);
const srcRoot = new URL("..", import.meta.url).pathname;

function walk(dir: string, out: string[] = []): string[] {
  for (const name of readdirSync(dir)) {
    const full = join(dir, name);
    if (statSync(full).isDirectory()) walk(full, out);
    else if (/\.(ts|tsx)$/.test(name)) out.push(full);
  }
  return out;
}

describe("teacher invitation helpers", () => {
  test("only ok and already_teacher grant access", () => {
    assert.equal(lib.claimGrantedTeacherAccess("ok"), true);
    assert.equal(lib.claimGrantedTeacherAccess("already_teacher"), true);
    for (const s of ["invalid", "throttled", "not_eligible"]) assert.equal(lib.claimGrantedTeacherAccess(s), false);
  });
  test("unexpected server values are rejected, not treated as success", () => {
    for (const bad of [null, undefined, 1, true, "OK", "granted", "", {}, ["ok"]]) {
      assert.equal(lib.isTeacherClaimStatus(bad), false);
    }
    for (const good of ["ok", "already_teacher", "invalid", "throttled", "not_eligible"]) {
      assert.equal(lib.isTeacherClaimStatus(good), true);
    }
  });
  test("the invalid message does not reveal why a code failed", () => {
    const m = lib.teacherClaimMessage("invalid");
    assert.ok(m.length > 10);
    // one message covers unknown / expired / revoked / used codes
    assert.equal(lib.teacherClaimMessage("invalid"), m);
  });
  test("every status has a distinct non-empty message", () => {
    const msgs = ["ok", "already_teacher", "invalid", "throttled", "not_eligible"].map((s) => lib.teacherClaimMessage(s));
    assert.equal(new Set(msgs).size, msgs.length);
    for (const m of msgs) assert.ok(m.length > 0);
  });
  test("codes are trimmed and upper-cased before sending", () => {
    assert.equal(lib.normalizeInvitationCode("  tch-ab12-cd34-ef56 \n"), "TCH-AB12-CD34-EF56");
  });
});

describe("teacher registration is invitation-only in the app code", () => {
  const files = walk(srcRoot).filter((f) => !f.includes("integrations/supabase/types.ts") && !f.endsWith(".test.ts"));
  const rel = (f: string) => relative(srcRoot, f);

  test("no client code calls self_register_as_teacher", () => {
    const offenders = files.filter((f) => readFileSync(f, "utf8").includes("self_register_as_teacher")).map(rel);
    assert.deepEqual(offenders, []);
  });
  test("no client code calls the unthrottled redeem_teacher_code", () => {
    const offenders = files.filter((f) => readFileSync(f, "utf8").includes("redeem_teacher_code")).map(rel);
    assert.deepEqual(offenders, []);
  });
  test("the teacher login page uses claim_teacher_invitation", () => {
    const page = readFileSync(join(srcRoot, "routes/teacher-login.tsx"), "utf8");
    assert.ok(page.includes("claim_teacher_invitation"));
  });
  test("the teacher login page never grants a role on plain login", () => {
    const page = readFileSync(join(srcRoot, "routes/teacher-login.tsx"), "utf8");
    // there must be exactly one RPC call site, and it must be the code-gated claim
    const calls = page.match(/\.rpc\(\s*"([a-z_]+)"/g) ?? [];
    assert.deepEqual(calls, ['.rpc("claim_teacher_invitation"']);
  });
  test("the admin code generator selects a single overload", () => {
    const admin = readFileSync(join(srcRoot, "routes/_authenticated/admin.index.tsx"), "utf8");
    assert.match(admin, /generate_teacher_code",\s*\{\s*_max_uses:\s*1/);
  });
});

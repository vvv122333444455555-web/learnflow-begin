import { describe, it as test } from "node:test";
import { strict as assert } from "node:assert";
import { canUseAdultAi, getWorkspaceRole, needsAccountSetup, workspaceHome } from "./security-rules";

describe("Phase 1 account rules", () => {
  test("teachers use the teacher workspace, not a student dashboard", () => {
    assert.equal(workspaceHome(getWorkspaceRole(["teacher"]), "kids"), "/teach/dashboard");
  });
  test("administrators retain the administrator workspace", () => {
    assert.equal(workspaceHome(getWorkspaceRole(["admin", "teacher"]), "adults"), "/admin-dashboard");
  });
  test("child AI is denied even if its track is forged as adults", () => {
    assert.equal(canUseAdultAi({ account_type: "child", track: "adults" }), false);
  });
  test("the shared parent/kids workspace cannot enable child AI", () => {
    assert.equal(canUseAdultAi({ account_type: "parent", track: "kids" }), false);
  });
  test("adult AI remains available for adult accounts", () => {
    assert.equal(canUseAdultAi({ account_type: "adult", track: "adults" }), true);
  });
  test("a missing profile cannot use AI", () => {
    assert.equal(canUseAdultAi(null), false);
  });
});
describe("Stage B account setup rules", () => {
  test("a student flagged for setup is sent to /account-setup, whatever the default track says", () => {
    assert.equal(workspaceHome("student", "adults", true), "/account-setup");
    assert.equal(workspaceHome("student", "kids", true), "/account-setup");
  });
  test("teachers and admins are never sent to the student chooser", () => {
    assert.equal(workspaceHome("teacher", "adults", true), "/teach/dashboard");
    assert.equal(workspaceHome("admin", "adults", true), "/admin-dashboard");
    assert.equal(needsAccountSetup("teacher", { account_setup_required: true }), false);
    assert.equal(needsAccountSetup("admin", { account_setup_required: true }), false);
  });
  test("setup is only required when the flag is explicitly true (missing column = not required)", () => {
    assert.equal(needsAccountSetup("student", { account_setup_required: true }), true);
    assert.equal(needsAccountSetup("student", { account_setup_required: false }), false);
    assert.equal(needsAccountSetup("student", {}), false);
    assert.equal(needsAccountSetup("student", null), false);
  });
  test("existing behaviour is unchanged without the flag", () => {
    assert.equal(workspaceHome("student", "kids"), "/kids");
    assert.equal(workspaceHome("student", null), "/adults");
  });
  test("adult AI needs the 18+ confirmation once the column exists", () => {
    assert.equal(canUseAdultAi({ account_type: "adult", track: "adults", adult_confirmed_at: null }), false);
    assert.equal(canUseAdultAi({ account_type: "adult", track: "adults", adult_confirmed_at: "2026-12-01T00:00:00Z" }), true);
  });
  test("confirmation never unlocks AI for parent or child accounts", () => {
    assert.equal(canUseAdultAi({ account_type: "parent", track: "kids", adult_confirmed_at: "2026-12-01T00:00:00Z" }), false);
    assert.equal(canUseAdultAi({ account_type: "child", track: "adults", adult_confirmed_at: "2026-12-01T00:00:00Z" }), false);
  });
});

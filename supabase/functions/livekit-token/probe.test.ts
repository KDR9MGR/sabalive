import test from "node:test";
import assert from "node:assert/strict";
import { isProbeRoom, mayUseProbeRoom, tokenIdentity } from "./probe.ts";

const USER = "11111111-2222-3333-4444-555555555555";

test("only probe-<4 to 40 of a-z 0-9 dash> is a probe room", () => {
  assert.equal(isProbeRoom("probe-abcd"), true);
  assert.equal(isProbeRoom("probe-run-1b2c3d-x"), true);
  assert.equal(isProbeRoom("probe-" + "a".repeat(40)), true);
  assert.equal(isProbeRoom("probe-abc"), false, "too short");
  assert.equal(isProbeRoom("probe-" + "a".repeat(41)), false, "too long");
  assert.equal(isProbeRoom("probe-ABCD"), false, "capitals");
  assert.equal(isProbeRoom("probe-ab_cd"), false, "underscore");
  assert.equal(isProbeRoom("probe-ab cd"), false, "space");
  assert.equal(isProbeRoom("xprobe-abcd"), false, "must start with it");
  assert.equal(isProbeRoom("pk-abcdef"), false);
  assert.equal(isProbeRoom("call-abcdef"), false);
  assert.equal(isProbeRoom("0b3f2f0a-9c6e-4b66-8d3a-2a4a8f9d1c11"), false, "a live is a uuid");
  assert.equal(isProbeRoom("probe-abcd\n"), false, "no trailing newline");
});

test("a probe room gets the suffix on the identity, a valid one only", () => {
  assert.equal(tokenIdentity(USER, "probe-run1", "rx"), `${USER}~rx`);
  assert.equal(tokenIdentity(USER, "probe-run1", "tx"), `${USER}~tx`);
  assert.equal(tokenIdentity(USER, "probe-run1", "a1b2c3d4"), `${USER}~a1b2c3d4`);
  for (const bad of ["", "RX", "r x", "r~x", "toolongsuffix", "../x", 5, null, undefined, {}]) {
    assert.equal(tokenIdentity(USER, "probe-run1", bad), USER, `ignored: ${String(bad)}`);
  }
  assert.equal(tokenIdentity(USER, "probe-run1", undefined), USER, "no suffix = the account id, as for a live");
});

test("a live, a PK arena and a call ALWAYS get the account id, whatever the caller sends", () => {
  for (const room of ["0b3f2f0a-9c6e-4b66-8d3a-2a4a8f9d1c11", "pk-0b3f2f0a-9c6e-4b66-8d3a-2a4a8f9d1c11", "call-0b3f2f0a-9c6e-4b66-8d3a-2a4a8f9d1c11", "any-other-room"]) {
    assert.equal(tokenIdentity(USER, room, "rx"), USER, room);
  }
});

test("only a staff watch may use a probe room: not an app user, not a ghost account, not nobody", () => {
  assert.equal(mayUseProbeRoom("staff"), true);
  assert.equal(mayUseProbeRoom("ghost"), false);
  assert.equal(mayUseProbeRoom(null), false);
  assert.equal(mayUseProbeRoom(undefined), false);
  assert.equal(mayUseProbeRoom(true), false);
  assert.equal(mayUseProbeRoom(""), false);
});

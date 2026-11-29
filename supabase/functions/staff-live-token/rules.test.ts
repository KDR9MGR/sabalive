import test from "node:test";
import assert from "node:assert/strict";
import { buildGrant } from "../livekit-token/grants.ts";
import { hostIdentity, isLiveRoomId, STAFF_LIVE_TTL_SECONDS } from "./rules.ts";

const ID = "0b3f2f0a-9c6e-4b66-8d3a-2a4a8f9d1c11";

test("only a uuid is a live room", () => {
  assert.equal(isLiveRoomId(ID), true);
  assert.equal(isLiveRoomId(ID.toUpperCase()), true);
  for (const bad of ["", "probe-abcd", "pk-" + ID, "call-" + ID, ID + "x", " " + ID, ID + "\n", 5, null, undefined, {}, []]) {
    assert.equal(isLiveRoomId(bad), false, `refused: ${String(bad)}`);
  }
});

test("the identity is the host's account id in lower case, nothing else", () => {
  assert.equal(hostIdentity(ID), ID);
  assert.equal(hostIdentity(ID.toUpperCase()), ID);
  assert.equal(hostIdentity("probe-abcd"), null);
  assert.equal(hostIdentity(null), null);
  assert.equal(hostIdentity(undefined), null);
  assert.equal(hostIdentity(`${ID}~tx`), null, "no suffix games: a live room's identity is the plain account id");
});

test("the token lasts an hour and the grant lets the panel publish video and sound into that room only", () => {
  assert.equal(STAFF_LIVE_TTL_SECONDS, 3600);
  const grant = buildGrant({ room: ID, canPublish: true, audioOnly: false });
  assert.equal(grant.room, ID);
  assert.equal(grant.canPublish, true);
  assert.equal(grant.canSubscribe, true);
  assert.equal(grant.canPublishData, false);
  assert.equal(grant.canPublishSources, undefined, "a video live: any source (camera + microphone)");
  assert.equal(grant.hidden, undefined, "the host is a visible participant");
});

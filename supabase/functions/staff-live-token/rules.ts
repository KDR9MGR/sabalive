// The panel's "Go live" (migration 20261129100000): the pure rules of the `staff-live-token` function, kept apart from index.ts (which imports Deno modules) so Node's
// test runner can check them (scripts/test_functions.sh).

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The room of a live is its live_streams id. Anything else is refused before the database is even asked. */
export function isLiveRoomId(value: unknown): value is string {
  return typeof value === "string" && UUID_RE.test(value);
}

/**
 * The identity the panel broadcasts under: the HOST's account id, lower-cased, exactly what the host's own phone would use. The phones pick the host's picture by this
 * identity (LiveKitSession.hostVideo) and work out the host's uid from it (liveKitUidOf), so a live started from the panel looks like any other live.
 */
export function hostIdentity(hostId: unknown): string | null {
  return isLiveRoomId(hostId) ? hostId.toLowerCase() : null;
}

/** A host's token lives one hour, as for a phone host (agora-token / livekit-token `publisherTtlSeconds(true)`). The media server refreshes it for a connected publisher. */
export const STAFF_LIVE_TTL_SECONDS = 3600;

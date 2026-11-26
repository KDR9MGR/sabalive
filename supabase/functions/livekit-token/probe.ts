// The panel's Stream Test (migration 20261111110000) joins a throw-away room named "probe-<something>" twice from ONE browser: a sender and a receiver. LiveKit identifies a
// participant by the identity in the token, and the identity here is the person's account id, so a second join with the same identity would push the first one out of the room.
// A probe room therefore lets the caller add a short suffix to their identity ("<account id>~rx"), and only staff may use a probe room at all.
// Pure rules, kept apart from index.ts (which imports Deno modules) so Node's test runner can check them.

/** "probe-" and then 4 to 40 lowercase letters, digits or dashes. Nothing else is a probe room (a live is a uuid, a PK arena "pk-...", a call "call-..."). */
const PROBE_ROOM = /^probe-[a-z0-9-]{4,40}$/;

export function isProbeRoom(room: string): boolean {
  return PROBE_ROOM.test(room);
}

/** Letters and digits only, 1 to 8 long (the page sends "tx" and "rx"). */
const SUFFIX = /^[a-z0-9]{1,8}$/;

/**
 * The identity a token is signed for. A live room (or anything that is not a probe room) always gets the account id, whatever the caller sends, so seats and "who is
 * talking" keep meaning what they meant. A probe room gets "<account id>~<suffix>" when a valid suffix is sent.
 */
export function tokenIdentity(userId: string, room: string, suffix: unknown): string {
  if (isProbeRoom(room) && typeof suffix === "string" && SUFFIX.test(suffix)) return `${userId}~${suffix}`;
  return userId;
}

/** Who may use a probe room: staff asking from the panel (ghost_watch_mode "staff": a Super Admin, or a Master / lower role granted the Live Monitor permission). */
export function mayUseProbeRoom(ghostMode: unknown): boolean {
  return ghostMode === "staff";
}

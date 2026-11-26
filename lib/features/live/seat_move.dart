// Moving from one seat to another in an audio room (owner, 2026-11-18: "I was on seat 1 and muted myself, changed my seat to seat 7: it showed muted but my audio was coming; I had to
// unmute and mute again"). The server moves a person with ONE call (`claim_seat` deletes the old seat row and inserts the new one), so every phone in the room sees two Realtime events
// (the old seat DELETED, the new one INSERTED) and the new row starts with `is_muted` false. Two things followed from that:
//  * the mover's own screen read the DELETE of their old seat as "the host removed you", gave up the speaker role and, once the move finished, took it again with the microphone ON;
//  * the new seat row said "not muted" while the phone (and its screen) said muted, so the room's seat grid and the phone disagreed until the person pressed the button twice.
// These two rules keep the phone's choice and the database in step. They are plain functions so they can be tested without a room.

/// Does the DELETE of [deletedSeat] mean this person was taken off their seat by someone else? Not while they are [moving] (they asked for another seat and the old row going is part of
/// that), not while they are [leaving] (they tapped their own seat to step down: owner, 2026-11-20, "when a user removes itself it shows 'the host removed you', not correct": the
/// seat's DELETE reaches the phone over Realtime before the phone has cleared its own seat, so it read their own step-down as a removal), and not for a seat that was never theirs.
bool seatDeleteRemovesMe({required int? mySeat, required int deletedSeat, required bool moving, bool leaving = false}) =>
    !moving && !leaving && mySeat != null && mySeat == deletedSeat;

/// A seat row was INSERTED. Must the new row be told the person is muted? Yes when it is their own seat and they have muted (a fresh claim starts unmuted on the phone too, so this only
/// happens after a move). The database is the source of truth for everybody else's grid, so it is written, not just the local icon.
bool seatNeedsMuteSync({required bool occupantIsMe, required bool iAmMuted}) => occupantIsMe && iAmMuted;

import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/features/live/seat_move.dart';
import 'package:sabalive/services/livekit_session.dart';

/// Moving seats while muted (owner, 2026-11-18: "on seat 1 I muted myself, moved to seat 7: it showed muted but my audio was coming"): the rules in `seat_move.dart` and the microphone
/// choice a role change keeps (`micAfterRoleChange`).
void main() {
  group('the delete of a seat', () {
    test('my own seat being deleted is a removal, unless I am moving', () {
      expect(seatDeleteRemovesMe(mySeat: 1, deletedSeat: 1, moving: false), isTrue);
      expect(seatDeleteRemovesMe(mySeat: 1, deletedSeat: 1, moving: true), isFalse, reason: 'claim_seat deletes the old row as part of the move');
    });

    test('somebody else\'s seat, or no seat of mine, is never my removal', () {
      expect(seatDeleteRemovesMe(mySeat: 1, deletedSeat: 4, moving: false), isFalse);
      expect(seatDeleteRemovesMe(mySeat: null, deletedSeat: 4, moving: false), isFalse);
      expect(seatDeleteRemovesMe(mySeat: null, deletedSeat: 1, moving: true), isFalse);
    });

    test('after the move the old seat\'s late delete is nothing to me (my seat is the new one)', () {
      expect(seatDeleteRemovesMe(mySeat: 7, deletedSeat: 1, moving: false), isFalse);
    });

    test('stepping down myself is not "the host removed you" (owner, 2026-11-20), but the host taking my seat still is', () {
      expect(seatDeleteRemovesMe(mySeat: 3, deletedSeat: 3, moving: false, leaving: true), isFalse, reason: 'I tapped my own seat: its delete is my doing');
      expect(seatDeleteRemovesMe(mySeat: 3, deletedSeat: 3, moving: false, leaving: false), isTrue, reason: 'nobody on this phone asked for it: someone else removed me');
      expect(seatDeleteRemovesMe(mySeat: null, deletedSeat: 3, moving: false, leaving: true), isFalse);
    });
  });

  group('the new seat row', () {
    test('it is told I am muted only when it is mine and I muted', () {
      expect(seatNeedsMuteSync(occupantIsMe: true, iAmMuted: true), isTrue);
      expect(seatNeedsMuteSync(occupantIsMe: true, iAmMuted: false), isFalse, reason: 'a row starts unmuted: nothing to say');
      expect(seatNeedsMuteSync(occupantIsMe: false, iAmMuted: true), isFalse, reason: 'somebody else sat down');
      expect(seatNeedsMuteSync(occupantIsMe: false, iAmMuted: false), isFalse);
    });
  });

  group('the microphone after a role change on MS cloud', () {
    test('becoming a speaker again keeps the person\'s own choice: a muted person stays muted, an unmuted one starts live', () {
      expect(micAfterRoleChange(asBroadcaster: true, micWanted: false), (micOn: false, micWanted: false));
      expect(micAfterRoleChange(asBroadcaster: true, micWanted: true), (micOn: true, micWanted: true));
    });

    test('leaving the seat clears the choice, so the next seat starts unmuted (the screens and the new seat row say unmuted too)', () {
      expect(micAfterRoleChange(asBroadcaster: false, micWanted: false).micWanted, isTrue);
      expect(micAfterRoleChange(asBroadcaster: false, micWanted: true).micWanted, isTrue);
    });

    test('a listener never starts a microphone', () {
      expect(micAfterRoleChange(asBroadcaster: false, micWanted: true).micOn, isFalse);
      expect(micAfterRoleChange(asBroadcaster: false, micWanted: false).micOn, isFalse);
    });
  });
}

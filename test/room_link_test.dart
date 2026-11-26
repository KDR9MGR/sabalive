import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/core/network/room_link.dart';

void main() {
  group('quality mapping', () {
    test('Agora: unknown, excellent and good say nothing; poor and bad are weak; very bad and down are lost', () {
      expect([for (final q in [0, 1, 2, 7, 8]) linkFromAgora(q)], everyElement(LinkQuality.good));
      expect(linkFromAgora(3), LinkQuality.weak);
      expect(linkFromAgora(4), LinkQuality.weak);
      expect(linkFromAgora(5), LinkQuality.lost);
      expect(linkFromAgora(6), LinkQuality.lost);
    });

    test('LiveKit: poor is weak, lost is lost, the rest say nothing', () {
      expect(linkFromLiveKit('poor'), LinkQuality.weak);
      expect(linkFromLiveKit('lost'), LinkQuality.lost);
      for (final q in ['unknown', 'good', 'excellent']) {
        expect(linkFromLiveKit(q), LinkQuality.good);
      }
    });
  });

  group('RoomLink', () {
    testWidgets('a weak connection is told only when it lasts, and goes away only when it has been good for a while', (t) async {
      final link = RoomLink();
      var changes = 0;
      link.addListener(() => changes++);
      expect(link.notice, isNull);
      link.mine(LinkQuality.weak);
      await t.pump(const Duration(seconds: 2));
      expect(link.notice, isNull, reason: 'a flicker is not worth a banner');
      await t.pump(const Duration(seconds: 2));
      expect(link.notice, 'Your internet is weak. Voice and video may freeze.');
      link.mine(LinkQuality.good);
      await t.pump(const Duration(seconds: 2));
      expect(link.notice, isNotNull, reason: 'one good report does not clear it');
      await t.pump(const Duration(seconds: 3));
      expect(link.notice, isNull);
      expect(changes, 2);
      link.dispose();
    });

    testWidgets('a connection that flaps never shows the banner', (t) async {
      final link = RoomLink();
      for (var i = 0; i < 6; i++) {
        link.mine(LinkQuality.weak);
        await t.pump(const Duration(seconds: 1));
        link.mine(LinkQuality.good);
        await t.pump(const Duration(seconds: 1));
      }
      await t.pump(const Duration(seconds: 6));
      expect(link.notice, isNull);
      link.dispose();
    });

    testWidgets('very weak says so, and the worst thing is said first', (t) async {
      final link = RoomLink();
      link.mine(LinkQuality.lost);
      link.host(LinkQuality.weak);
      await t.pump(const Duration(seconds: 4));
      expect(link.notice, 'Your internet is very weak. Voice and video may stop.');
      link.server(up: false);
      await t.pump(const Duration(seconds: 6));
      expect(link.notice, 'No internet connection. Trying to reconnect…', reason: 'no data link is worse than a weak one');
      link.server(up: true);
      expect(link.notice, 'Your internet is very weak. Voice and video may stop.', reason: 'back at once when the link is back');
      link.dispose();
    });

    testWidgets('the host\'s weak connection is the HOST\'s, not the viewer\'s', (t) async {
      final link = RoomLink();
      link.host(LinkQuality.weak);
      await t.pump(const Duration(seconds: 4));
      expect(link.mineQuality, LinkQuality.good);
      expect(link.notice, "The host's internet is weak. The stream may freeze.");
      link.host(LinkQuality.good);
      await t.pump(const Duration(seconds: 5));
      expect(link.notice, isNull);
      link.dispose();
    });

    testWidgets('a data link that drops and returns within a few seconds is never mentioned', (t) async {
      final link = RoomLink();
      link.server(up: false);
      await t.pump(const Duration(seconds: 3));
      link.server(up: true);
      await t.pump(const Duration(seconds: 10));
      expect(link.notice, isNull);
      expect(link.serverDown, isFalse);
      link.dispose();
    });

    testWidgets('after dispose nothing happens and nothing is left pending', (t) async {
      final link = RoomLink();
      link.mine(LinkQuality.weak);
      link.dispose();
      link.mine(LinkQuality.lost);
      link.server(up: false);
      await t.pump(const Duration(seconds: 10));
    });
  });
}

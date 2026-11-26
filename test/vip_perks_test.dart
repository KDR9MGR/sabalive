import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/data/vip_perks.dart';

/// What a person's active VIP gives that others SEE (owner, 2026-11-11): chat bubble, profile card, coloured name, hidden country, and the XP boost flag.
void main() {
  const a = 'a1000000-0000-4000-8000-000000000001';
  const b = 'b2000000-0000-4000-8000-000000000002';

  Map<String, dynamic> row(String who, {int price = 100, List<Map<String, dynamic>> benefits = const []}) => {
        'profile_id': who,
        'expires_at': '2099-01-01T00:00:00Z',
        'vip_products': {'price_coins': price, 'vip_product_benefits': benefits},
      };
  Map<String, dynamic> ben(String kind, {String? image}) => {'kind': kind, 'image_url': ?image};

  group('VipPerks.fromRows', () {
    test('no rows = nothing, and a VIP whose benefits are only listed ones is active but changes nothing drawn', () {
      expect(VipPerks.fromRows(const []), VipPerks.none);
      final p = VipPerks.fromRows([row(a, benefits: [ben('anti_kick'), ben('guardian')])]);
      expect(p.active, isTrue);
      expect((p.bubble, p.profileCard, p.colourfulName, p.hideCountry, p.xpBoost), (false, false, false, false, false));
    });

    test('each working kind switches its perk on', () {
      final p = VipPerks.fromRows([
        row(a, benefits: [ben('comment_box'), ben('short_profile_decoration'), ben('colourful_user_name'), ben('hide_country'), ben('high_speed_upgrade')]),
      ]);
      expect((p.active, p.bubble, p.profileCard, p.colourfulName, p.hideCountry, p.xpBoost), (true, true, true, true, true, true));
      expect(p.bubbleImageUrl, isNull);
    });

    test('several products at once: every perk counts, and a picture comes from the DEAREST product that has one', () {
      final p = VipPerks.fromRows([
        row(a, price: 100, benefits: [ben('comment_box', image: 'https://x/cheap.png'), ben('hide_country')]),
        row(a, price: 900, benefits: [ben('comment_box', image: ' https://x/dear.png '), ben('short_profile_decoration', image: 'https://x/card.png')]),
        row(a, price: 500, benefits: [ben('comment_box', image: 'https://x/mid.png')]),
      ]);
      expect(p.bubbleImageUrl, 'https://x/dear.png');
      expect(p.profileCardImageUrl, 'https://x/card.png');
      expect(p.hideCountry, isTrue);
    });

    test('a damaged row never breaks it', () {
      final p = VipPerks.fromRows([
        {'profile_id': a, 'vip_products': null},
        {'profile_id': a, 'vip_products': {'price_coins': 'many', 'vip_product_benefits': 'none'}},
        row(a, benefits: [ben('comment_box', image: '   ')]),
      ]);
      expect(p.bubble, isTrue);
      expect(p.bubbleImageUrl, isNull, reason: 'an empty picture is no picture');
    });
  });

  group('VipPerksCache', () {
    late List<List<String>> asked;
    late VipPerksCache cache;
    var changes = 0;

    VipPerksCache make(Future<List<Map<String, dynamic>>> Function(List<String>) fetch, {Duration ttl = const Duration(minutes: 5)}) {
      final cache = VipPerksCache(fetcher: (ids) {
        asked.add(ids);
        return fetch(ids);
      }, ttl: ttl, batchWindow: const Duration(milliseconds: 10));
      cache.addListener(() => changes++);
      return cache;
    }

    setUp(() {
      asked = [];
      changes = 0;
    });
    tearDown(() => cache.dispose());

    test('the first ask answers "nothing" at once; people asked about together are read in ONE call; the screens are told when a answer arrives', () async {
      cache = make((ids) async => [row(a, benefits: [ben('comment_box')])]);
      expect(cache.perksFor(a), VipPerks.none);
      expect(cache.perksFor(b), VipPerks.none);
      expect(cache.perksFor(a), VipPerks.none, reason: 'asking again before the answer does not ask the server again');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(asked, hasLength(1));
      expect(asked.single.toSet(), {a, b});
      expect(cache.perksFor(a).bubble, isTrue);
      expect(cache.perksFor(b), VipPerks.none, reason: 'no VIP rows for b: nothing, and that answer is kept too');
      expect(changes, 1);
    });

    test('an answer is kept (no new read), and listeners are not told when nothing changed', () async {
      cache = make((ids) async => const []);
      cache.perksFor(a);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(changes, 0, reason: 'nothing -> nothing is not a change');
      cache.perksFor(a);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(asked, hasLength(1));
    });

    test('an old answer is read again, and invalidate reads at once (after a purchase)', () async {
      var vip = false;
      cache = make((ids) async => vip ? [row(a, benefits: [ben('colourful_user_name')])] : const [], ttl: Duration.zero);
      cache.perksFor(a);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(cache.perksFor(a).colourfulName, isFalse);
      vip = true;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(cache.perksFor(a).colourfulName, isTrue, reason: 'the stale answer is returned at once, the fresh one arrives a moment later');
      expect(changes, 1);
      cache.invalidate(a);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(asked.length, greaterThanOrEqualTo(3));
    });

    test('a failed read changes nothing, never throws, and is not hammered', () async {
      cache = make((ids) async => throw Exception('network'));
      expect(cache.perksFor(a), VipPerks.none);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(cache.perksFor(a), VipPerks.none);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(asked, hasLength(1), reason: 'tried again only after a minute');
      expect(changes, 0);
    });

    test('an id that is not an account id (a mock room) is never asked about', () async {
      cache = make((ids) async => const []);
      expect(cache.perksFor('not-an-id'), VipPerks.none);
      expect(cache.perksFor(''), VipPerks.none);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(asked, isEmpty);
    });
  });
}

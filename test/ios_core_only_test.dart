import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sabalive/config/feature_flags.dart';
import 'package:sabalive/core/i18n/app_language.dart';
import 'package:sabalive/core/i18n/i18n.dart';
import 'package:sabalive/data/models.dart';
import 'package:sabalive/data/notice_feed.dart';
import 'package:sabalive/data/vip_repository.dart';
import 'package:sabalive/router/app_nav.dart';

/// The iPhone CORE-ONLY build (owner, 2026-11-08; docs/IOS_CORE_ONLY.md): on iOS the app is audio lives, video lives and PK battles with what they need, and nothing else,
/// above all no "coming soon". Android must not change at all, and the quick rollback (switch off) must give back exactly the iPhone app of before.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await I18n.set(languageByCode('en'));
  });
  tearDown(() {
    FeatureFlags.isIOSOverride = null;
    FeatureFlags.iosCoreOnlyOverride = null;
    NoticeFeed.debugSource = null;
  });

  group('the rules', () {
    test('the shipped switch is OFF: the iPhone core-only build was ROLLED BACK by the owner on 2026-11-08, so the real iPhone app is the full app as before', () {
      expect(FeatureFlags.iosCoreOnlySwitch, isFalse);
      FeatureFlags.isIOSOverride = true;
      expect(FeatureFlags.iosCoreOnly, isFalse, reason: 'without a test override the iPhone is not core-only');
    });

    test('Android is never core-only, whatever the switch says', () {
      FeatureFlags.isIOSOverride = false;
      for (final on in [true, false, null]) {
        FeatureFlags.iosCoreOnlyOverride = on;
        expect(FeatureFlags.iosCoreOnly, isFalse);
        expect(FeatureFlags.visibleTabs(), [0, 1, 2, 3, 4], reason: 'Android keeps all five tabs');
        expect(FeatureFlags.nonCoreScreensOpen, isTrue);
        expect(FeatureFlags.directMessagesVisible, isTrue);
        expect(FeatureFlags.rankingsVisible, isTrue);
        expect(FeatureFlags.walletEntriesVisible, isTrue);
        expect(FeatureFlags.gameWinStripsVisible, isTrue);
        expect(FeatureFlags.pkTabVisible, isTrue);
        expect(FeatureFlags.pkVideoChipVisible, isTrue);
        expect(FeatureFlags.vipStripVisible, isTrue);
      }
    });

    test('the iPhone with the switch on: Home, Live and Profile only; no chat, rankings, wallet, VIP, game strips; no screen of the other kind opens', () {
      FeatureFlags.isIOSOverride = true;
      FeatureFlags.iosCoreOnlyOverride = true;
      expect(FeatureFlags.iosCoreOnly, isTrue);
      expect(FeatureFlags.visibleTabs(), [0, 2, 4]);
      expect(FeatureFlags.nonCoreScreensOpen, isFalse);
      expect(FeatureFlags.directMessagesVisible, isFalse);
      expect(FeatureFlags.rankingsVisible, isFalse);
      expect(FeatureFlags.walletEntriesVisible, isFalse);
      expect(FeatureFlags.gameWinStripsVisible, isFalse);
      expect(FeatureFlags.vipStripVisible, isFalse);
      expect(FeatureFlags.gamesEntryVisible, isFalse);
      expect(FeatureFlags.buyCoinsVisible, isFalse);
      expect(FeatureFlags.comingSoonVisible, isFalse, reason: 'no "coming soon" entry anywhere');
    });

    test('PK on the iPhone is shown only when the server has it on, never as a "coming soon" tab or chip', () {
      FeatureFlags.isIOSOverride = true;
      FeatureFlags.iosCoreOnlyOverride = true;
      // the server switches default to off in a test (no answer from the server = off)
      expect(FeatureFlags.pkTabVisible, FeatureFlags.pkBattleEnabled);
      expect(FeatureFlags.pkVideoChipVisible, FeatureFlags.pkVideoEnabled);
      expect(FeatureFlags.pkTabVisible, isFalse);
      expect(FeatureFlags.pkVideoChipVisible, isFalse);
    });

    test('QUICK ROLLBACK: with the switch off the iPhone is exactly the iPhone of before (the old iOS rules, nothing more hidden)', () {
      FeatureFlags.isIOSOverride = true;
      FeatureFlags.iosCoreOnlyOverride = false;
      expect(FeatureFlags.iosCoreOnly, isFalse);
      expect(FeatureFlags.visibleTabs(), [0, 1, 2, 3, 4]);
      expect(FeatureFlags.nonCoreScreensOpen, isTrue);
      expect(FeatureFlags.directMessagesVisible, isTrue);
      expect(FeatureFlags.rankingsVisible, isTrue);
      expect(FeatureFlags.walletEntriesVisible, isTrue);
      expect(FeatureFlags.gameWinStripsVisible, isTrue);
      expect(FeatureFlags.pkTabVisible, isTrue);
      expect(FeatureFlags.pkVideoChipVisible, isTrue);
      // the older App Store rules stay as they were
      expect(FeatureFlags.comingSoonVisible, isFalse);
      expect(FeatureFlags.gamesEntryVisible, isFalse);
      expect(FeatureFlags.buyCoinsVisible, isFalse);
      expect(FeatureFlags.vipStripVisible, isFalse, reason: 'VIP is "coming soon" in every build again (2026-11-20) and the old iOS rule hides a strip that only says "coming soon"');
    });
  });

  group('the second lock: AppNav opens nothing of the non-core kind', () {
    final user = AppUser(id: 'u1', name: 'Someone', username: 'someone');

    /// A bare app whose Navigator counts what is pushed on it.
    Future<(BuildContext, _CountingObserver)> bare(WidgetTester t) async {
      final obs = _CountingObserver();
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(navigatorObservers: [obs], home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      })));
      return (ctx, obs);
    }

    testWidgets('core-only iPhone: wallet, store, bag, frames, VIP, games, levels, badges, agency, invites, visitors, coin sellers, dashboard, KYC and chat all do nothing', (t) async {
      FeatureFlags.isIOSOverride = true;
      FeatureFlags.iosCoreOnlyOverride = true;
      final (ctx, obs) = await bare(t);
      final before = obs.pushes;
      await AppNav.wallet(ctx);
      await AppNav.buyCoins(ctx);
      await AppNav.coinSellers(ctx);
      await AppNav.sellCoins(ctx);
      await AppNav.store(ctx);
      await AppNav.bag(ctx);
      await AppNav.frames(ctx);
      await AppNav.vip(ctx);
      expect(await AppNav.vipProduct(ctx, _noProduct), isNull);
      await AppNav.games(ctx);
      await AppNav.myLevel(ctx);
      await AppNav.badges(ctx, 'u1');
      await AppNav.applyAgency(ctx);
      await AppNav.referrals(ctx);
      await AppNav.profileVisitors(ctx);
      await AppNav.hostDashboard(ctx);
      await AppNav.kyc(ctx);
      await AppNav.newGroup(ctx);
      await AppNav.chat(ctx, user, conversationId: 'c1');
      await AppNav.chatWith(ctx, user);
      await t.pump();
      expect(obs.pushes, before, reason: 'not one page was opened');
    });

    testWidgets('the control: a normal push IS counted by the observer (so the test above can fail)', (t) async {
      FeatureFlags.isIOSOverride = true;
      FeatureFlags.iosCoreOnlyOverride = true;
      final (ctx, obs) = await bare(t);
      final before = obs.pushes;
      unawaited(Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: SizedBox()))));
      await t.pumpAndSettle();
      expect(obs.pushes, before + 1);
    });
  });

  group('game wins never reach the core-only iPhone, big gifts still do', () {
    const win = GameWinNotice(id: 'w1', winnerName: 'Winner', coins: 5000);
    const gift = GiftNotice(id: 'g1', senderName: 'Sender', giftName: 'Castle', quantity: 1, coins: 5000);

    Future<List<FeedNotice>> heard() async {
      NoticeFeed.debugSource = () => Stream<FeedNotice>.fromIterable(const [win, gift]);
      final got = <FeedNotice>[];
      final sub = NoticeFeed.instance.stream.listen(got.add);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      return got;
    }

    test('core-only iPhone: only the gift', () async {
      FeatureFlags.isIOSOverride = true;
      FeatureFlags.iosCoreOnlyOverride = true;
      final got = await heard();
      expect(got.whereType<GameWinNotice>(), isEmpty);
      expect(got.whereType<GiftNotice>(), hasLength(1));
    });

    test('Android: both, as before', () async {
      FeatureFlags.isIOSOverride = false;
      final got = await heard();
      expect(got.whereType<GameWinNotice>(), hasLength(1));
      expect(got.whereType<GiftNotice>(), hasLength(1));
    });
  });
}

class _CountingObserver extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushes++;
}

const _noProduct = VipProduct(id: 'p1', name: 'VIP', priceCoins: 10, durationDays: 7);

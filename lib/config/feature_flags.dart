import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../state/remote_config_controller.dart';

/// Switches for UI that's deliberately hidden during the alpha because the
/// backend behind it isn't real yet. Flip these to `true` — and remove this
/// comment's checklist item — as each backend piece actually lands:
///
/// - [socialLoginEnabled]: ON. Verified live against Supabase's `/authorize`
///   endpoint on 2026-09-15 — Google is configured (real redirect to
///   Google's consent screen); Apple and Facebook are not
///   (`"Unsupported provider: provider is not enabled"`). `SocialRow`
///   ([auth_scaffold.dart](lib/features/auth/widgets/auth_scaffold.dart))
///   shows only Google + Apple per product decision — Facebook stays out
///   until there's a reason to add it back. Tapping Apple right now opens
///   the browser to that raw Supabase error until its provider is
///   configured in the dashboard (Auth → Providers → Apple) and Apple
///   Developer's Services ID Return URL is set — see
///   `SupabaseConfig.authRedirectUrl`.
/// - [paymentMethodsEnabled]: needs a real payment gateway (Razorpay/Stripe/
///   IAP — not chosen yet). The UPI/Card/Net Banking/Wallet picker is fake
///   and stays hidden until a gateway is wired behind it. Buy Coins' Pay
///   button also checks this flag directly (2026-09-21, per Rey) — it used
///   to call `dev_purchase_coins` (a test RPC that instantly grants coins,
///   no real charge) regardless of this flag, so tapping Pay silently gave
///   free coins. Now shows "coming soon" instead while this is false.
/// - [pkBattleEnabled]: PK Battles are OFF unless the server says so (owner's
///   decision 2026-10-17: the next Play bundle ships with PK off, and audio PK is
///   switched on from the panel after it has been tested). It follows the
///   server switch `pk_battles` (Application Config -> Release controls, Super
///   Admin). While off, every place that would start or join a PK says "coming
///   soon", as it always did (2026-09-28, per Rey): Go Live's PK tab and the host
///   tools' Invite PK / Random PK tiles. [pkVideoEnabled] ('pk_video', also off
///   by default) is the separate switch for VIDEO PK, which stays off until its
///   Agora cost and reliability are measured; it only counts while PK is on.
///
/// - [callsEnabled]: voice/video calls between users are hidden everywhere
///   (the two call buttons in a chat, the incoming-call banner, and the
///   realtime listener for incoming calls — it is not even started while
///   this is false). Per product decision (2026-10-01) the app has no calling
///   for now. The calls code is left in place; flip this to bring it back.
///
/// ⚠️ Still on the pre-production checklist — wire the real thing behind it
/// before shipping to real users.
class FeatureFlags {
  FeatureFlags._();

  static const bool socialLoginEnabled = true;
  static const bool paymentMethodsEnabled = false;
  static bool get pkBattleEnabled => pkBattleEnabledFor(RemoteConfigController.instance);
  static bool get pkVideoEnabled => pkVideoEnabledFor(RemoteConfigController.instance);
  static bool get pkLayerEnabled => pkLayerEnabledFor(RemoteConfigController.instance);

  /// The rule behind [pkBattleEnabled], for any [RemoteConfigController] (tests use their own). Fails CLOSED: no answer from the
  /// server (no network, an old row) means off, like the Games switch.
  static bool pkBattleEnabledFor(RemoteConfigController config) => config.flag('pk_battles', defaultValue: false);

  /// The PK battle layer (PK inside a normal audio live) is the way PK works while PK is on. `pk_layer: false` is an emergency
  /// fallback to the old standalone PK screens (Go Live -> PK), without a release. It counts only while PK is on.
  static bool pkLayerEnabledFor(RemoteConfigController config) =>
      pkBattleEnabledFor(config) && config.flag('pk_layer', defaultValue: true);

  /// Video PK: needs the PK switch AND the battle layer on as well as its own (the old PK screens have no video).
  static bool pkVideoEnabledFor(RemoteConfigController config) =>
      pkLayerEnabledFor(config) && config.flag('pk_video', defaultValue: false);
  static const bool callsEnabled = false;

  /// For tests: pretend to be (true) or not to be (false) an iPhone. Null = the real platform.
  @visibleForTesting
  static bool? isIOSOverride;

  /// Is this an iPhone / iPad? (The App Store has rules the Play Store does not; see below.)
  static bool get isIOS => isIOSOverride ?? Platform.isIOS;

  /// STATUS: ROLLED BACK (switch OFF) by the owner on 2026-11-08; the code below stays in, dormant. `scripts/release/ios_core_only.sh on` turns it on again.
  ///
  /// iPhone CORE-ONLY build (owner, 2026-11-08, after 50+ days in App Store review): on iOS the app is only audio lives, video lives and PK battles, with what they need (sign-in, Home / Live
  /// lists, profile, follow, search, notifications, gifts and chat inside a room, settings, report / block, delete account, support). Everything else is HIDDEN on the iPhone: the Messages
  /// and Rankings tabs, Games, Store / Bag / Frames / VIP / My Level / Badges, wallet and earnings, Creator Dashboard, agency, invites, visitors, and any "coming soon". Android is untouched.
  ///
  /// QUICK ROLLBACK: set [iosCoreOnlySwitch] to false (or run `scripts/release/ios_core_only.sh off`) and build iOS again: the iPhone app is then EXACTLY what it was before this switch
  /// (every gate below is `... && !iosCoreOnly`, nothing else was changed). What is hidden, and how to bring one thing back alone: docs/IOS_CORE_ONLY.md.
  static const bool iosCoreOnlySwitch = false;

  /// For tests: force the core-only rules on (true) or off (false) whatever the platform. Null = the real switch.
  @visibleForTesting
  static bool? iosCoreOnlyOverride;

  /// True only on an iPhone / iPad while [iosCoreOnlySwitch] is on. Every hidden screen and entry asks this one question.
  static bool get iosCoreOnly => isIOS && (iosCoreOnlyOverride ?? iosCoreOnlySwitch);

  /// The bottom bar's tabs the person can see (indexes into the shell's fixed list: Home 0, Messages 1, Live 2, Rankings 3, Profile 4; the indexes never change so nothing else moves).
  /// Core-only iPhone: Home, Live and Profile.
  static List<int> visibleTabs() => iosCoreOnly ? const [0, 2, 4] : const [0, 1, 2, 3, 4];

  /// A screen the core-only iPhone must never open (wallet, store, games, levels, ...). [AppNav] asks this before opening each, so an entry I missed still cannot reach one.
  static bool get nonCoreScreensOpen => !iosCoreOnly;

  /// Private chat (the Messages tab, "Message" on a profile, the Inbox tile in a room, new group).
  static bool get directMessagesVisible => !iosCoreOnly;

  /// The Rankings tab and the trophy buttons that open it.
  static bool get rankingsVisible => !iosCoreOnly;

  /// Coin Bag / wallet / earnings / Creator Dashboard entries (balance numbers inside the gift sheet stay).
  static bool get walletEntriesVisible => !iosCoreOnly;

  /// Game-win strips (a big win in a game) on Home and in rooms: the iPhone has no games, so on the core-only build it never shows one.
  static bool get gameWinStripsVisible => !iosCoreOnly;

  /// PK on the iPhone core-only build is shown only when the server really has it on (never a "coming soon" PK chip). Go Live's PK tab and Video PK.
  static bool get pkTabVisible => !iosCoreOnly || pkBattleEnabled;
  static bool get pkVideoChipVisible => !iosCoreOnly || pkVideoEnabled;

  /// App Store review (2026-10-27): Apple refuses a screen that only says "coming soon", so every entry that leads to one is HIDDEN on iOS (Room Effects, Family, Request Withdrawal,
  /// Funny voice, Invite someone, the Games tab, Video PK; password reset by mobile number was one of them until it was removed everywhere on 2026-11-06). Android is unchanged. When one of them is really built, show it on iOS too by removing its check.
  static bool get comingSoonVisible => !isIOS;

  /// VIP products. Owner, 2026-11-07: "make vip coming soon"; 2026-11-08: a server switch (`vip_enabled`); 2026-11-09: "take off coming soon ... should work even if the panel switch is off";
  /// 2026-11-11: "get away VIP coming soon" (it was open in the test APKs); 2026-11-12 morning: "make vip coming soon" again for the +25 Play bundle; 2026-11-14: "take away ... coming soon"
  /// again; 2026-11-15: "keep the vip off for play build however i want vip for apk".
  /// So it is decided AT BUILD TIME by one define, not by editing this file: `scripts/release/build_play_bundle.sh` passes `--dart-define=VIP_COMING_SOON=true` ("coming soon": the profile's
  /// gold VIP strip only says "VIP is coming soon" on Android, the VIP screens cannot be reached, and on iOS the strip is hidden like every other coming-soon entry); `VIP_COMING_SOON=false`
  /// opens VIP (the strip opens the VIP list, on iOS too unless the iPhone core-only build is on).
  /// NOTE: the +25 bundle of 2026-11-12 and every Play bundle from now on are "coming soon"; the 1.0.0+24 .aab / .apk built on 2026-11-14 BOTH had VIP open (built before this define).
  ///
  /// 2026-11-20 (owner: "make vip coming soon in app despite server backend switch", then "not getting coming soon for vip from profile screen"): "coming soon" is now the DEFAULT of every
  /// build: a build with no define (flutter run, the simulator, a hand-made build) and the phone `--apk` say "VIP is coming soon" too, whatever `vip_enabled` says on the server (the app never read it).
  /// VIP opens only in a build made with `--dart-define=VIP_COMING_SOON=false`: put that in `scripts/release/build_play_bundle.sh` (the `--apk` branch) when the owner says VIP is open again.
  static const bool _vipComingSoonBuild = bool.fromEnvironment('VIP_COMING_SOON', defaultValue: true);
  @visibleForTesting
  static bool? vipComingSoonOverride;
  static bool get vipComingSoon => vipComingSoonOverride ?? _vipComingSoonBuild;
  static bool get vipStripVisible => !iosCoreOnly && (!vipComingSoon || comingSoonVisible);

  /// Leader games (the third game company). Owner, 2026-11-20: "make it coming soon in the app despite the server backend switch", the same way as VIP: the SERVER switch
  /// (`leader_games_enabled`, Release controls) stays ON for the people testing with a phone .apk, while a build from the Play store keeps the games hidden. So it is decided AT BUILD TIME
  /// by one define, never by editing this file: `scripts/release/build_play_bundle.sh` builds the Play bundle (.aab) with `--dart-define=LEADER_COMING_SOON=true` (no Leader game is
  /// listed or opened, whatever the switch says; the Games tab shows a "more games are coming soon" note) and the `--apk` build with `LEADER_COMING_SOON=false` (the games follow the
  /// server switch). Anything else (flutter run, flutter test, a hand-made build) has no define and is OPEN, as the switch decides.
  static const bool _leaderComingSoonBuild = bool.fromEnvironment('LEADER_COMING_SOON');
  @visibleForTesting
  static bool? leaderComingSoonOverride;
  static bool get leaderComingSoon => leaderComingSoonOverride ?? _leaderComingSoonBuild;

  /// Do Leader games show and open? The server switch says yes AND this build is not a "coming soon" build.
  static bool leaderGamesOpen({required bool serverSwitchOn}) => serverSwitchOn && !leaderComingSoon;

  /// The Games tab and its entries. iOS has no games yet (the game panel is the Android WebView), so there it would only say "coming soon": hidden.
  static bool get gamesEntryVisible => !isIOS;

  /// "Buy Coins" and every "top up" prompt. The Buy Coins screen is not wired to a payment service (its Pay button says "coming soon"), and Apple requires In-App Purchase for coins
  /// sold in an iOS app (guideline 3.1.1), so on iOS there is no way to buy coins from the app until In-App Purchase is built.
  static bool get buyCoinsVisible => !isIOS;

  /// Invite PK / Random PK in a live's tools. On iOS only where they really work: PK is on in the panel, and the live is audio (video PK needs its own switch).
  static bool pkToolsVisible({required bool audioOnly}) => comingSoonVisible || (pkBattleEnabled && (audioOnly || pkVideoEnabled));

  /// The "Buy from Offline Seller" button (coin sellers). Always shown on Android. On iOS it follows the server switch `coin_seller_ios` (Application Config ->
  /// Release controls: "Coin sellers on iOS"). The default is OFF on iOS (2026-10-27): an offline seller is a way of buying coins outside In-App Purchase, which Apple does not allow, so an
  /// iPhone shows it only when someone turns the switch ON.
  static bool get coinSellerVisible => coinSellerVisibleFor(RemoteConfigController.instance, isIOS: isIOS);

  /// The rule behind [coinSellerVisible], for any [RemoteConfigController] and platform (tests use their own).
  static bool coinSellerVisibleFor(RemoteConfigController config, {required bool isIOS}) => !isIOS || config.flag('coin_seller_ios', defaultValue: false);
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_client.dart';
import '../core/media/gift_artwork_warmer.dart';
import '../core/media/device_performance.dart';
import '../core/media/gift_movie_cache.dart';
import '../core/utils/errors.dart' show isNetworkError;
import '../core/widgets/remote_media.dart' show MediaKind, mediaKindFor;
import '../data/gift_catalog_cache.dart';
import '../services/crash_reporting.dart';
import '../data/gift_sender.dart';
import '../data/gift_sender.dart' as gift_sender show isMissingFunction;
import '../data/models.dart';

/// Real Supabase-backed wallet. Balance and history come from `wallets` /
/// `wallet_ledger` and update live via Realtime — the client never mutates
/// either directly (no RLS write path exists for them); every change goes
/// through a server-side function (`send_gift`, `request_withdrawal`, …).
class WalletController extends ChangeNotifier {
  WalletController() {
    unawaited(_restoreCatalog());
    _loadCatalog();
    _authSub = supabase.auth.onAuthStateChange.listen((state) {
      final uid = state.session?.user.id;
      if (uid == _profileId) return;
      _profileId = uid;
      if (uid != null) {
        _bindWallet(uid);
      } else {
        _clearWallet();
      }
    });
    final currentUid = supabase.auth.currentUser?.id;
    if (currentUid != null) {
      _profileId = currentUid;
      _bindWallet(currentUid);
    } else {
      _loading = false;
    }
  }

  int _coins = 0;
  int _diamonds = 0;
  int _adminCoins = 0;
  List<WalletTx> _tx = const [];
  List<Gift> _gifts = const [];
  List<CoinPack> _coinPacks = const [];
  bool _loading = true;
  String? _profileId;
  StreamSubscription<AuthState>? _authSub;
  RealtimeChannel? _walletChannel;

  int get coins => _coins;
  int get diamonds => _diamonds;
  /// Coins actually granted by the admin panel — excludes self-purchase
  /// and coin-seller/reseller transfers. Display-only, for Wallet &
  /// Earnings; [coins] (the real, true spendable balance every RPC
  /// checks against) is unaffected.
  int get adminCoins => _adminCoins;
  double get earningsInr => _diamonds * 0.82; // fake conversion rate
  bool get loading => _loading;
  List<WalletTx> get transactions => List.unmodifiable(_tx);
  List<Gift> get gifts => List.unmodifiable(_gifts);
  List<CoinPack> get coinPacks => List.unmodifiable(_coinPacks);

  /// The gift with this id from the loaded catalog, or null when it isn't
  /// there (retired since the catalog loaded). Lets a room screen turn the
  /// gift_id on a chat row into the gift to play.
  Gift? giftById(String id) {
    for (final g in _gifts) {
      if (g.id == id) return g;
    }
    return null;
  }

  bool canAfford(int price) => _coins >= price;

  DateTime? _catalogAt;

  /// How many gifts' artwork is put on the phone as soon as someone is signed in and the list is known: the first page of the gift sheet (its Popular tab). The rest follows when
  /// a live opens (see [refreshCatalog]).
  static const giftsWarmedAtStart = 16;

  /// How many of those are also decoded into memory (one screenful of tiles).
  static const giftsDecodedAtStart = 8;

  /// The gift list the last run saved, available before the network answers (only if the network has not answered already).
  Future<void> _restoreCatalog() async {
    final rows = await GiftCatalogCache.read();
    if (rows == null || rows.isEmpty || _catalogAt != null || _gifts.isNotEmpty) return;
    try {
      _gifts = rows.map(Gift.fromRow).toList();
    } catch (_) {
      return; // an old or damaged copy: wait for the network
    }
    notifyListeners();
    _warmFirstPage();
  }

  void _warmFirstPage() {
    if (_profileId == null || _gifts.isEmpty) return;
    final first = _gifts.take(giftsWarmedAtStart).toList();
    unawaited(GiftArtworkWarmer.instance.warm(first).then((_) {
      // the files are on the phone: decode the first screenful of tiles quietly, one every 0.4 s, so the sheet opens with them drawn
      final svgas = [for (final g in first.take(giftsDecodedAtStart)) if (g.iconUrl != null && mediaKindFor(g.iconUrl!) == MediaKind.svga) g.iconUrl!];
      if (!DevicePerformance.instance.prewarmGiftAnimations) return Future<void>.value(); // light mode: no burst of decoding after sign-in
      return GiftMovieCache.instance.prewarm(svgas);
    }));
  }

  Future<void> _loadCatalog() async {
    final giftRows = await supabase.from('gifts').select().eq('status', 'active').order('sort_order', ascending: true);
    final packRows = await supabase.from('coin_packages').select().eq('status', 'active').order('sort_order', ascending: true);
    unawaited(GiftCatalogCache.write(List<Map<String, dynamic>>.from(giftRows)));
    _gifts = giftRows.map(Gift.fromRow).toList();
    _coinPacks = List.generate(
      packRows.length,
      (i) => CoinPack.fromRow(packRows[i], popular: i == packRows.length ~/ 2),
    );
    _catalogAt = DateTime.now();
    notifyListeners();
    _warmFirstPage();
  }

  /// Reads the gift catalog again if it is older than [maxAge]. It was only read when the app started, so a
  /// gift added or changed in the panel (new artwork, speed, sound) did not reach a phone until it restarted,
  /// and a viewer could not play a new gift that someone else sent. Called when a live opens. Never throws.
  Future<void> refreshCatalog({Duration maxAge = const Duration(minutes: 5)}) async {
    final at = _catalogAt;
    if (at == null || DateTime.now().difference(at) >= maxAge) {
      try {
        await _loadCatalog();
      } catch (_) {/* keep the catalog we have */}
    }
    // Entering a live is when someone is about to gift: put the gift pictures on the phone now, quietly, so the gift sheet draws them at once instead of
    // showing a stand-in while each file downloads (see GiftArtworkWarmer). Not at app start: people who never gift would download them for nothing.
    unawaited(GiftArtworkWarmer.instance.warm(_gifts));
  }

  /// Wallet & Earnings' Transaction History excludes these same kinds, so
  /// the list never contradicts [adminCoins] sitting above it.
  ///
  /// The game bets and wins (`game_bet`, `game_win`) are left out too: a round every 15 seconds would push everything
  /// else out of the 50 rows this list shows. The balance above still includes them (it is the wallet itself).
  static const _nonAdminKinds = {'purchase', 'transfer_in', 'transfer_out', 'game_bet', 'game_win'};
  static const _nonAdminKindsFilter = '(purchase,transfer_in,transfer_out,game_bet,game_win)';

  Future<void> _bindWallet(String uid) async {
    _loading = true;
    notifyListeners();
    _warmFirstPage(); // signed in: the first page of gifts is put on the phone while the wallet loads

    final walletRow = await supabase.from('wallets').select().eq('profile_id', uid).maybeSingle();
    if (walletRow != null) {
      _coins = (walletRow['coins'] as num).toInt();
      _diamonds = (walletRow['diamonds'] as num).toInt();
    }

    final ledgerRows = await supabase
        .from('wallet_ledger')
        .select()
        .eq('profile_id', uid)
        .not('kind', 'in', _nonAdminKindsFilter)
        .order('created_at', ascending: false)
        .limit(50);
    _tx = ledgerRows.map(WalletTx.fromLedgerRow).toList();
    await _refreshAdminCoins();

    await _walletChannel?.unsubscribe();
    _walletChannel = supabase
        .channel('wallet-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'wallets',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'profile_id', value: uid),
          callback: (payload) {
            _coins = (payload.newRecord['coins'] as num).toInt();
            _diamonds = (payload.newRecord['diamonds'] as num).toInt();
            notifyListeners();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'wallet_ledger',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'profile_id', value: uid),
          callback: (payload) {
            final kind = payload.newRecord['kind'] as String?;
            if (kind != null && !_nonAdminKinds.contains(kind)) {
              _tx = [WalletTx.fromLedgerRow(payload.newRecord), ..._tx];
            }
            unawaited(_refreshAdminCoins());
            notifyListeners();
          },
        )
        .subscribe();

    _loading = false;
    notifyListeners();
  }

  Future<void> _refreshAdminCoins() async {
    try {
      final v = await supabase.rpc('admin_granted_coin_balance');
      _adminCoins = (v as num).toInt();
    } catch (_) {
      /* best-effort — the real balance elsewhere is unaffected */
    }
  }

  void _clearWallet() {
    _coins = 0;
    _diamonds = 0;
    _adminCoins = 0;
    _tx = const [];
    _loading = false;
    unawaited(_walletChannel?.unsubscribe());
    _walletChannel = null;
    notifyListeners();
  }

  final GiftSender _giftSender = GiftSender();

  /// Sends [gift] x [quantity] to [receiver] — server-authoritative, as ONE action (see [GiftSender]). [receiver] must be a real signed-up profile; demo
  /// hosts (mock data, not yet backed by a real account) are rejected with a clear error rather than silently no-op'ing or crashing on a bad UUID.
  Future<void> sendGift(Gift gift, AppUser receiver, {String? liveStreamId, int quantity = 1}) async {
    CrashReporting.log('gift: sending ${gift.id} x$quantity');
    final before = _coins;
    try {
      await _giftSender.send(gift, receiver, liveStreamId: liveStreamId, quantity: quantity);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      await _settleAfterNetworkFailure(before, gift.price * quantity);
    }
    CrashReporting.log('gift: sent ${gift.id} x$quantity');
  }

  /// What a person is told when a gift's request died on the internet and the server turns out NOT to have charged it.
  static const String giftNotSentMessage = 'Gift not sent. You were not charged. Check your internet and try again.';

  /// ... and when even that could not be found out (still no connection).
  static const String giftUnconfirmedMessage = "We couldn't confirm your gift. Check your coins before you send it again.";

  /// A gift's request failed because of the INTERNET (owner, 2026-11-16: a bad connection must not look like an app fault). The request may still have reached the server and
  /// been charged (the answer is what got lost), and a blind second try would charge twice, so the balance is read from the server: it dropped by at least the gift's price =
  /// the gift DID go (the room has its chat line; this returns normally and the sender plays their own effect as usual); it did not = [giftNotSentMessage]; it could not be read =
  /// [giftUnconfirmedMessage]. [minCost] is price x quantity for one person (a gift to everyone costs more, never less).
  Future<void> _settleAfterNetworkFailure(int coinsBefore, int minCost) async {
    final now = await _readCoinsNow();
    switch (settleGift(before: coinsBefore, minCost: minCost, now: now)) {
      case GiftSettlement.charged:
        CrashReporting.log('gift: network failure but the server had charged it ($coinsBefore -> $now)');
        _coins = now!;
        notifyListeners();
      case GiftSettlement.notCharged:
        CrashReporting.log('gift: network failure, not charged');
        throw Exception(giftNotSentMessage);
      case GiftSettlement.unknown:
        CrashReporting.log('gift: network failure, balance not readable');
        throw Exception(giftUnconfirmedMessage);
    }
  }

  /// The balance straight from the server (the cached one may be stale after a dropped connection); null when that cannot be read either.
  Future<int?> _readCoinsNow() async {
    final uid = _profileId;
    if (uid == null) return null;
    try {
      final row = await supabase.from('wallets').select('coins').eq('profile_id', uid).maybeSingle().timeout(const Duration(seconds: 8));
      return (row?['coins'] as num?)?.toInt();
    } catch (_) {
      return null;
    }
  }

  /// Sends [gift] x [quantity] to everyone in the room as ONE server action: the host and whoever is on a seat, never the sender. The server charges
  /// price x people x quantity up front, so it either all goes or none of it does, and the room gets a single line ("sent 10x Rose to 5 people").
  /// Returns how many people got it.
  ///
  /// If the backend doesn't have the new function yet (an app newer than the database) it falls back to the old one, then to one gift per person
  /// in [fallbackRecipients] (see [GiftSender]).
  Future<int> sendGiftToAll(
    Gift gift, {
    required String liveStreamId,
    int quantity = 1,
    required List<AppUser> fallbackRecipients,
  }) async {
    CrashReporting.log('gift: sending ${gift.id} x$quantity to all');
    final before = _coins;
    int people;
    try {
      people = await _giftSender.sendToAll(gift, liveStreamId: liveStreamId, quantity: quantity, fallbackRecipients: fallbackRecipients);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      await _settleAfterNetworkFailure(before, gift.price * quantity);
      people = fallbackRecipients.length; // it went through, but the count was lost with the answer: the people we were sending to
    }
    CrashReporting.log('gift: sent ${gift.id} x$quantity to $people');
    return people;
  }

  /// The database has no function with that name (yet): PostgREST code PGRST202 / Postgres 42883.
  @visibleForTesting
  static bool isMissingFunction(Object e) => gift_sender.isMissingFunction(e);

  /// ALPHA: no real payment gateway yet, so this credits the pack's coins
  /// server-side via `dev_purchase_coins` (writes a `wallet_ledger` purchase
  /// row; the balance updates over Realtime). Swap for a real
  /// gateway + webhook before production.
  Future<void> buyCoins(CoinPack pack) async {
    await supabase.rpc('dev_purchase_coins', params: {'p_package_id': pack.id});
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _walletChannel?.unsubscribe();
    super.dispose();
  }
}

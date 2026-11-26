import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/supabase_client.dart';
import '../core/utils/ids.dart';

/// What a person's ACTIVE VIP gives that is DRAWN for other people (owner, 2026-11-11: "if a user purchases VIP, all the functions of VIP are applied to his profile ... profile card,
/// chat bubble, the level 2 times and other features"). The frame, entry effect, vehicle and room theme arrive as Store items (see `vip_grant_items`); the rest is read here from the
/// benefits of the products the person owns right now (`user_vip` -> `vip_products` -> `vip_product_benefits`, readable by everybody like `user_items`).
///
/// Kinds that do something (keys of `lib/features/vip/vip_kinds.dart` and the panel's `VIP_KINDS`):
///  * `comment_box`: a golden bubble around the person's chat lines in a live (the benefit's picture, when the panel gave one, is the bubble's background);
///  * `short_profile_decoration`: a VIP backdrop behind the person's profile card (the benefit's picture, else a golden one);
///  * `colourful_user_name`: the name drawn in colour in chat and on the profile;
///  * `hide_country`: the country flag is not shown to other people;
///  * `high_speed_upgrade`: the level XP is doubled, on the SERVER (`vip_xp_multiplier`, migration 20261111100000); here it only says the person has it.
@immutable
class VipPerks {
  const VipPerks({
    this.active = false,
    this.bubble = false,
    this.bubbleImageUrl,
    this.profileCard = false,
    this.profileCardImageUrl,
    this.colourfulName = false,
    this.hideCountry = false,
    this.xpBoost = false,
  });

  /// Owns a VIP product right now (whatever it lists).
  final bool active;
  final bool bubble;
  final String? bubbleImageUrl;
  final bool profileCard;
  final String? profileCardImageUrl;
  final bool colourfulName;
  final bool hideCountry;
  final bool xpBoost;

  static const none = VipPerks();

  bool get isNone => !active;

  /// Reads the `user_vip` rows of ONE person (each with its product and the product's benefits). Several products can be active at once: every perk any of them has counts,
  /// and a picture comes from the dearest product that has one.
  static VipPerks fromRows(List<Map<String, dynamic>> rows) {
    var active = false, bubble = false, card = false, colourful = false, hide = false, boost = false;
    String? bubbleImage, cardImage;
    var bubbleImagePrice = -1, cardImagePrice = -1;
    for (final r in rows) {
      final p = r['vip_products'];
      if (p is! Map) continue;
      active = true;
      final price = p['price_coins'] is num ? (p['price_coins'] as num).toInt() : 0;
      final benefits = p['vip_product_benefits'];
      if (benefits is! List) continue;
      for (final b in benefits) {
        if (b is! Map) continue;
        final image = b['image_url'] is String && (b['image_url'] as String).trim().isNotEmpty ? (b['image_url'] as String).trim() : null;
        switch (b['kind']) {
          case 'comment_box':
            bubble = true;
            if (image != null && price > bubbleImagePrice) {
              bubbleImage = image;
              bubbleImagePrice = price;
            }
          case 'short_profile_decoration':
            card = true;
            if (image != null && price > cardImagePrice) {
              cardImage = image;
              cardImagePrice = price;
            }
          case 'colourful_user_name':
            colourful = true;
          case 'hide_country':
            hide = true;
          case 'high_speed_upgrade':
            boost = true;
        }
      }
    }
    if (!active) return none;
    return VipPerks(
      active: true,
      bubble: bubble,
      bubbleImageUrl: bubbleImage,
      profileCard: card,
      profileCardImageUrl: cardImage,
      colourfulName: colourful,
      hideCountry: hide,
      xpBoost: boost,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VipPerks &&
      other.active == active &&
      other.bubble == bubble &&
      other.bubbleImageUrl == bubbleImageUrl &&
      other.profileCard == profileCard &&
      other.profileCardImageUrl == profileCardImageUrl &&
      other.colourfulName == colourfulName &&
      other.hideCountry == hideCountry &&
      other.xpBoost == xpBoost;

  @override
  int get hashCode => Object.hash(active, bubble, bubbleImageUrl, profileCard, profileCardImageUrl, colourfulName, hideCountry, xpBoost);
}

/// Reads the `user_vip` rows (with products and benefits) of these people; one call for the whole batch.
typedef VipPerksFetcher = Future<List<Map<String, dynamic>>> Function(List<String> profileIds);

Future<List<Map<String, dynamic>>> _fetchFromServer(List<String> ids) async {
  final rows = await supabase
      .from('user_vip')
      .select('profile_id, expires_at, vip_products!inner(price_coins, vip_product_benefits(kind, image_url))')
      .inFilter('profile_id', ids)
      .gt('expires_at', DateTime.now().toUtc().toIso8601String());
  return (rows as List).cast<Map<String, dynamic>>();
}

/// Keeps what each person's VIP gives, for the chat bubbles, names and profile cards that ask for it. A screen asks with [perksFor] (instant: the answer on hand, or [VipPerks.none]
/// while the first read is on its way); the people asked about in the same moment are read together in ONE call, the answers are kept [ttl], and the listeners are told only when an
/// answer CHANGED (so a room full of chat lines is not rebuilt for nothing). A failed read leaves the answer as it was and is tried again after a minute. It never throws.
class VipPerksCache extends ChangeNotifier {
  VipPerksCache({VipPerksFetcher? fetcher, this.ttl = const Duration(minutes: 5), this.batchWindow = const Duration(milliseconds: 150), this.maxBatch = 60})
      : _fetcher = fetcher ?? _fetchFromServer;

  static final VipPerksCache instance = VipPerksCache();

  final VipPerksFetcher _fetcher;
  final Duration ttl;
  final Duration batchWindow;
  final int maxBatch;

  final Map<String, ({VipPerks perks, DateTime at})> _kept = {};
  final Set<String> _wanted = {};
  final Map<String, DateTime> _retryAfter = {};
  Timer? _timer;
  bool _disposed = false;

  /// What [profileId]'s VIP gives, right now. Starts a read when nothing fresh is kept.
  VipPerks perksFor(String profileId) {
    if (profileId.isEmpty || !isRealId(profileId)) return VipPerks.none;
    final kept = _kept[profileId];
    final now = DateTime.now();
    final fresh = kept != null && now.difference(kept.at) < ttl;
    if (!fresh) {
      final wait = _retryAfter[profileId];
      if ((wait == null || now.isAfter(wait)) && _wanted.add(profileId)) _schedule();
    }
    return kept?.perks ?? VipPerks.none;
  }

  /// Forget what is kept for [profileId] and read it again at once (after a purchase).
  void invalidate(String profileId) {
    if (profileId.isEmpty || !isRealId(profileId)) return;
    _kept.remove(profileId);
    _retryAfter.remove(profileId);
    if (_wanted.add(profileId)) _schedule();
  }

  void _schedule() {
    if (_disposed) return;
    _timer ??= Timer(batchWindow, () {
      _timer = null;
      unawaited(_flush());
    });
  }

  Future<void> _flush() async {
    if (_disposed || _wanted.isEmpty) return;
    final batch = _wanted.take(maxBatch).toList();
    _wanted.removeAll(batch);
    if (_wanted.isNotEmpty) _schedule();
    var changed = false;
    try {
      final rows = await _fetcher(batch);
      if (_disposed) return;
      final byPerson = <String, List<Map<String, dynamic>>>{};
      for (final r in rows) {
        final id = r['profile_id'];
        if (id is String) (byPerson[id] ??= []).add(r);
      }
      final now = DateTime.now();
      for (final id in batch) {
        final perks = VipPerks.fromRows(byPerson[id] ?? const []);
        if ((_kept[id]?.perks ?? VipPerks.none) != perks) changed = true;   // what was shown before a first answer is "nothing"
        _kept[id] = (perks: perks, at: now);
        _retryAfter.remove(id);
      }
    } catch (_) {
      final again = DateTime.now().add(const Duration(minutes: 1));
      for (final id in batch) {
        _retryAfter[id] = again;
      }
    }
    if (changed && !_disposed) notifyListeners();
  }

  /// For tests: set an answer without any read.
  @visibleForTesting
  void seed(String profileId, VipPerks perks) {
    _kept[profileId] = (perks: perks, at: DateTime.now());
    notifyListeners();
  }

  @visibleForTesting
  void clear() {
    _kept.clear();
    _wanted.clear();
    _retryAfter.clear();
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

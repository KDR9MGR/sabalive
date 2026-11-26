import 'dart:async';
import 'dart:ui' show VoidCallback;

import '../../data/games_repository.dart';

/// Opening a Leader game (docs/LEADER_GAMES.md, "The app"): the company's game page is opened in a WebView with the player's game uid, a login token our server made for this launch,
/// the language and a room id in the address. The page tells the app three things through JavaScript channels (their Flutter WebView appendix): `pay` (the player has too few
/// coins: open our coin shop), `closeGame` (the player left the game) and `loadComplete`; after a top-up the app calls the page's `updateCoin()`.
///
/// Everything here is plain logic with no widgets, so it is tested without a phone.

/// The company's domains: a game page, its scripts and its pictures live on these. Only a page on one of them is ever opened (the address carries the player's login token).
const List<String> kLeaderDomains = ['leadercc.com', 'quantum-nexus.net', 'cloudfront.net'];

/// Is [host] one of the company's domains (or a sub-domain of one)?
bool leaderHostAllowed(String host) {
  final h = host.toLowerCase();
  return kLeaderDomains.any((d) => h == d || h.endsWith('.$d'));
}

/// May the game's WebView go to [url]? The top page only on the company's https domains (plus the blank / data pages a game builds); a frame inside it may load any https address.
bool leaderNavigationAllowed(String url, {required bool isMainFrame}) {
  final u = Uri.tryParse(url);
  if (u == null) return false;
  if (u.scheme == 'about' || u.scheme == 'blob' || u.scheme == 'data') return true;
  if (u.scheme != 'https' || u.userInfo.isNotEmpty) return false;
  return !isMainFrame || leaderHostAllowed(u.host);
}

/// How a game page wants the screen: the company's three modes.
enum LeaderScreen { full, hd, half }

/// The panel proportions (height / width) of a mode, or null for "the biggest panel the screen allows". HD is 750 x 1044 and the plain half screen is square, as their docs say.
double? leaderAspect(LeaderScreen s) => switch (s) {
      LeaderScreen.hd => 1044 / 750,
      LeaderScreen.half => 1.0,
      LeaderScreen.full => null,
    };

/// The address and the mode to open: the HD page when the game has one (the company's advice), else the half-screen page, else the full-screen page.
({String url, LeaderScreen screen})? leaderPick(LeaderUrls u) {
  if (u.hd != null) return (url: u.hd!, screen: LeaderScreen.hd);
  if (u.half != null) return (url: u.half!, screen: LeaderScreen.half);
  if (u.full != null) return (url: u.full!, screen: LeaderScreen.full);
  return null;
}

/// The complete address of the game's page: its own address (it already carries `pl=...`) plus `uid`, `token`, `lang` and `roomid`. Null when the game has no usable address or the
/// address is not https on a company domain, so a login token never goes anywhere else. Never log this: it carries the token.
Uri? leaderGameAddress(MerchantGame game, {required String uid, required String token, required String lang, String roomId = '0'}) {
  final urls = game.leader;
  final picked = urls == null ? null : leaderPick(urls);
  if (picked == null || uid.isEmpty || token.isEmpty) return null;
  final base = Uri.tryParse(picked.url);
  if (base == null || base.scheme != 'https' || base.userInfo.isNotEmpty || !leaderHostAllowed(base.host)) return null;
  return base.replace(queryParameters: {
    ...base.queryParameters,
    'uid': uid,
    'token': token,
    'lang': lang,
    'roomid': roomId.isEmpty ? '0' : roomId,
  });
}

/// The screen mode of the address [leaderGameAddress] would open.
LeaderScreen? leaderScreenOf(MerchantGame game) {
  final urls = game.leader;
  return urls == null ? null : leaderPick(urls)?.screen;
}

// the language codes the company's games understand (their "Appendix: Language Encoding"); the first group works in every game, the second in some
const Map<String, String> _languages = {
  'zh': 'zh-CN', 'en': 'en-US', 'ja': 'ja-JP', 'vi': 'vi-VN', 'th': 'th-TH', 'ms': 'ms-MY', 'hi': 'hi-IN', 'id': 'id-ID', 'ar': 'ar-EG', 'pt': 'pt-PT', 'es': 'es-ES', 'tr': 'tr-TR',
  'ru': 'ru-RU', 'ko': 'ko-KR', 'ur': 'ur-PK', 'fa': 'fa-IR', 'de': 'de-DE', 'it': 'it-IT', 'cs': 'cs-CZ', 'fr': 'fr-FR', 'ne': 'ne-NP', 'bn': 'bn-BD', 'tl': 'tl-PH', 'fil': 'tl-PH', 'uz': 'uz-UZ',
};

/// The company's language code for the app's language (`hi` -> `hi-IN`, `fil` -> `tl-PH`, Brazilian Portuguese -> `pt-PT`, the nearest they have); English when it is a language they do not list.
String leaderLanguage(String languageCode, {String? countryCode}) {
  final l = languageCode.toLowerCase().split(RegExp('[-_]')).first;
  if (l == 'zh' && (countryCode == 'TW' || countryCode == 'HK' || countryCode == 'MO')) return 'zh-TW';
  return _languages[l] ?? 'en-US';
}

/// How long a game may take to start before the screen says so (a slow line can need about a minute). The sentence is the one the other new games use, so it is translated already.
const Duration kLeaderLoadTimeout = Duration(seconds: 90);
const String kLeaderTimeoutMessage = 'The game is taking too long to load. Check your connection, then close it and try again.';

/// The names of the JavaScript channels the game page calls (their Flutter appendix): `pay`, `closeGame`, `loadComplete`.
const String kLeaderPayChannel = 'pay';
const String kLeaderCloseChannel = 'closeGame';
const String kLeaderLoadedChannel = 'loadComplete';
const List<String> kLeaderChannels = [kLeaderPayChannel, kLeaderCloseChannel, kLeaderLoadedChannel];

/// What the page asked for, as the screen acts on it. A second `pay` while the coin shop is still open is ignored (a game may ask again when a player taps twice).
class LeaderBridge {
  LeaderBridge({required this.onPay, required this.onClose, required this.onLoaded});

  /// Open the coin shop and, when it comes back, tell the game to update its coins.
  final Future<void> Function() onPay;
  final VoidCallback onClose;
  final VoidCallback onLoaded;
  bool _paying = false;

  bool get paying => _paying;

  /// One message from the page, by the channel it came on. Anything else is ignored.
  Future<void> handle(String channel) async {
    switch (channel) {
      case kLeaderCloseChannel:
        onClose();
      case kLeaderLoadedChannel:
        onLoaded();
      case kLeaderPayChannel:
        if (_paying) return;
        _paying = true;
        try {
          await onPay();
        } finally {
          _paying = false;
        }
    }
  }
}

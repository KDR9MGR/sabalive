import 'package:flutter/foundation.dart';

import '../config/feature_flags.dart';
import '../config/supabase_client.dart';
import 'leader_game_icons.dart';

/// Our merchant identity at the Tulasi game platform. It appears in every game URL, so it is not a secret.
const int kTulasiMerchantId = 1503251;

/// Where the games live unless the platform sent a different domain for a game.
const String kTulasiDefaultGameDomain = 'https://gamesp.tulasigame.com/';

/// The platform's room id (it asked for 111 for now).
const int kTulasiRoomId = 111;

/// Who runs a game: Tulasi (a game URL we open), SUD (its native SDK, see `supabase/functions/sud`) or Leader (a game address from the company's list that we open with the
/// player's uid, a login token and the language, see `docs/LEADER_GAMES.md`).
enum GameProvider { tulasi, sud, leader }

/// The addresses a Leader game can be opened at (the company's list gives at least one): a full-screen page, an "HD" half-screen page (750 x 1044) and a plain half-screen page (1 : 1).
class LeaderUrls {
  const LeaderUrls({this.hd, this.full, this.half});
  final String? hd;
  final String? full;
  final String? half;

  bool get isEmpty => hd == null && full == null && half == null;
}

/// One game we can open: a Tulasi game (the `merchant_games` table, filled by the `tulasi` Edge Function), a SUD game (`sud_games`, kept from the panel) or a Leader game
/// (`leader_games`, filled from the company's list).
class MerchantGame {
  const MerchantGame({
    required this.id,
    required this.name,
    this.identification,
    this.imageUrl,
    this.description,
    this.gameDomain,
    this.provider = GameProvider.tulasi,
    this.aspect,
    this.usesCoins = false,
    this.addedAt,
    this.leader,
  });

  factory MerchantGame.fromRow(Map<String, dynamic> row) => MerchantGame(
        id: (row['id'] as num).toInt(),
        name: (row['name'] as String?)?.trim() ?? '',
        identification: _clean(row['identification']),
        imageUrl: _clean(row['image_url']),
        description: _clean(row['description']),
        gameDomain: _clean(row['game_domain']),
        addedAt: _date(row['added_at']),
      );

  /// A row of `sud_games`. Its id starts at 1,000,000 so it never meets a Tulasi id in the one merged list; the game's own id stays in the path-like
  /// [identification] (`sud-<SUD game id>`), which is also where the page size is remembered.
  factory MerchantGame.fromSudRow(Map<String, dynamic> row) => MerchantGame(
        id: (row['id'] as num).toInt(),
        name: (row['name'] as String?)?.trim() ?? '',
        identification: 'sud-${row['provider_game_id']}',
        imageUrl: _clean(row['image_url']),
        description: _clean(row['description']),
        provider: GameProvider.sud,
        aspect: (row['aspect'] as num?)?.toDouble(),
        usesCoins: row['uses_coins'] == true,
        addedAt: _date(row['added_at']),
      );

  /// A row of `leader_games`. Its id starts at 2,000,000 (never meets a Tulasi or SUD id); the company's own game id stays in [identification] (`leader-<id>`).
  /// Their list has no pictures: [imageUrl] is empty unless a row was given one by hand, and the card then draws the picture bundled in the app ([iconAsset]) or a plain tile.
  factory MerchantGame.fromLeaderRow(Map<String, dynamic> row) => MerchantGame(
        id: (row['id'] as num).toInt(),
        name: (row['name'] as String?)?.trim() ?? '',
        identification: 'leader-${row['provider_game_id']}',
        imageUrl: _clean(row['image_url']),
        provider: GameProvider.leader,
        usesCoins: row['uses_coins'] != false,
        addedAt: _date(row['added_at']),
        leader: LeaderUrls(hd: _clean(row['hd_url']), full: _clean(row['full_url']), half: _clean(row['half_url'])),
      );

  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

  static String? _clean(Object? v) {
    final s = v is String ? v.trim() : null;
    return s == null || s.isEmpty ? null : s;
  }

  final int id;
  final String name;

  /// The game's path in its URL, e.g. `kingdoms`.
  final String? identification;
  final String? imageUrl;
  final String? description;

  /// A domain the platform sent for this game (a custom one); null = the default.
  final String? gameDomain;

  final GameProvider provider;

  /// A SUD game's height / width (from SUD's minimum-size table): its page has no Cocos engine to measure, so the panel starts at, and keeps, this.
  final double? aspect;

  /// Whether players stake wallet coins in it (a SUD coin game; every Tulasi game does).
  final bool usesCoins;

  /// When we first stored the game (the database's `added_at`), for "Newest / Oldest". Null on a server that does not have the column yet.
  final DateTime? addedAt;

  /// A Leader game's addresses (null for the others).
  final LeaderUrls? leader;

  /// The picture bundled in the app for a Leader game that has no `image_url` (see `leader_game_icons.dart`); null for every other game.
  String? get iconAsset => isLeader && imageUrl == null ? leaderIconAsset(name) : null;

  /// A game you stake coins in: every Tulasi game, and a SUD game marked as a coin game. The others are party games.
  bool get stakesCoins => !isSud || usesCoins;

  bool get isSud => provider == GameProvider.sud;
  bool get isLeader => provider == GameProvider.leader;

  /// Can it be opened at all (it needs a path; a Leader game needs an address)?
  bool get launchable => identification != null && (!isLeader || !(leader?.isEmpty ?? true));
}

/// How much a game was opened in the last 14 days: times, and by how many different people (`game_popularity`, rebuilt every 15 minutes).
class GamePopularity {
  const GamePopularity({required this.plays, required this.players});
  final int plays;
  final int players;
}

/// A launch: for a Tulasi game the one-time token the platform will present back to us and our permanent numeric player id; for a SUD game the ready address
/// of our game page (it carries the one-time login code) and the game's proportions.
class GameSession {
  const GameSession({required this.token, required this.uid, this.url, this.aspect});

  factory GameSession.fromJson(Map<String, dynamic> j) =>
      GameSession(token: j['token'] as String, uid: (j['uid'] as num).toInt());

  /// The answer of the `sud` function's `launch` route: `{ url, aspect, ... }`.
  factory GameSession.fromSud(Map<dynamic, dynamic> j) {
    final raw = j['url'];
    final url = raw is String ? Uri.tryParse(raw) : null;
    if (url == null || url.scheme != 'https' || url.host.isEmpty) throw Exception('This game is not available right now');
    return GameSession(token: '', uid: 0, url: url, aspect: (j['aspect'] as num?)?.toDouble());
  }

  /// The answer of `leader_start_game`: `{ ok, token, uid, msg }`. A refusal carries the sentence to show; the token is never logged.
  factory GameSession.fromLeader(Map<dynamic, dynamic> j) {
    if (j['ok'] != true) {
      final msg = j['msg'];
      throw Exception(msg is String && msg.trim().isNotEmpty ? msg : 'This game is not available right now');
    }
    final token = j['token'];
    final uid = int.tryParse('${j['uid']}');
    if (token is! String || token.isEmpty || uid == null) throw Exception('This game is not available right now');
    return GameSession(token: token, uid: uid);
  }

  final String token;
  final int uid;

  /// Set for a SUD game: open exactly this address.
  final Uri? url;
  final double? aspect;
}

/// The domain to open a game on: the game's own if it is a proper https domain, else the default. Always ends with `/`.
String gameDomainFor(MerchantGame game) {
  final custom = game.gameDomain;
  if (custom != null) {
    final u = Uri.tryParse(custom);
    if (u != null && u.scheme == 'https' && u.host.contains('.') && u.userInfo.isEmpty) {
      return custom.endsWith('/') ? custom : '$custom/';
    }
  }
  return kTulasiDefaultGameDomain;
}

/// The complete game URL: `<domain><identification>/?merchant=..&gameId=..&lang=..&isLandscape=..&roomId=..&token=..`.
/// The platform wants every parameter kept as it is. Never log this: it carries the token.
Uri buildGameUrl(MerchantGame game, String token, {String lang = 'en', bool landscape = false}) {
  final base = Uri.parse(gameDomainFor(game));
  final path = '${base.path.endsWith('/') ? base.path : '${base.path}/'}${game.identification}/';
  return base.replace(
    path: path,
    queryParameters: {
      'merchant': '$kTulasiMerchantId',
      'gameId': '${game.id}',
      'lang': lang,
      'isLandscape': '$landscape',
      'roomId': '$kTulasiRoomId',
      'token': token,
    },
  );
}

/// What a game page may navigate to, and what its `tulasigame://` messages mean.
enum GameNavigation { allow, exit, recharge, block }

/// Decides one navigation of the game's WebView. [gameHost] is the host the game was opened on.
GameNavigation decideGameNavigation(String url, {required String gameHost}) {
  final u = Uri.tryParse(url);
  if (u == null) return GameNavigation.block;
  if (u.scheme == 'tulasigame') {
    return switch (u.host) {
      'exit' => GameNavigation.exit,
      'recharge' => GameNavigation.recharge,
      _ => GameNavigation.block,
    };
  }
  if (u.scheme == 'about' || u.scheme == 'blob' || u.scheme == 'data') return GameNavigation.allow;
  if (u.scheme != 'https') return GameNavigation.block;
  final h = u.host.toLowerCase();
  if (_withoutWww(h) == _withoutWww(gameHost.toLowerCase()) || h == 'tulasigame.com' || h.endsWith('.tulasigame.com')) return GameNavigation.allow;
  return GameNavigation.block;
}

/// A site and its `www.` twin are one place: our own site redirects `sabalive.in` to `www.sabalive.in`, and refusing that redirect left a SUD game's panel black (2026-10-28).
String _withoutWww(String host) => host.startsWith('www.') ? host.substring(4) : host;

class GamesRepository {
  GamesRepository({
    @visibleForTesting Future<dynamic> Function(String function, Map<String, dynamic> body)? invoke,
    @visibleForTesting Future<dynamic> Function(String function)? rpc,
  })  : _invoke = invoke ?? _invokeFunction,
        _rpc = rpc ?? _callRpc;

  final Future<dynamic> Function(String function, Map<String, dynamic> body) _invoke;
  final Future<dynamic> Function(String function) _rpc;

  static Future<dynamic> _invokeFunction(String function, Map<String, dynamic> body) async =>
      (await supabase.functions.invoke(function, body: body)).data;

  static Future<dynamic> _callRpc(String function) => supabase.rpc(function);

  /// The enabled games: Tulasi's in the platform's order, then SUD's in the panel's order, then Leader's.
  Future<List<MerchantGame>> games() async {
    // status 1 = on in Tulasi's dashboard; hidden = switched off on OUR side from the panel's Games page (a Sync never changes it)
    final rows = await supabase.from('merchant_games').select().eq('status', 1).eq('hidden', false).order('sort_order', ascending: true);
    return [
      for (final r in rows)
        if ((r['name'] as String?)?.trim().isNotEmpty == true) MerchantGame.fromRow(r),
      ...await _sudGames(),
      ...await _leaderGames(),
    ];
  }

  /// Leader's games. Never fails the list: a server without the table (an older database) or a failed read simply has none, and the other providers' still show.
  Future<List<MerchantGame>> _leaderGames() async {
    if (FeatureFlags.leaderComingSoon) return const []; // a Play-store build: "coming soon", nothing to read
    try {
      final rows = await supabase.from('leader_games').select().eq('status', 1).eq('hidden', false).order('sort_order', ascending: true).order('id', ascending: true);
      return [
        for (final r in rows)
          if ((r['name'] as String?)?.trim().isNotEmpty == true) MerchantGame.fromLeaderRow(Map<String, dynamic>.from(r)),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// What the games were opened how often in the last 14 days, by the game's id. Never fails the list: a server without the table (an older
  /// database), or a read that fails, simply has no counts, and "Most played" then keeps the panel's order.
  Future<Map<int, GamePopularity>> popularity() async {
    try {
      final rows = await supabase.from('game_popularity').select();
      return {
        for (final r in rows)
          if (r['game_id'] is num)
            (r['game_id'] as num).toInt(): GamePopularity(plays: (r['plays'] as num?)?.toInt() ?? 0, players: (r['players'] as num?)?.toInt() ?? 0),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Tells the server that this person opened [game] (it counts once a minute per person and game). Never fails the launch.
  Future<void> recordPlay(MerchantGame game) async {
    if (game.isLeader) return; // not counted (yet): the server's play log knows only the other two providers' ids
    try {
      await supabase.rpc('record_game_play', params: {'p_game_id': game.id});
    } catch (_) {
      // an older server has no such function: nothing is counted, nothing is shown
    }
  }

  /// SUD's games. Never fails the list: a server without the table (or a read that fails) simply has no SUD games, and Tulasi's still show.
  Future<List<MerchantGame>> _sudGames() async {
    try {
      final rows = await supabase.from('sud_games').select().eq('status', 1).eq('hidden', false).order('sort_order', ascending: true).order('id', ascending: true);
      return [
        for (final r in rows)
          if ((r['name'] as String?)?.trim().isNotEmpty == true && r['provider_game_id'] != null) MerchantGame.fromSudRow(Map<String, dynamic>.from(r)),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Starts a launch. A Tulasi launch is checked on the server (18+, not a ghost, games on). A SUD launch goes through the `sud` function, which asks the
  /// database the same questions (and, for a coin game, the coin switch), mints the login code and answers with the address of our game page.
  /// [roomId] is the live the person is in, so everyone in that live plays together; without one the table is the person's own. [lang] is the app language.
  Future<GameSession> start(MerchantGame game, {String? roomId, String lang = 'en'}) async {
    if (game.isLeader) {
      // a login token for this player (the database checks 18+, ghosts and the switches); the game's own server sends it back to our `leader` function
      final data = await _rpc('leader_start_game');
      if (data is! Map) throw Exception('This game is not available right now');
      return GameSession.fromLeader(data);
    }
    if (game.isSud) {
      final data = await _invoke('sud/launch', {'gameId': game.id, if (roomId != null && roomId.isNotEmpty) 'roomId': roomId, 'lang': lang});
      if (data is! Map) throw Exception('This game is not available right now');
      return GameSession.fromSud(data);
    }
    final j = await supabase.rpc('start_game_session', params: {'p_game_id': '${game.id}'});
    return GameSession.fromJson(Map<String, dynamic>.from(j as Map));
  }
}

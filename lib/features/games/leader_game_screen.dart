import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/i18n/text.dart';
import '../../data/games_repository.dart';
import '../../router/app_nav.dart';
import 'game_panel.dart';
import 'game_webview_screen.dart' show GameExit;
import 'leader_launch.dart';

/// A Leader game in a WebView, shown as the usual game panel ([GamePanelFrame]). The game page is opened with the player's uid, a login token (made for this launch by
/// `leader_start_game`), the language and a room id; the company's game server then talks to OUR `leader` function with that token (login, bets, wins).
///
/// The page calls the app through three JavaScript channels: `pay` (too few coins) opens the coin shop above the game and, when it comes back, calls the page's `updateCoin()`;
/// `closeGame` closes the panel; `loadComplete` ends the load watch. When the app's language changes while the game is open the game is opened again in the new language (the page
/// reads `lang` from its address). Only the company's own https domains are followed.
class LeaderGameScreen extends StatefulWidget {
  const LeaderGameScreen({super.key, required this.game, required this.session, this.onRecharge, this.roomId = '0'});

  final MerchantGame game;
  final GameSession session;

  /// Opens the coin shop (default: the app's own, over the game). Replaced in tests.
  final Future<void> Function(BuildContext context)? onRecharge;

  /// The room id the page is told ("0" = none).
  final String roomId;

  @override
  State<LeaderGameScreen> createState() => _LeaderGameScreenState();
}

class _LeaderGameScreenState extends State<LeaderGameScreen> {
  late final WebViewController _controller;
  late final LeaderBridge _bridge;
  bool _loading = true;
  bool _failed = false;
  bool _slow = false;
  bool _started = false;
  String? _lang;
  Timer? _watch;

  late final LeaderScreen _mode = leaderScreenOf(widget.game) ?? LeaderScreen.hd;

  @override
  void initState() {
    super.initState();
    _bridge = LeaderBridge(onPay: _pay, onClose: () => _close(GameExit.closed), onLoaded: _loaded);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => leaderNavigationAllowed(r.url, isMainFrame: r.isMainFrame) ? NavigationDecision.navigate : NavigationDecision.prevent,
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (e) {
            // a broken picture or script inside the page is the game's business; a page that cannot load at all is ours
            if ((e.isForMainFrame ?? false) && mounted) setState(() => _failed = true);
          },
        ),
      );
    for (final channel in kLeaderChannels) {
      _controller.addJavaScriptChannel(channel, onMessageReceived: (_) => unawaited(_bridge.handle(channel)));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.maybeLocaleOf(context);
    final lang = leaderLanguage(locale?.languageCode ?? 'en', countryCode: locale?.countryCode);
    if (!_started) {
      _started = true;
      _lang = lang;
      _load();
    } else if (lang != _lang) {
      _lang = lang; // the person changed the app's language: the game reads its language from its address, so it is opened again
      _load();
    }
  }

  Uri? get _address => leaderGameAddress(widget.game, uid: '${widget.session.uid}', token: widget.session.token, lang: _lang ?? 'en-US', roomId: widget.roomId);

  void _load() {
    final address = _address;
    if (address == null) {
      setState(() => _failed = true);
      return;
    }
    setState(() {
      _failed = false;
      _slow = false;
      _loading = true;
    });
    _watch?.cancel();
    _watch = Timer(kLeaderLoadTimeout, () {
      if (mounted) setState(() => _slow = true);
    });
    unawaited(_controller.loadRequest(address));
  }

  void _loaded() {
    _watch?.cancel();
    if (mounted) {
      setState(() {
        _slow = false;
        _loading = false;
      });
    }
  }

  /// The game says the player has too few coins: the coin shop opens above the game, and when it closes the game is told to read the coins again.
  Future<void> _pay() async {
    if (!mounted) return;
    await (widget.onRecharge ?? AppNav.buyCoins)(context);
    if (!mounted) return;
    try {
      await _controller.runJavaScript('updateCoin();');
    } catch (_) {
      // the page has no such function (yet): it reads the coins again by itself the next time it asks
    }
  }

  void _close(GameExit why) {
    if (mounted) Navigator.of(context).pop(why);
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aspect = leaderAspect(_mode) ?? gameFillAspect(MediaQuery.of(context));
    return GamePanelFrame(
      title: widget.game.name,
      aspect: aspect,
      onClose: () => _close(GameExit.closed),
      child: Stack(
        children: [
          Positioned.fill(child: WebViewWidget(controller: _controller)),
          if (_loading && !_failed && !_slow) const Center(child: CircularProgressIndicator()),
          if (_failed || _slow)
            ColoredBox(
              color: const Color(0xE6000000),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_failed ? 'Could not open the game' : kLeaderTimeoutMessage, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 12),
                      FilledButton(key: const ValueKey('leader-retry'), onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/data/games_repository.dart';
import 'package:sabalive/features/games/game_webview_screen.dart';
import 'package:sabalive/features/games/leader_game_screen.dart';
import 'package:sabalive/features/games/leader_launch.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// What the company's tests ask of the app, driven through the real screen with a stand-in for the phone's WebView: the page is opened with this player's uid, token, language and
/// room; `pay` opens the coin shop and then calls `updateCoin()`; `closeGame` closes; a changed app language opens the game again in the new language; a page outside the company's
/// domains is never followed; a page that cannot load, or that is too slow, says so and can be retried.
const _dragon = MerchantGame(
  id: 2000001,
  name: 'Dragon Tiger II',
  identification: 'leader-9',
  provider: GameProvider.leader,
  usesCoins: true,
  leader: LeaderUrls(hd: 'https://sg-test.leadercc.com/sabalive_games/dragon_tiger2_medium/index.html?pl=sabalive'),
);
const _session = GameSession(token: 'TOKEN-ABC', uid: 10056);

class _FakePlatform extends WebViewPlatform {
  final controllers = <_FakeController>[];

  _FakeController get page => controllers.single;

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) {
    final c = _FakeController(params);
    controllers.add(c);
    return c;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) => _FakeDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => _FakeWidget(params);
}

class _FakeDelegate extends PlatformNavigationDelegate {
  _FakeDelegate(super.params) : super.implementation();
  NavigationRequestCallback? onNavigation;
  WebResourceErrorCallback? onError;
  PageEventCallback? onStarted;
  PageEventCallback? onFinished;

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback onNavigationRequest) async => onNavigation = onNavigationRequest;
  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async => onStarted = onPageStarted;
  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async => onFinished = onPageFinished;
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback onWebResourceError) async => onError = onWebResourceError;
}

class _FakeController extends PlatformWebViewController {
  _FakeController(super.params) : super.implementation();
  final loads = <Uri>[];
  final scripts = <String>[];
  final channels = <String, void Function(JavaScriptMessage)>{};
  _FakeDelegate? delegate;
  JavaScriptMode? mode;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async => mode = javaScriptMode;
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async => delegate = handler as _FakeDelegate;
  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams javaScriptChannelParams) async =>
      channels[javaScriptChannelParams.name] = javaScriptChannelParams.onMessageReceived;
  @override
  Future<void> loadRequest(LoadRequestParams params) async => loads.add(params.uri);
  @override
  Future<void> runJavaScript(String javaScript) async => scripts.add(javaScript);

  void say(String channel) => channels[channel]!(JavaScriptMessage(message: ''));
}

class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black, child: SizedBox.expand());
}

void main() {
  late _FakePlatform platform;
  final recharges = <int>[];
  GameExit? closedWith;
  var closed = false;

  setUp(() {
    platform = _FakePlatform();
    WebViewPlatform.instance = platform;
    recharges.clear();
    closedWith = null;
    closed = false;
  });

  Widget app({Locale locale = const Locale('en'), Future<void> Function(BuildContext)? onRecharge, String roomId = '0'}) => MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('hi'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open'),
                onPressed: () async {
                  closedWith = await Navigator.of(context).push<GameExit>(MaterialPageRoute(
                    builder: (_) => LeaderGameScreen(
                      game: _dragon,
                      session: _session,
                      roomId: roomId,
                      onRecharge: onRecharge ?? (c) async => recharges.add(recharges.length + 1),
                    ),
                  ));
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

  Future<void> open(WidgetTester t, {Locale locale = const Locale('en'), Future<void> Function(BuildContext)? onRecharge, String roomId = '0'}) async {
    await t.pumpWidget(app(locale: locale, onRecharge: onRecharge, roomId: roomId));
    await t.tap(find.byKey(const ValueKey('open')));
    await t.pumpAndSettle();
  }

  testWidgets('the game is opened with this player\'s uid, the token of this launch, the language and a room, on the company\'s own page', (t) async {
    await open(t);
    final c = platform.page;
    expect(c.mode, JavaScriptMode.unrestricted);
    expect(c.loads, hasLength(1));
    final u = c.loads.single;
    expect(u.host, 'sg-test.leadercc.com');
    expect(u.path, '/sabalive_games/dragon_tiger2_medium/index.html');
    expect(u.queryParameters, {'pl': 'sabalive', 'uid': '10056', 'token': 'TOKEN-ABC', 'lang': 'en-US', 'roomid': '0'});
    expect(c.channels.keys, containsAll(['pay', 'closeGame', 'loadComplete']));
  });

  testWidgets('deposit: the game asks to pay, the coin shop opens above it once, and when it closes the game is told to update its coins', (t) async {
    final gate = Completer<void>();
    var opened = 0;
    await open(t, onRecharge: (c) async {
      opened++;
      await gate.future;
    });
    platform.page.say('pay');
    platform.page.say('pay'); // a second ask while the shop is open
    await t.pump();
    expect(opened, 1);
    expect(platform.page.scripts, isEmpty, reason: 'not told yet: the shop is still open');
    gate.complete();
    await t.pump();
    await t.pump();
    expect(platform.page.scripts, ['updateCoin();']);
    expect(closed, isFalse, reason: 'the game stays open under the shop');
  });

  testWidgets('exit: the game\'s closeGame closes the panel and says it was closed (not a coin-shop request)', (t) async {
    await open(t);
    platform.page.say('closeGame');
    await t.pumpAndSettle();
    expect(closed, isTrue);
    expect(closedWith, GameExit.closed);
  });

  testWidgets('the close button closes it too', (t) async {
    await open(t);
    await t.tap(find.byKey(const ValueKey('game-panel-close')));
    await t.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('language: a language the company lists is sent, and changing the app\'s language opens the game again in the new one', (t) async {
    await open(t, locale: const Locale('ar'));
    expect(platform.page.loads.single.queryParameters['lang'], 'ar-EG');
    await t.pumpWidget(app(locale: const Locale('hi')));
    await t.pumpAndSettle();
    final loads = platform.page.loads;
    expect(loads, hasLength(2), reason: 'opened again, not kept in the old language');
    expect(loads.last.queryParameters['lang'], 'hi-IN');
    expect(loads.last.queryParameters['token'], 'TOKEN-ABC');
    // and rebuilding with the same language does nothing more
    await t.pumpWidget(app(locale: const Locale('hi')));
    await t.pumpAndSettle();
    expect(platform.page.loads, hasLength(2));
  });

  testWidgets('a room id given to the screen reaches the address', (t) async {
    await open(t, roomId: 'table-7');
    expect(platform.page.loads.single.queryParameters['roomid'], 'table-7');
  });

  testWidgets('the top page is never taken outside the company\'s https domains', (t) async {
    await open(t);
    final nav = platform.page.delegate!.onNavigation!;
    Future<NavigationDecision> ask(String url, {bool main = true}) async => await nav(NavigationRequest(url: url, isMainFrame: main));
    expect(await ask('https://sg-test.leadercc.com/next'), NavigationDecision.navigate);
    expect(await ask('https://example.com/phish'), NavigationDecision.prevent);
    expect(await ask('http://sg-test.leadercc.com/plain'), NavigationDecision.prevent);
    expect(await ask('https://example.com/frame', main: false), NavigationDecision.navigate);
  });

  testWidgets('a page that cannot load says so and Retry opens it again; a broken picture inside the page is ignored', (t) async {
    await open(t);
    platform.page.delegate!.onError!(WebResourceError(errorCode: -2, description: 'x', isForMainFrame: false));
    await t.pump();
    expect(find.text('Could not open the game'), findsNothing);
    platform.page.delegate!.onError!(WebResourceError(errorCode: -2, description: 'offline', isForMainFrame: true));
    await t.pump();
    expect(find.text('Could not open the game'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('leader-retry')));
    await t.pump();
    expect(platform.page.loads, hasLength(2));
    expect(find.text('Could not open the game'), findsNothing);
  });

  testWidgets('a game that never finishes loading says so after the wait; loadComplete cancels that', (t) async {
    await open(t);
    await t.pump(kLeaderLoadTimeout + const Duration(seconds: 1));
    expect(find.text(kLeaderTimeoutMessage), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('leader-retry')));
    await t.pump();
    expect(find.text(kLeaderTimeoutMessage), findsNothing);
    platform.page.say('loadComplete');
    await t.pump(kLeaderLoadTimeout + const Duration(seconds: 1));
    expect(find.text(kLeaderTimeoutMessage), findsNothing, reason: 'it said it loaded');
  });
}

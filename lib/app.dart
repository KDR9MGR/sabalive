import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'config/app_environment.dart';
import 'config/feature_flags.dart';
import 'core/i18n/app_language.dart';
import 'core/i18n/i18n.dart';
import 'core/widgets/permissions_prompt_host.dart';
import 'features/auth/auth_flow.dart';
import 'features/auth/profile_completion_screen.dart';
import 'features/live/live_access_exit.dart';
import 'features/live/widgets/home_notice_layer.dart';
import 'features/live/widgets/live_back_guard.dart';
import 'features/maintenance/maintenance_banner.dart';
import 'features/release/play_update_gate.dart';
import 'features/release/update_lock_watcher.dart';
import 'features/release/update_required_gate.dart';
import 'features/maintenance/maintenance_screen.dart';
import 'features/calls/incoming_call_banner.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/main_shell.dart';
import 'features/splash/splash_screen.dart';
import 'services/crash_reporting.dart';
import 'state/active_live_session_controller.dart';
import 'state/remote_config_controller.dart';
import 'state/auth_controller.dart';
import 'state/calls_controller.dart';
import 'state/live_streams_controller.dart';
import 'state/maintenance_controller.dart';
import 'state/play_update_controller.dart';
import 'state/session_controller.dart';
import 'state/theme_config_controller.dart';
import 'state/wallet_controller.dart';
import 'theme/app_theme.dart';

/// Lets code outside the widget tree (the share-link deep-link handler)
/// navigate without needing a BuildContext of its own.
final rootNavigatorKey = GlobalKey<NavigatorState>();

class SabaLiveApp extends StatelessWidget {
  const SabaLiveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: MaintenanceController.instance),
        ChangeNotifierProvider(create: (_) {
          final auth = AuthController();
          // a crash report carries the visible app ID of the person it happened to (never for a ghost account, which is meant to stay unseen)
          auth.addListener(() {
            final user = auth.user;
            CrashReporting.setUser(user == null || user.isGhost ? null : user.displayId);
          });
          return auth;
        }),
        ChangeNotifierProvider(create: (_) => WalletController()),
        ChangeNotifierProvider(create: (_) => SessionController()),
        ChangeNotifierProvider(create: (_) => CallsController()),
        ChangeNotifierProvider(create: (_) => ThemeConfigController()),
        ChangeNotifierProvider(create: (_) => ActiveLiveSessionController()),
        // the live list stops listening to Realtime while a live is open full-screen (the list is not on screen), and reads once when it is back
        ChangeNotifierProxyProvider<ActiveLiveSessionController, LiveStreamsController>(
          create: (_) => LiveStreamsController(),
          update: (_, session, streams) => (streams ?? LiveStreamsController())..setInLiveRoom(session.isActive && !session.isMinimized),
        ),
      ],
      child: _LiveBackInterceptor(
       child: Consumer<ThemeConfigController>(
        builder: (context, themeConfig, _) => ValueListenableBuilder<AppLanguage>(
         valueListenable: I18n.notifier,
         builder: (context, language, _) => MaterialApp(
          // the app's chosen language: Material's own words (dialogs, pickers) and
          // right-to-left layouts follow it too
          locale: language.locale,
          supportedLocales: [for (final l in kLanguages) l.locale],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          navigatorKey: rootNavigatorKey,
          navigatorObservers: [UnfocusOnPopup()],
          title: 'SABALIVE',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark(
            primary: themeConfig.primary,
            secondary: themeConfig.secondary,
            fontFamilyOverride: themeConfig.fontFamily,
          ),
          home: const _RootGate(),
          // A true root-level overlay, above the Navigator's own routes
          // entirely — not tied to any single route's position in the
          // stack the way a Stack inside _RootGate would be (that only
          // renders while _RootGate's own route is topmost; push anything
          // else — a profile, a chat — and it'd be covered). This is what
          // lets a minimized (or even full-screen) live session stay
          // mounted and interactive-underneath no matter where the user
          // navigates elsewhere in the app.
          builder: (context, child) => EnvironmentRibbon(
            show: AppEnvironment.isStaging,
            // "Update required" covers the app when this build is below the server's minimum version
            child: UpdateRequiredGate(
              controller: RemoteConfigController.instance,
              // Google Play's own check: a newer version on Play for this phone covers the app until the phone has it (lib/state/play_update_controller.dart)
              child: PlayUpdateGate(
                controller: PlayUpdateController.instance,
                // either update screen covers the app but tears nothing down: take a running live down so it does not go on behind the cover
                child: UpdateLockWatcher(
                  listenable: _updateLocks,
                  isLocked: () => RemoteConfigController.instance.updateRequired || PlayUpdateController.instance.locked,
                  onLocked: () => context.read<ActiveLiveSessionController>().end(),
                  child: _LiveBanWatcher(
                    child: _MaintenanceOverlay(
                      child: Stack(
                        children: [?child, const _HomeNotices(), const _ActiveLiveSessionOverlay()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
         ),
        ),
      ),
     ),
    );
  }
}

/// Changes of either "Update required" lock (the server's minimum version, Google Play's own check), for `UpdateLockWatcher`.
final Listenable _updateLocks = Listenable.merge([RemoteConfigController.instance, PlayUpdateController.instance]);

/// Gets the system back button BEFORE the app's root Navigator does, so a live that
/// is on screen answers it (closing whatever is open over the live, else asking
/// "leave / end?") instead of the page underneath silently popping. It must sit
/// above MaterialApp: observers are asked in registration order, and WidgetsApp
/// registers the root Navigator's own handler when it is created.
class _LiveBackInterceptor extends StatefulWidget {
  const _LiveBackInterceptor({required this.child});
  final Widget child;

  @override
  State<_LiveBackInterceptor> createState() => _LiveBackInterceptorState();
}

class _LiveBackInterceptorState extends State<_LiveBackInterceptor> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() => context.read<ActiveLiveSessionController>().handleBack();

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Puts the maintenance screen over the whole app while it is locked, and a thin
/// notice while maintenance is coming. Being above the Navigator, the live
/// overlay and every route, nothing can be navigated to underneath it.
///
/// When the lock lands the user's live (if any) is ended; when it lifts, the
/// feed and profile are refreshed and the app carries on. It also hands the
/// server's "log everyone out" version to the auth controller.
class _MaintenanceOverlay extends StatefulWidget {
  const _MaintenanceOverlay({required this.child});
  final Widget child;

  @override
  State<_MaintenanceOverlay> createState() => _MaintenanceOverlayState();
}

class _MaintenanceOverlayState extends State<_MaintenanceOverlay> {
  final _controller = MaintenanceController.instance;
  bool _wasLocked = false;
  int? _lastVersion;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChange);
    _wasLocked = _controller.locked;
    WidgetsBinding.instance.addPostFrameCallback((_) => _onChange());
  }

  @override
  void dispose() {
    _controller.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    final locked = _controller.locked;
    if (locked && !_wasLocked) {
      // maintenance began while someone was live: take them out of the room
      context.read<ActiveLiveSessionController>().end();
    } else if (!locked && _wasLocked) {
      // it is over: bring the data on screen up to date
      unawaited(context.read<LiveStreamsController>().refresh());
      unawaited(context.read<AuthController>().reloadProfile());
    }
    _wasLocked = locked;

    // "Logout all users" moves this number; a real status (not the empty default)
    // that is newer than the one this device signed in under ends the session.
    final status = _controller.status;
    if (status.serverTime.year > 2000 && status.appSessionVersion != _lastVersion) {
      _lastVersion = status.appSessionVersion;
      unawaited(
        context.read<AuthController>().handleSessionVersion(status.appSessionVersion),
      );
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final status = _controller.status;
    return Stack(
      children: [
        widget.child,
        if (status.showsNotice)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: MaintenanceBanner(controller: _controller),
          ),
        if (_controller.locked)
          Positioned.fill(child: MaintenanceScreen(controller: _controller)),
      ],
    );
  }
}

/// When a live / ID / device ban lands while the user is inside a live (placed
/// from the admin panel; the app hears about it over Realtime), take them out of
/// the room and say why. Nothing happens if they aren't in one — the next time
/// they try to join they get the same message.
class _LiveBanWatcher extends StatefulWidget {
  const _LiveBanWatcher({required this.child});
  final Widget child;

  @override
  State<_LiveBanWatcher> createState() => _LiveBanWatcherState();
}

class _LiveBanWatcherState extends State<_LiveBanWatcher> {
  String? _lastMessage;

  @override
  Widget build(BuildContext context) {
    final message = context.select<AuthController, String?>(
      (auth) => auth.restrictions.liveBlockMessage(),
    );
    if (message != null && message != _lastMessage) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _leaveLive(message));
    }
    _lastMessage = message;
    return widget.child;
  }

  void _leaveLive(String message) {
    if (!mounted) return;
    final session = context.read<ActiveLiveSessionController>();
    if (!session.isActive) return;
    session.end();
    final navContext = rootNavigatorKey.currentContext;
    if (navContext != null) showLiveBlockedDialog(navContext, message);
  }

}

/// Renders whichever live screen is currently active (video/audio
/// broadcast or watch — PK never registers here, see
/// ActiveLiveSessionController's own doc comment). The screen's own
/// build() decides internally whether that's its full UI or just the
/// small floating bubble, exactly as it already did when this was a
/// pushed route — only WHERE it's mounted changed, not that logic.
/// The big-gift / big-game-win strips on Home, above every page and below a full-screen live (which draws its own). Only while signed in and no full-screen live is up.
class _HomeNotices extends StatelessWidget {
  const _HomeNotices();

  @override
  Widget build(BuildContext context) {
    final signedIn = context.watch<AuthController>().status == AuthStatus.authenticated;
    final session = context.watch<ActiveLiveSessionController>();
    final fullScreenLive = session.isActive && !session.isMinimized;
    return HomeNoticeLayer(active: signedIn && !fullScreenLive);
  }
}

class _ActiveLiveSessionOverlay extends StatelessWidget {
  const _ActiveLiveSessionOverlay();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<ActiveLiveSessionController>();
    if (!session.isActive) return const SizedBox.shrink();
    // This overlay sits OUTSIDE MaterialApp's real Navigator — it's a
    // sibling of `child` in the builder above, not a descendant of it
    // (WidgetsApp builds its Navigator separately and only ever hands it
    // down as `child`). Without a Navigator of its own, every showDialog/
    // showModalBottomSheet/Navigator.pop the live screens use internally
    // (end-stream confirm, leave/minimize/follow, gift sheet, seat menu…)
    // fails to find one and silently throws — which is exactly why the
    // close button and back button stopped responding once these screens
    // moved out of the pushed-route Navigator.
    //
    // A plain PageRouteBuilder/ModalRoute was tried first and made things
    // WORSE: ModalRoute wraps its content in _ModalScope (focus trapping,
    // Offstage, an IgnorePointer), and that wrapping hit-tests across the
    // Overlay's FULL bounds regardless of what the route's own content
    // actually paints there — confirmed empirically (see
    // test/minimize_hittest_test.dart), it's what silently absorbed every
    // tap on the rest of the app while a session was minimized, even far
    // from the bubble. _TransparentRoute below is a bare OverlayRoute
    // instead — no _ModalScope — so it still gives showDialog/Navigator.pop
    // a real Navigator to resolve against, but hit-tests only where the
    // live screen's own content (the bubble, or the full screen) actually
    // is, exactly like before this overlay had a Navigator at all.
    return HeroControllerScope.none(
      child: Navigator(
        key: session.navKey,
        observers: [UnfocusOnPush()],
        onGenerateRoute: (_) =>
            _TransparentRoute(builder: (context) => session.buildActive(context)),
      ),
    );
  }
}

/// Drops the keyboard focus whenever something opens over a live (an option sheet, an
/// option page, a dialog). Otherwise the chat box keeps focus after it was used, and
/// when whatever opened over it closes, Flutter hands focus straight back to it — so
/// the keyboard pops up by itself after any option.
class UnfocusOnPush extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) FocusManager.instance.primaryFocus?.unfocus();
  }
}

/// The same for sheets and dialogs opened from ordinary routes (the PK battle screens):
/// only popups, so typing in a form and moving on to another screen is untouched.
class UnfocusOnPopup extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) FocusManager.instance.primaryFocus?.unfocus();
  }
}

/// Hosts content in the Navigator's Overlay without ModalRoute's
/// _ModalScope wrapping — see the doc comment above on why that wrapping
/// can't be used here. Just enough of a Route for showDialog/Navigator.pop
/// to have something to resolve/push against.
class _TransparentRoute extends OverlayRoute<void> {
  _TransparentRoute({required this.builder});
  final WidgetBuilder builder;

  @override
  Iterable<OverlayEntry> createOverlayEntries() {
    // maintainState: a page or sheet opened over the live must not tear the live
    // down (its timer, chat and Agora connection) while it covers it.
    return [OverlayEntry(builder: builder, maintainState: true)];
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final status = context.watch<AuthController>().status;
    final Widget child = switch (status) {
      AuthStatus.unknown => const SplashScreen(),
      AuthStatus.onboarding => const OnboardingScreen(),
      AuthStatus.unauthenticated => const AuthFlow(),
      // Date of birth and country come first (before the permissions prompt and the home screen) for anyone who has not given them yet
      AuthStatus.authenticated => const ProfileCompletionGate(child: PermissionsPromptHost(child: MainShell())),
    };

    final switcher = AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOut,
      child: KeyedSubtree(key: ValueKey(status), child: child),
    );

    // LiveBackGuard: see its doc — without it Android 16's back gesture leaves the live
    if (status != AuthStatus.authenticated || !FeatureFlags.callsEnabled) {
      return LiveBackGuard(child: switcher);
    }
    return LiveBackGuard(
      child: Stack(children: [switcher, const IncomingCallBanner()]),
    );
  }
}

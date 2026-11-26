import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../services/crash_reporting.dart';

/// Keeps a phone that cannot play video effects from crashing over and over on them (owner, 2026-11-16: "users crash when sending a gift ... mostly cheap / EMI phones").
///
/// Play Console showed `VideoPlayer.dispose` freezes ("Input dispatching timed out") on the live build and crashes inside the phones' video / graphics drivers. A phone's
/// video decoders are few and some cheap chips hang when a player is released, and an app that dies there leaves no error the app itself can catch. So the app keeps a small
/// note on the phone:
///  - while a video player (a gift's MP4, an entry effect, a thumbnail) is alive and the app is in front, "a video player is open" is written down;
///  - it is cleared when the player has really been released, and when the app goes to the background (a person who swipes the app away is not a failure);
///  - if the NEXT start finds the note still there, the app died or froze with a video player open: MP4 effects are then switched OFF on this phone for this app build
///    (the gift still sends and its sound and chat line still happen; the effect shows as the gift's picture / emoji instead of a video, and every other kind of effect, SVGA,
///    GIF, WebP, plays as always). A newer app build tries video again, so a real fix is not locked out.
///
/// It only ever turns video OFF. Nothing here can make an effect that plays today stop playing on a phone that has never failed.
class VideoEffectGuard with WidgetsBindingObserver {
  VideoEffectGuard._();

  static final VideoEffectGuard instance = VideoEffectGuard._();

  /// True while the note says a video player is open (kept while the app is in front).
  static const openKey = 'video_effect_guard.open';

  /// The app build on which video was switched off; a different build clears it.
  static const offBuildKey = 'video_effect_guard.off_build';

  bool _off = false;
  int _alive = 0;
  bool _foreground = true;
  bool _started = false;

  /// May this phone play video effects? True until a failure was found (and always true before [init] ran).
  bool get allowed => !_off;

  /// How many video players are alive right now.
  @visibleForTesting
  int get alive => _alive;

  /// Reads last run's note (called once at app start, before the first screen). Never throws.
  Future<void> init({String? build}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final thisBuild = build ?? (await PackageInfo.fromPlatform()).buildNumber;
      var offBuild = prefs.getString(offBuildKey);
      if (prefs.getBool(openKey) ?? false) {
        // the last run ended with a video player open and the app in front: it crashed or froze there
        offBuild = thisBuild;
        await prefs.setString(offBuildKey, thisBuild);
        await prefs.setBool(openKey, false);
        CrashReporting.log('video effects switched off on this phone: the last run ended with a video player open (build $thisBuild)');
      }
      _off = offBuild != null && offBuild == thisBuild;
      if (!_started) {
        _started = true;
        WidgetsBinding.instance.addObserver(this);
      }
    } catch (e) {
      debugPrint('video effect guard init: $e');
    }
  }

  /// A video player is about to be created.
  void begin() {
    _alive++;
    if (_alive == 1) _write(true);
  }

  /// A video player has been released (or never got created).
  void end() {
    if (_alive == 0) return;
    _alive--;
    if (_alive == 0) _write(false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _foreground = false;
        _write(false);
      case AppLifecycleState.resumed:
        _foreground = true;
        if (_alive > 0) _write(true);
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _write(bool open) {
    if (open && !_foreground) return;
    unawaited(_save(open));
  }

  Future<void> _save(bool open) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(openKey, open);
    } catch (e) {
      debugPrint('video effect guard save: $e');
    }
  }

  @visibleForTesting
  void resetForTest() {
    _off = false;
    _alive = 0;
    _foreground = true;
  }
}

/// Releases video players one at a time, off the frame that removed them.
///
/// A gift sheet can hold several video thumbnails; closing it used to release them all in the same breath, and releasing a player blocks the main thread until the phone's
/// decoder lets go (the `VideoPlayer.dispose` freezes). One at a time, each only after the one before finished, keeps a slow release from piling up. [done] runs after each
/// release (or the failure of one) so the guard's "a player is open" note is cleared only when the decoder is really free.
class VideoPlayerDisposer {
  VideoPlayerDisposer._();

  static Future<void> _tail = Future<void>.value();

  /// [wait] false is for a player whose `initialize()` threw: nothing was ever created on the phone for it, video_player's own `dispose()` then waits for a creation that never
  /// finishes (it would only hold the line for the 4 s limit below), so it is just let go and [done] runs at once.
  static void release(VideoPlayerController controller, {VoidCallback? done, bool wait = true}) {
    if (!wait) {
      unawaited(controller.dispose().then<void>((_) {}, onError: (Object e) => debugPrint('video player release: $e')));
      done?.call();
      return;
    }
    _tail = _tail.then((_) async {
      try {
        // a release that never answers must not hold the line for every later one
        await controller.dispose().timeout(const Duration(seconds: 4));
      } catch (e) {
        debugPrint('video player release: $e');
      }
      done?.call();
    });
  }

  /// Completes when every release asked for so far has finished (tests).
  @visibleForTesting
  static Future<void> get idle => _tail;
}

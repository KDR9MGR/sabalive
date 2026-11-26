import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:in_app_update/in_app_update.dart';

import '../config/app_environment.dart';
import '../services/crash_reporting.dart';
import 'remote_config_controller.dart';

/// Google Play's own update check (owner, 2026-11-12: "add a check in the app itself ... every fresh open ... if any, force user to update and do not allow use until the phone's
/// version matches Play", answered "every Play update be forced straight away").
///
/// On every cold start and every return to the foreground the app asks Google Play whether Play has a newer version FOR THIS PHONE. If it does, Google's full-screen update
/// flow ("immediate update") runs over the app. If the person backs out of it, or it fails, the app stays covered by a lock screen with an Update button until Play and the phone agree.
///
/// Why this and not only the server's minimum version (`RemoteConfigController`, the panel's Release Settings): nobody has to type a number after each rollout, and Play decides who
/// can have the update, so a staged rollout only forces the phones Play is already offering it to (the server minimum, set too early, locks out people who cannot update yet).
/// The server minimum stays as the second layer: it still reaches a copy that was not installed from Play, and it is the only thing that can retire builds from before this check existed.
///
/// FAILS OPEN on everything that is not "Play says there is an update": not Android, a staging build, a copy that was not installed from Play (a test APK: Play refuses to answer),
/// a phone without Play services, Play not answering within a few seconds, any error. Being unable to ask must never lock anybody out. The panel switch `play_update_check`
/// (Release Settings, default on) turns the whole thing off for everyone at their next open if it ever misbehaves.
const String kPlayUpdateFlag = 'play_update_check';

/// What Play said, boiled down.
class PlayUpdateInfo {
  const PlayUpdateInfo({required this.available, this.inProgress = false, this.immediateAllowed = true});

  /// Play has a newer version for this phone.
  final bool available;

  /// An update this app started earlier is still being downloaded or installed (Play wants it resumed).
  final bool inProgress;

  /// Play will run the full-screen flow for it (it may refuse, for example when the phone has too little space).
  final bool immediateAllowed;

  bool get needed => available || inProgress;
}

enum PlayUpdateOutcome {
  /// The flow finished. Play restarts the app on the new version, so this phone normally never sees what comes after.
  done,

  /// The person backed out of Google's screen.
  declined,

  /// Something stopped it (no space, no network, Play error).
  failed,
}

/// The door to Google Play. The real one talks to the `in_app_update` plugin; tests pass a fake.
abstract class PlayUpdater {
  /// Asks Play. Throws when Play cannot be asked (not installed from Play, no Play services, timeout).
  Future<PlayUpdateInfo> check();

  /// Runs Google's full-screen update. Needs a [check] made just before it (Google allows one flow per answer).
  Future<PlayUpdateOutcome> runImmediate();
}

class InAppPlayUpdater implements PlayUpdater {
  const InAppPlayUpdater();

  @override
  Future<PlayUpdateInfo> check() async {
    final info = await InAppUpdate.checkForUpdate().timeout(const Duration(seconds: 6));
    return PlayUpdateInfo(
      available: info.updateAvailability == UpdateAvailability.updateAvailable,
      inProgress: info.updateAvailability == UpdateAvailability.developerTriggeredUpdateInProgress,
      immediateAllowed: info.immediateUpdateAllowed,
    );
  }

  @override
  Future<PlayUpdateOutcome> runImmediate() async {
    try {
      return switch (await InAppUpdate.performImmediateUpdate()) {
        AppUpdateResult.success => PlayUpdateOutcome.done,
        AppUpdateResult.userDeniedUpdate => PlayUpdateOutcome.declined,
        AppUpdateResult.inAppUpdateFailed => PlayUpdateOutcome.failed,
      };
    } catch (_) {
      return PlayUpdateOutcome.failed;
    }
  }
}

enum PlayUpdateState {
  /// Nothing to do (up to date, or Play could not be asked): the app is usable.
  idle,

  /// Google's update screen is up (or about to be). The app is covered.
  updating,

  /// Play has an update and the person has not taken it: the app stays covered by the lock screen.
  blocked,
}

class PlayUpdateController extends ChangeNotifier with WidgetsBindingObserver {
  PlayUpdateController({
    PlayUpdater? updater,
    RemoteConfigController? config,
    bool? isAndroid,
    bool? stagingBuild,
    this.minGap = const Duration(seconds: 30),
    DateTime Function()? clock,
  })  : _updater = updater ?? const InAppPlayUpdater(),
        _config = config ?? RemoteConfigController.instance,
        _isAndroid = isAndroid ?? _platformIsAndroid(),
        _staging = stagingBuild ?? AppEnvironment.isStaging,
        _clock = clock ?? DateTime.now;

  static final PlayUpdateController instance = PlayUpdateController();

  final PlayUpdater _updater;
  final RemoteConfigController _config;
  final bool _isAndroid;
  final bool _staging;
  final DateTime Function() _clock;

  /// While the app is not locked, a return to the foreground asks Play again only when the last answer is older than this (a permission box or a share sheet also "resumes" the app).
  final Duration minGap;

  PlayUpdateState _state = PlayUpdateState.idle;
  bool _busy = false;
  bool _started = false;
  bool _storeFallback = false;
  DateTime? _lastAsked;

  PlayUpdateState get state => _state;

  /// The app is covered (Google's screen is up, or the lock screen is showing).
  bool get locked => _state != PlayUpdateState.idle;

  /// True while Google's own screen is the one in front.
  bool get updating => _state == PlayUpdateState.updating;

  /// The in-app flow cannot be used right now (Play refuses it, or it just failed): the lock screen's button opens the Play listing instead.
  bool get storeFallback => _storeFallback;

  /// Whether this build should ask Play at all.
  bool get wanted => _isAndroid && !_staging && _config.flag(kPlayUpdateFlag, defaultValue: true);

  /// The first ask, and from then on every return to the foreground. Call once, after the server switches were read (or gave up).
  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _config.addListener(_onConfigChanged);
    await check(run: true);
  }

  /// Asks Play. With [run] true an available update starts Google's flow at once; with [run] false it only decides whether the app is covered (used after the person came back
  /// from the lock screen, so a cancelled flow is not restarted by itself over and over).
  Future<void> check({required bool run}) async {
    if (_busy) return;
    _busy = true;
    try {
      if (!wanted) {
        _set(PlayUpdateState.idle);
        return;
      }
      _lastAsked = _clock();
      PlayUpdateInfo info;
      try {
        info = await _updater.check();
      } catch (_) {
        _set(PlayUpdateState.idle); // cannot ask Play (a test APK, no Play services, no answer): never lock anybody out
        return;
      }
      if (!info.needed) {
        _storeFallback = false;
        _set(PlayUpdateState.idle);
        return;
      }
      CrashReporting.log('play update: available (run=$run, immediateAllowed=${info.immediateAllowed})');
      if (!info.immediateAllowed) {
        _storeFallback = true; // Play will not run its own screen: send them to the listing
        _set(PlayUpdateState.blocked);
        return;
      }
      if (!run) {
        _set(PlayUpdateState.blocked);
        return;
      }
      _storeFallback = false;
      _set(PlayUpdateState.updating);
      final outcome = await _updater.runImmediate();
      CrashReporting.log('play update: flow ended $outcome');
      switch (outcome) {
        case PlayUpdateOutcome.done:
          break; // Play restarts the app on the new version; until then the cover stays
        case PlayUpdateOutcome.declined:
          _set(PlayUpdateState.blocked);
        case PlayUpdateOutcome.failed:
          _storeFallback = true;
          _set(PlayUpdateState.blocked);
      }
    } finally {
      _busy = false;
    }
  }

  /// The lock screen's Update button (when [storeFallback] is false): ask Play again and run its screen again.
  Future<void> retry() => check(run: true);

  /// The person came back from the Play listing (opened by the lock screen's button): find out whether they updated.
  Future<void> recheck() => check(run: false);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_started || _busy) return;
    final last = _lastAsked;
    final recent = last != null && _clock().difference(last) < minGap;
    if (_state == PlayUpdateState.idle) {
      // not locked: a full ask (and the flow) unless one was made a moment ago
      if (!recent) unawaited(check(run: true));
    } else {
      // locked: see whether they updated meanwhile (the Play listing, Play's own screen); never restart the flow by itself
      unawaited(check(run: false));
    }
  }

  /// The panel's switch went off while the lock was up: let the person in.
  void _onConfigChanged() {
    if (locked && !wanted && !_busy) _set(PlayUpdateState.idle);
  }

  void _set(PlayUpdateState next) {
    if (_state == next) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_started) {
      WidgetsBinding.instance.removeObserver(this);
      _config.removeListener(_onConfigChanged);
    }
    super.dispose();
  }

  static bool _platformIsAndroid() {
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/crash_reporting.dart';

/// Lets a phone teach the app that gift effects are too heavy for it (owner, 2026-11-18: "optimize for budget phones").
///
/// Same idea as `VideoEffectGuard`, for ANY gift effect: while a gift sheet is open or a gift effect is playing and the app is in front, "an effect is open" is written down on the
/// phone; it is cleared when the effect / sheet is gone and when the app goes to the background (a person who swipes the app away is not a failure). If the NEXT start finds the
/// note still there, the app died or froze while a gift effect was on screen: the phone is then run in LIGHT mode (see `DevicePerformance`) for this app build. A newer build asks
/// again. It only ever turns things DOWN.
class EffectCrashNote with WidgetsBindingObserver {
  EffectCrashNote._();

  static final EffectCrashNote instance = EffectCrashNote._();

  static const openKey = 'effect_crash_note.open';
  static const lightBuildKey = 'effect_crash_note.light_build';

  bool _struggling = false;
  int _alive = 0;
  bool _foreground = true;
  bool _started = false;

  /// Did the last run on this build end with an effect on screen? (False before [init] ran.)
  bool get struggling => _struggling;

  @visibleForTesting
  int get alive => _alive;

  /// Reads last run's note (once, at app start). Never throws.
  Future<void> init({String? build}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final thisBuild = build ?? (await PackageInfo.fromPlatform()).buildNumber;
      var lightBuild = prefs.getString(lightBuildKey);
      if (prefs.getBool(openKey) ?? false) {
        lightBuild = thisBuild;
        await prefs.setString(lightBuildKey, thisBuild);
        await prefs.setBool(openKey, false);
        CrashReporting.log('light mode switched on for this phone: the last run ended with a gift effect on screen (build $thisBuild)');
      }
      _struggling = lightBuild != null && lightBuild == thisBuild;
      if (!_started) {
        _started = true;
        WidgetsBinding.instance.addObserver(this);
      }
    } catch (e) {
      debugPrint('effect crash note init: $e');
    }
  }

  /// A gift sheet opened or a gift effect started.
  void begin() {
    _alive++;
    if (_alive == 1) _write(true);
  }

  /// It closed / ended.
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
      debugPrint('effect crash note save: $e');
    }
  }

  @visibleForTesting
  void resetForTest() {
    _struggling = false;
    _alive = 0;
    _foreground = true;
  }
}

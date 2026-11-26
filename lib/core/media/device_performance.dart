import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/crash_reporting.dart';
import 'effect_crash_note.dart';

/// Light mode for budget phones (owner, 2026-11-18: "can we optimize it for budget phone processor and 6 GB RAM"; the gift crashes were graphics-driver aborts and freezes on cheap
/// phones, see CLAUDE.md "Gift crashes on cheap phones").
///
/// What the facts of a phone say ([DeviceFacts]) and what the person chose ([PerformanceChoice]) decide ONE thing: [DevicePerformance.light]. In light mode the app asks the phone for
/// less: smaller memory caches, no background decoding of gift animations, at most 2 gift effects waiting, an animation that would need more than [kLightMaxDecodedSvgaBytes] of
/// memory once decoded is shown as the gift's picture instead, still golden seats, and a host's camera at 540 x 960 / 20 fps. Nothing here changes what a gift costs or does, and
/// on a phone that is not in light mode every value is exactly what the app always used.
///
/// Light mode is on when: the person picked "Lighter", or (on Automatic) the phone looks like a budget phone ([looksBudget]) or its last run ended with a gift effect on screen
/// ([EffectCrashNote]). "Full quality" always turns it off.
enum PerformanceChoice { auto, light, full }

/// What the phone is, as Android reports it. A zero or empty field means "not known".
@immutable
class DeviceFacts {
  const DeviceFacts({
    this.totalRamMb = 0,
    this.memoryClassMb = 0,
    this.isLowRam = false,
    this.sdk = 0,
    this.hardware = '',
    this.manufacturer = '',
    this.model = '',
  });

  factory DeviceFacts.fromMap(Map<dynamic, dynamic> m) => DeviceFacts(
        totalRamMb: _int(m['totalRamMb']),
        memoryClassMb: _int(m['memoryClassMb']),
        isLowRam: m['isLowRam'] == true,
        sdk: _int(m['sdk']),
        hardware: '${m['hardware'] ?? ''}'.toLowerCase(),
        manufacturer: '${m['manufacturer'] ?? ''}',
        model: '${m['model'] ?? ''}',
      );

  static int _int(Object? v) => v is num ? v.toInt() : 0;

  /// The RAM Android shows the app (a phone sold as "6 GB" reports about 5.5 to 5.9 GB here, an "8 GB" one about 7.3 to 7.7 GB).
  final int totalRamMb;

  /// How much the app's own heap may grow (`ActivityManager.getMemoryClass`): 128 to 192 on weak phones.
  final int memoryClassMb;
  final bool isLowRam;
  final int sdk;

  /// `Build.HARDWARE` in lower case: `mt6769z` (MediaTek Helio G85), `qcom`, `ums9230` (Unisoc) ...
  final String hardware;
  final String manufacturer;
  final String model;

  @override
  String toString() => '$manufacturer $model, ${totalRamMb}MB RAM, heap ${memoryClassMb}MB, $hardware, Android sdk $sdk${isLowRam ? ', low-ram' : ''}';
}

/// Up to this much RAM (as Android reports it) is a budget phone: it covers 4 GB and 6 GB phones and leaves 8 GB phones alone.
const int kBudgetRamMb = 6700;

/// MediaTek Helio A / P / G chips (`mt65xx` to `mt67xx`: the ones the Mali / PowerVR driver crashes came from) and Unisoc chips; the Dimensity line (`mt68xx` and up) is not in it.
final RegExp _weakChip = RegExp(r'^(mt6[5-7]\d\d|ums|sc\d{4}|unisoc|spreadtrum)');

/// Is this phone a budget phone? Little memory, Android's own low-RAM flag, a small app heap, or a weak chip with at most 8 GB. An unknown phone is NOT (a failed read never
/// takes quality away).
bool looksBudget(DeviceFacts f) {
  if (f.totalRamMb <= 0 && !f.isLowRam) return false;
  if (f.isLowRam) return true;
  if (f.totalRamMb > 0 && f.totalRamMb <= kBudgetRamMb) return true;
  if (f.memoryClassMb > 0 && f.memoryClassMb <= 192) return true;
  return f.totalRamMb > 0 && f.totalRamMb <= 8700 && _weakChip.hasMatch(f.hardware);
}

/// In light mode a gift animation that would need more than this once decoded is not decoded at all (the biggest live gifts need 120 to 190 MB; the next ones down 50 to 76 MB).
const int kLightMaxDecodedSvgaBytes = 96 * 1024 * 1024;

/// The camera a host publishes (width, height, frames a second).
typedef HostVideo = ({int width, int height, int fps});

typedef DeviceFactsLoader = Future<DeviceFacts> Function();

class DevicePerformance extends ChangeNotifier {
  DevicePerformance({DeviceFactsLoader? factsLoader}) : _loadFacts = factsLoader ?? _facts;

  /// The one the app shares.
  static final DevicePerformance instance = DevicePerformance();

  static const choiceKey = 'performance.choice';
  static const _channel = MethodChannel('com.sabalive.in/device_facts');

  final DeviceFactsLoader _loadFacts;
  DeviceFacts _facts0 = const DeviceFacts();
  PerformanceChoice _choice = PerformanceChoice.auto;
  bool _struggling = false;

  DeviceFacts get facts => _facts0;
  PerformanceChoice get choice => _choice;

  /// Does this phone look like a budget phone?
  bool get budgetDetected => looksBudget(_facts0);

  /// Is light mode on? (Before [init] ran it is off.)
  bool get light => switch (_choice) {
        PerformanceChoice.light => true,
        PerformanceChoice.full => false,
        PerformanceChoice.auto => budgetDetected || _struggling,
      };

  /// Why (a line for the crash report and the settings screen).
  String get reason => switch (_choice) {
        PerformanceChoice.light => 'chosen by the person',
        PerformanceChoice.full => 'full quality chosen by the person',
        PerformanceChoice.auto => budgetDetected
            ? 'budget phone ($_facts0)'
            : _struggling
                ? 'the last run ended with a gift effect on screen'
                : 'not a budget phone ($_facts0)',
      };

  // --- what light mode changes ---------------------------------------------------------------------------------------------------------------

  /// Decoded gift animations kept in memory.
  int get giftMovieCacheBytes => light ? 32 * 1024 * 1024 : 64 * 1024 * 1024;
  int get giftMovieCapacity => light ? 12 : 48;

  /// Flutter's picture cache (its default is 100 MB).
  int get imageCacheBytes => light ? 48 * 1024 * 1024 : 100 * 1024 * 1024;

  /// Gift effects waiting for their turn (the oldest is dropped beyond this).
  int get maxQueuedEffects => light ? 2 : 6;

  /// The most decoded memory a gift animation may need, or null for no limit (standard phones).
  int? get maxDecodedSvgaBytes => light ? kLightMaxDecodedSvgaBytes : null;

  /// Decode the first gift animations quietly after sign-in so the gift sheet opens fast (a burst of work that light mode skips).
  bool get prewarmGiftAnimations => !light;

  /// Looping decorations (the golden seats): off in light mode, they show one still frame.
  bool get loopingDecorations => !light;

  /// The camera a host publishes on MS cloud and Agora.
  HostVideo get hostVideo => light ? (width: 540, height: 960, fps: 20) : (width: 720, height: 1280, fps: 24);

  // --- start and change ----------------------------------------------------------------------------------------------------------------------

  /// Reads the phone's facts and the person's choice (once, at app start). Never throws; on any failure the phone is treated as a standard one.
  Future<void> init({EffectCrashNote? note}) async {
    try {
      _facts0 = await _loadFacts();
    } catch (e) {
      debugPrint('device facts: $e');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _choice = PerformanceChoice.values.asNameMap()[prefs.getString(choiceKey)] ?? PerformanceChoice.auto;
    } catch (_) {}
    _struggling = (note ?? EffectCrashNote.instance).struggling;
    CrashReporting.log('performance: ${light ? 'LIGHT' : 'standard'} (${_choice.name}; $reason)');
    notifyListeners();
  }

  /// The person's choice in Settings. Remembered on this phone.
  Future<void> setChoice(PerformanceChoice choice) async {
    if (choice == _choice) return;
    _choice = choice;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(choiceKey, choice.name);
    } catch (_) {}
    CrashReporting.log('performance: ${light ? 'LIGHT' : 'standard'} (${_choice.name}; $reason)');
    notifyListeners();
  }

  static Future<DeviceFacts> _facts() async {
    if (kIsWeb || !Platform.isAndroid) return const DeviceFacts();
    final m = await _channel.invokeMapMethod<dynamic, dynamic>('facts');
    return m == null ? const DeviceFacts() : DeviceFacts.fromMap(m);
  }

  @visibleForTesting
  void setForTest({DeviceFacts? facts, PerformanceChoice? choice, bool? struggling}) {
    if (facts != null) _facts0 = facts;
    if (choice != null) _choice = choice;
    if (struggling != null) _struggling = struggling;
    notifyListeners();
  }
}

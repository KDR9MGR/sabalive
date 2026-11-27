import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart';

import '../core/media/device_performance.dart';
import 'ar_filters.dart';
import 'beauty_looks.dart';

/// The four beauty levels of the host's Beauty panel, each 0..1 (the same sliders Agora's own filter has), whether the filter is on, the chosen LOOK
/// (see [BeautyLook]) with its strength, and the chosen AR face filter (see lib/services/ar_filters.dart). The four levels are what the sliders show: choosing a look
/// fills them in, the host may then move them by hand. The AR filter works whether or not Beauty is on.
class BeautyParams {
  const BeautyParams({
    this.enabled = false,
    this.smooth = 0.5,
    this.whiten = 0.3,
    this.redness = 0.1,
    this.sharpness = 0.1,
    this.look,
    this.strength = kDefaultLookStrength,
    this.arFilter,
  });

  final bool enabled;
  final double smooth;
  final double whiten;
  final double redness;
  final double sharpness;

  /// The look whose colour stage is applied, or null for none (the four levels only).
  final BeautyLook? look;

  /// How much of the look's colour stage is applied, 0..1 (0 = the picture untouched).
  final double strength;

  /// The id of the AR face filter on the host's face (hearts, a crown, a halo ...), or null.
  final String? arFilter;

  /// True when the phone's filter has anything to do: Beauty is on or an AR filter is chosen.
  bool get wantsFilter => enabled || arFilter != null;

  static const off = BeautyParams();

  static double _unit(double v) => v.isNaN ? 0 : v.clamp(0.0, 1.0).toDouble();

  /// The same levels with every value held inside 0..1.
  BeautyParams get clamped => BeautyParams(
        enabled: enabled,
        smooth: _unit(smooth),
        whiten: _unit(whiten),
        redness: _unit(redness),
        sharpness: _unit(sharpness),
        look: look,
        strength: _unit(strength),
        arFilter: arFilter,
      );

  /// The colour stage the phone applies: the look's, scaled by the strength; nothing while the filter is off or no look is chosen.
  /// [withGlow] false leaves out the bloom (the dearest part of the shader) for a budget phone.
  BeautyGrade grade({bool withGlow = true}) {
    final chosen = look;
    if (!enabled || chosen == null) return BeautyGrade.none;
    return chosen.grade.scaled(strength, withGlow: withGlow);
  }

  @override
  bool operator ==(Object other) =>
      other is BeautyParams &&
      other.enabled == enabled &&
      other.smooth == smooth &&
      other.whiten == whiten &&
      other.redness == redness &&
      other.sharpness == sharpness &&
      other.look?.id == look?.id &&
      other.strength == strength &&
      other.arFilter == arFilter;

  @override
  int get hashCode => Object.hash(enabled, smooth, whiten, redness, sharpness, look?.id, strength, arFilter);
}

/// The beauty filter for a live on MS cloud (LiveKit), Android only: Agora's filter does not exist there, so the phone's own code (android/app/src/main/kotlin/com/sabalive/in/beauty)
/// smooths and brightens each camera frame on the GPU before it is sent. This class is the thin bridge to it.
///
/// Everything fails open: on an iPhone, on a phone whose video library is not up, or on any error, the answers are `false` and the live simply goes out without the filter.
class BeautyFilter {
  BeautyFilter({
    @visibleForTesting MethodChannel? channel,
    @visibleForTesting bool? isAndroid,
    @visibleForTesting bool Function()? budgetPhone,
  })  : _channel = channel ?? const MethodChannel('com.sabalive.in/beauty'),
        _isAndroid = isAndroid ?? Platform.isAndroid,
        _budgetPhone = budgetPhone ?? (() => DevicePerformance.instance.light);

  final MethodChannel _channel;
  final bool _isAndroid;

  /// True on a budget phone (light mode): the looks' bloom is left out there.
  final bool Function() _budgetPhone;

  /// Only Android has the filter (an iPhone's MS cloud lives show "not available in this live yet").
  bool get supported => _isAndroid;

  /// True when the filter can be used on this phone right now.
  Future<bool> available() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } catch (e) {
      debugPrint('beauty available: $e');
      return false;
    }
  }

  /// Puts the filter on the local camera track [trackId] (the video library's track id). True when it is on. A new camera track (a camera switch) needs a new attach.
  Future<bool> attach(String trackId) async {
    if (!_isAndroid || trackId.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('attach', {'trackId': trackId}) ?? false;
    } catch (e) {
      debugPrint('beauty attach: $e');
      return false;
    }
  }

  /// Sends the levels and the look's colour stage. False when the filter is not there, or switched itself off after repeated failures.
  Future<bool> setParams(BeautyParams params) async {
    if (!_isAndroid) return false;
    final p = params.clamped;
    final budget = _budgetPhone();
    try {
      return await _channel.invokeMethod<bool>('set', {
            'on': p.enabled,
            'smooth': p.smooth,
            'whiten': p.whiten,
            'redness': p.redness,
            'sharpness': p.sharpness,
            'grade': p.grade(withGlow: !budget).toMap(),
            'ar': p.arFilter,
            'light': budget,
          }) ??
          false;
    } catch (e) {
      debugPrint('beauty set: $e');
      return false;
    }
  }

  /// The AR face filters' state as the phone reports it: off, loading (the face finder is starting), searching (no face in view), tracking, or failed.
  Future<ArState> arStatus() async {
    if (!_isAndroid) return ArState.off;
    try {
      return arStateOf(await _channel.invokeMethod<String>('arStatus'));
    } catch (e) {
      debugPrint('beauty arStatus: $e');
      return ArState.off;
    }
  }

  /// Takes the filter off the camera and frees it.
  Future<void> detach() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('detach');
    } catch (e) {
      debugPrint('beauty detach: $e');
    }
  }
}

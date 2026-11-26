import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart';

/// The four beauty levels of the host's Beauty panel, each 0..1 (the same sliders Agora's own filter has), and whether the filter is on.
class BeautyParams {
  const BeautyParams({this.enabled = false, this.smooth = 0.5, this.whiten = 0.3, this.redness = 0.1, this.sharpness = 0.1});

  final bool enabled;
  final double smooth;
  final double whiten;
  final double redness;
  final double sharpness;

  static const off = BeautyParams();

  static double _unit(double v) => v.isNaN ? 0 : v.clamp(0.0, 1.0).toDouble();

  /// The same levels with every value held inside 0..1.
  BeautyParams get clamped =>
      BeautyParams(enabled: enabled, smooth: _unit(smooth), whiten: _unit(whiten), redness: _unit(redness), sharpness: _unit(sharpness));

  @override
  bool operator ==(Object other) =>
      other is BeautyParams &&
      other.enabled == enabled &&
      other.smooth == smooth &&
      other.whiten == whiten &&
      other.redness == redness &&
      other.sharpness == sharpness;

  @override
  int get hashCode => Object.hash(enabled, smooth, whiten, redness, sharpness);
}

/// The beauty filter for a live on MS cloud (LiveKit), Android only: Agora's filter does not exist there, so the phone's own code (android/app/src/main/kotlin/com/sabalive/in/beauty)
/// smooths and brightens each camera frame on the GPU before it is sent. This class is the thin bridge to it.
///
/// Everything fails open: on an iPhone, on a phone whose video library is not up, or on any error, the answers are `false` and the live simply goes out without the filter.
class BeautyFilter {
  BeautyFilter({@visibleForTesting MethodChannel? channel, @visibleForTesting bool? isAndroid})
      : _channel = channel ?? const MethodChannel('com.sabalive.in/beauty'),
        _isAndroid = isAndroid ?? Platform.isAndroid;

  final MethodChannel _channel;
  final bool _isAndroid;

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

  /// Sends the levels. False when the filter is not there, or switched itself off after repeated failures.
  Future<bool> setParams(BeautyParams params) async {
    if (!_isAndroid) return false;
    final p = params.clamped;
    try {
      return await _channel.invokeMethod<bool>('set', {
            'on': p.enabled,
            'smooth': p.smooth,
            'whiten': p.whiten,
            'redness': p.redness,
            'sharpness': p.sharpness,
          }) ??
          false;
    } catch (e) {
      debugPrint('beauty set: $e');
      return false;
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

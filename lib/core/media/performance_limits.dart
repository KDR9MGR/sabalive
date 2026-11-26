import 'package:flutter/widgets.dart';

import '../../services/crash_reporting.dart';
import 'device_performance.dart';
import 'effect_crash_note.dart';
import 'gift_movie_cache.dart';

/// Puts the memory limits of the phone's mode in place (call at start, and again whenever the mode changes).
void applyPerformanceLimits({DevicePerformance? performance, GiftMovieCache? movies, ImageCache? images}) {
  final p = performance ?? DevicePerformance.instance;
  (movies ?? GiftMovieCache.instance).configure(capacity: p.giftMovieCapacity, maxBytes: p.giftMovieCacheBytes);
  final cache = images ?? PaintingBinding.instance.imageCache;
  cache.maximumSizeBytes = p.imageCacheBytes;
  // a smaller picture cache must give back what it holds above the new limit now, not at the next picture
  if (cache.currentSizeBytes > cache.maximumSizeBytes) cache.clear();
}

/// Everything light mode needs at app start: the note about the last run, the phone's facts and the person's choice, then the limits, and the guard that gives memory back
/// when Android asks for it. Safe to call once, before the first screen.
Future<void> startPerformance() async {
  await EffectCrashNote.instance.init();
  await DevicePerformance.instance.init();
  applyPerformanceLimits();
  DevicePerformance.instance.addListener(applyPerformanceLimits);
  MemoryPressureGuard.instance.start();
}

/// Gives memory back when Android says the phone is short of it (`onTrimMemory` / `onLowMemory` reach Flutter as `didHaveMemoryPressure`): the decoded gift animations and the
/// picture cache are only a speed-up and are read again when needed. Without this the app held on to all of it while the system looked for something to kill.
class MemoryPressureGuard with WidgetsBindingObserver {
  MemoryPressureGuard._();
  static final MemoryPressureGuard instance = MemoryPressureGuard._();

  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didHaveMemoryPressure() => release();

  /// Drops the caches (also what the guard does on a memory warning).
  void release({GiftMovieCache? movies, ImageCache? images}) {
    try {
      final held = (movies ?? GiftMovieCache.instance);
      final mb = (held.bytes / 1048576).round();
      held.clear();
      final cache = images ?? PaintingBinding.instance.imageCache;
      cache.clear();
      cache.clearLiveImages();
      CrashReporting.log('memory pressure: gift animations ($mb MB) and pictures released');
    } catch (_) {}
  }
}

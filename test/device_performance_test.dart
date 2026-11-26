import 'dart:io' show zlib;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svga/flutter_svga.dart' show MovieEntity;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sabalive/core/media/device_performance.dart';
import 'package:sabalive/core/media/effect_crash_note.dart';
import 'package:sabalive/core/media/gift_movie_cache.dart';
import 'package:sabalive/core/media/performance_limits.dart';
import 'package:sabalive/core/media/svga_cost.dart';
import 'package:sabalive/features/live/widgets/room_effect.dart';

/// Light mode for budget phones (owner, 2026-11-18): which phones count as budget, what the person's choice and a crashed last run do, what changes in light mode, how big a gift
/// animation is once decoded (measured from the file), the cache that refuses a heavy one, the note that teaches the app, and the memory given back under pressure.
Uint8List _png(int w, int h) {
  final b = ByteData(33);
  const sig = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  for (var i = 0; i < 8; i++) {
    b.setUint8(i, sig[i]);
  }
  b.setUint32(8, 13);
  for (var i = 0; i < 4; i++) {
    b.setUint8(12 + i, 'IHDR'.codeUnitAt(i));
  }
  b.setUint32(16, w);
  b.setUint32(20, h);
  return b.buffer.asUint8List();
}

// minimal protobuf writing: a varint, a length-delimited field
List<int> _varint(int v) {
  final out = <int>[];
  while (v > 0x7f) {
    out.add((v & 0x7f) | 0x80);
    v >>= 7;
  }
  out.add(v);
  return out;
}

List<int> _field(int number, List<int> bytes) => [..._varint((number << 3) | 2), ..._varint(bytes.length), ...bytes];

/// An SVGA 2.0 file (zlib-compressed protobuf) holding these pictures in its `images` map.
Uint8List _svga(List<Uint8List> pictures, {int version = 1}) {
  final msg = <int>[..._varint(8), ..._varint(version)]; // field 1 = version (a varint), as the real files have
  msg
    ..clear()
    ..addAll([0x0a, 0x03, 0x32, 0x2e, 0x30]); // field 1: "2.0"
  for (var i = 0; i < pictures.length; i++) {
    final entry = [..._field(1, 'img_$i'.codeUnits), ..._field(2, pictures[i])];
    msg.addAll(_field(3, entry));
  }
  return Uint8List.fromList(zlib.encode(msg));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('which phones are budget phones', () {
    test('4 GB and 6 GB phones are (Android shows a "6 GB" phone as about 5.7 GB), 8 GB and 12 GB phones are not', () {
      expect(looksBudget(const DeviceFacts(totalRamMb: 3700, memoryClassMb: 256)), isTrue);
      expect(looksBudget(const DeviceFacts(totalRamMb: 5700, memoryClassMb: 256, hardware: 'qcom')), isTrue, reason: 'the owner\'s case: 6 GB');
      expect(looksBudget(const DeviceFacts(totalRamMb: 7500, memoryClassMb: 384, hardware: 'qcom')), isFalse);
      expect(looksBudget(const DeviceFacts(totalRamMb: 11500, memoryClassMb: 512, hardware: 'qcom')), isFalse);
    });

    test('Android\'s own low-RAM flag and a small app heap count whatever the RAM says', () {
      expect(looksBudget(const DeviceFacts(totalRamMb: 7600, isLowRam: true)), isTrue);
      expect(looksBudget(const DeviceFacts(totalRamMb: 7600, memoryClassMb: 192)), isTrue);
      expect(looksBudget(const DeviceFacts(totalRamMb: 7600, memoryClassMb: 256)), isFalse);
    });

    test('a weak MediaTek Helio or Unisoc chip counts up to 8 GB; a Dimensity chip or a big-RAM phone does not', () {
      expect(looksBudget(const DeviceFacts(totalRamMb: 7500, hardware: 'mt6769z')), isTrue, reason: 'Helio G85');
      expect(looksBudget(const DeviceFacts(totalRamMb: 7500, hardware: 'mt6789')), isTrue, reason: 'Helio G99');
      expect(looksBudget(const DeviceFacts(totalRamMb: 7500, hardware: 'ums9230')), isTrue, reason: 'Unisoc');
      expect(looksBudget(const DeviceFacts(totalRamMb: 7500, hardware: 'mt6877')), isFalse, reason: 'Dimensity 900 is not a Helio');
      expect(looksBudget(const DeviceFacts(totalRamMb: 11500, hardware: 'mt6769z')), isFalse);
    });

    test('a phone nobody could read is NOT a budget phone (a failed read never takes quality away)', () {
      expect(looksBudget(const DeviceFacts()), isFalse);
    });

    test('the facts arrive from the phone as a map', () {
      final f = DeviceFacts.fromMap({'totalRamMb': 5700, 'memoryClassMb': 256, 'isLowRam': false, 'sdk': 33, 'hardware': 'MT6769Z', 'manufacturer': 'Xiaomi', 'model': '2209116AG'});
      expect(f.totalRamMb, 5700);
      expect(f.hardware, 'mt6769z');
      expect(looksBudget(f), isTrue);
    });
  });

  group('DevicePerformance', () {
    DevicePerformance fresh({DeviceFacts facts = const DeviceFacts(), PerformanceChoice choice = PerformanceChoice.auto, bool struggling = false}) {
      final p = DevicePerformance(factsLoader: () async => facts);
      p.setForTest(facts: facts, choice: choice, struggling: struggling);
      return p;
    }

    const budget = DeviceFacts(totalRamMb: 5700, memoryClassMb: 256);
    const strong = DeviceFacts(totalRamMb: 11500, memoryClassMb: 512, hardware: 'qcom');

    test('Automatic: light on a budget phone, standard on a strong one, light after a run that ended with an effect on screen', () {
      expect(fresh(facts: budget).light, isTrue);
      expect(fresh(facts: strong).light, isFalse);
      expect(fresh(facts: strong, struggling: true).light, isTrue);
    });

    test('the person\'s choice wins: Lighter is always light, Full quality never is, even after a crash', () {
      expect(fresh(facts: strong, choice: PerformanceChoice.light).light, isTrue);
      expect(fresh(facts: budget, choice: PerformanceChoice.full).light, isFalse);
      expect(fresh(facts: budget, choice: PerformanceChoice.full, struggling: true).light, isFalse);
    });

    test('standard mode is exactly what the app always used', () {
      final p = fresh(facts: strong);
      expect(p.giftMovieCacheBytes, 64 * 1024 * 1024);
      expect(p.giftMovieCapacity, 48);
      expect(p.imageCacheBytes, 100 * 1024 * 1024);
      expect(p.maxQueuedEffects, 6);
      expect(p.maxDecodedSvgaBytes, isNull);
      expect(p.prewarmGiftAnimations, isTrue);
      expect(p.loopingDecorations, isTrue);
      expect(p.hostVideo, (width: 720, height: 1280, fps: 24));
    });

    test('light mode asks the phone for less everywhere', () {
      final p = fresh(facts: budget);
      expect(p.giftMovieCacheBytes, lessThan(64 * 1024 * 1024));
      expect(p.giftMovieCapacity, lessThan(48));
      expect(p.imageCacheBytes, lessThan(100 * 1024 * 1024));
      expect(p.maxQueuedEffects, 2);
      expect(p.maxDecodedSvgaBytes, kLightMaxDecodedSvgaBytes);
      expect(p.prewarmGiftAnimations, isFalse);
      expect(p.loopingDecorations, isFalse);
      expect(p.hostVideo, (width: 540, height: 960, fps: 20));
    });

    test('init reads the phone and the saved choice; a failing read leaves a standard phone; the choice is kept', () async {
      SharedPreferences.setMockInitialValues({DevicePerformance.choiceKey: 'light'});
      final p = DevicePerformance(factsLoader: () async => strong);
      await p.init(note: EffectCrashNote.instance);
      expect(p.choice, PerformanceChoice.light);
      expect(p.light, isTrue);

      SharedPreferences.setMockInitialValues({});
      final failing = DevicePerformance(factsLoader: () async => throw StateError('no channel'));
      await failing.init(note: EffectCrashNote.instance);
      expect(failing.light, isFalse);
      expect(failing.choice, PerformanceChoice.auto);

      await failing.setChoice(PerformanceChoice.full);
      expect((await SharedPreferences.getInstance()).getString(DevicePerformance.choiceKey), 'full');
    });

    test('the reason line says why (for the crash report)', () {
      expect(fresh(facts: budget).reason, contains('budget'));
      expect(fresh(facts: strong).reason, contains('not a budget'));
      expect(fresh(facts: strong, struggling: true).reason, contains('gift effect on screen'));
      expect(fresh(choice: PerformanceChoice.light).reason, contains('chosen'));
    });
  });

  group('the decoded size of an SVGA file, read from its pictures', () {
    test('it adds up width x height x 4 over the pictures (PNG)', () {
      final file = _svga([_png(100, 200), _png(50, 50)]);
      expect(estimateSvgaDecodedBytes(file), (100 * 200 + 50 * 50) * 4);
    });

    test('a file with no pictures, a zip, garbage and an empty list all read as "could not tell" (0), never an error', () {
      expect(estimateSvgaDecodedBytes(_svga([])), 0);
      expect(estimateSvgaDecodedBytes([0x50, 0x4b, 3, 4, 0, 0]), 0);
      expect(estimateSvgaDecodedBytes([1, 2, 3, 4, 5, 6, 7, 8]), 0);
      expect(estimateSvgaDecodedBytes(const []), 0);
    });

    test('pictureSize reads PNG, JPEG and WebP headers, and is null for anything else', () {
      expect(pictureSize(_png(640, 480)), (640, 480));
      // JPEG: SOI, then a SOF0 segment (marker, length, precision, height, width)
      final jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xc0, 0x00, 0x11, 0x08, 0x01, 0xe0, 0x02, 0x80, 0x03, 0, 0, 0, 0, 0, 0, 0, 0]);
      expect(pictureSize(jpeg), (640, 480));
      // WebP VP8X: canvas width - 1 and height - 1 in 24 bits at 24 and 27
      final vp8x = Uint8List(30)
        ..setAll(0, 'RIFF'.codeUnits)
        ..setAll(8, 'WEBP'.codeUnits)
        ..setAll(12, 'VP8X'.codeUnits)
        ..setAll(24, [0x7f, 0x02, 0x00, 0xdf, 0x01, 0x00]);
      expect(pictureSize(vp8x), (640, 480));
      // WebP lossless: signature 0x2f then 14 bits of width - 1 and 14 bits of height - 1
      final vp8l = Uint8List(30)
        ..setAll(0, 'RIFF'.codeUnits)
        ..setAll(8, 'WEBP'.codeUnits)
        ..setAll(12, 'VP8L'.codeUnits);
      vp8l[20] = 0x2f;
      const bits = (639) | (479 << 14);
      vp8l[21] = bits & 0xff;
      vp8l[22] = (bits >> 8) & 0xff;
      vp8l[23] = (bits >> 16) & 0xff;
      vp8l[24] = (bits >> 24) & 0xff;
      expect(pictureSize(vp8l), (640, 480));
      expect(pictureSize(Uint8List.fromList(List.filled(40, 7))), isNull);
    });
  });

  group('GiftMovieCache in light mode', () {
    MovieEntity movie() => MovieEntity();
    final bytes = Uint8List.fromList([1, 2, 3]);

    test('a standard phone (no limit) goes straight to the normal decode and never reads the file itself', () async {
      var normal = 0, fetched = 0;
      final cache = GiftMovieCache(
        decode: (url) async {
          normal++;
          return movie();
        },
        fetchBytes: (url) async {
          fetched++;
          return bytes;
        },
      );
      await cache.load('https://x/a.svga');
      expect(normal, 1);
      expect(fetched, 0);
    });

    test('with a limit, a file that needs more than it is not decoded: the caller gets HeavyEffectSkipped (the gift shows as its picture)', () async {
      var decoded = 0;
      final cache = GiftMovieCache(
        maxDecodedBytes: () => 96 * 1024 * 1024,
        fetchBytes: (url) async => bytes,
        estimate: (b) async => 157 * 1024 * 1024,
        decodeBytes: (b) async {
          decoded++;
          return movie();
        },
      );
      await expectLater(cache.load('https://x/cola.svga'), throwsA(isA<HeavyEffectSkipped>()));
      expect(decoded, 0, reason: 'nothing was inflated into pictures');
    });

    test('a file within the limit is decoded from the bytes already read, and kept', () async {
      var decoded = 0, normal = 0;
      final cache = GiftMovieCache(
        decode: (url) async {
          normal++;
          return movie();
        },
        maxDecodedBytes: () => 96 * 1024 * 1024,
        fetchBytes: (url) async => bytes,
        estimate: (b) async => 20 * 1024 * 1024,
        decodeBytes: (b) async {
          decoded++;
          return movie();
        },
      );
      final a = await cache.load('https://x/hug.svga');
      final again = await cache.load('https://x/hug.svga');
      expect(decoded, 1);
      expect(normal, 0);
      expect(identical(a, again), isTrue);
    });

    test('the size of a file is worked out once per run: asking again for a heavy one is refused at once', () async {
      var estimates = 0, fetches = 0;
      final cache = GiftMovieCache(
        maxDecodedBytes: () => 50 * 1024 * 1024,
        fetchBytes: (url) async {
          fetches++;
          return bytes;
        },
        estimate: (b) async {
          estimates++;
          return 80 * 1024 * 1024;
        },
        decodeBytes: (b) async => movie(),
      );
      for (var i = 0; i < 3; i++) {
        await expectLater(cache.load('https://x/palace.svga'), throwsA(isA<HeavyEffectSkipped>()));
      }
      expect(estimates, 1);
      expect(fetches, 1);
    });

    test('a file that cannot be read here goes to the normal decode (which reports its own error); an unknown size (0) is allowed', () async {
      var normal = 0;
      final unreadable = GiftMovieCache(
        decode: (url) async {
          normal++;
          return movie();
        },
        maxDecodedBytes: () => 1,
        fetchBytes: (url) async => null,
      );
      await unreadable.load('https://x/a.svga');
      expect(normal, 1);

      final unknown = GiftMovieCache(maxDecodedBytes: () => 1, fetchBytes: (url) async => bytes, estimate: (b) async => 0, decodeBytes: (b) async => movie());
      await unknown.load('https://x/b.svga');
      expect(unknown.length, 1);
    });

    test('the limit is read each time, so switching to Full quality allows the file again', () async {
      int? limit = 10;
      final cache = GiftMovieCache(
        decode: (url) async => movie(),
        maxDecodedBytes: () => limit,
        fetchBytes: (url) async => bytes,
        estimate: (b) async => 50,
        decodeBytes: (b) async => movie(),
      );
      await expectLater(cache.load('https://x/a.svga'), throwsA(isA<HeavyEffectSkipped>()));
      limit = null;
      await cache.load('https://x/a.svga');
      expect(cache.length, 1);
    });

    test('configure() keeps less memory at once: the least recently used movies go first', () async {
      final cache = GiftMovieCache(capacity: 10, decode: (url) async => movie());
      for (final n in ['a', 'b', 'c', 'd']) {
        await cache.load(n);
      }
      expect(cache.length, 4);
      cache.configure(capacity: 2);
      expect(cache.length, 2);
    });
  });

  group('the note that teaches the app (EffectCrashNote)', () {
    final note = EffectCrashNote.instance;

    Future<void> start(Map<String, Object> saved, {String build = '24'}) async {
      SharedPreferences.setMockInitialValues(saved);
      note.resetForTest();
      await note.init(build: build);
    }

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('a phone with no history is not struggling', () async {
      await start({});
      expect(note.struggling, isFalse);
    });

    test('an effect on screen at the end of the last run makes this build light, and the failure is counted once', () async {
      await start({EffectCrashNote.openKey: true});
      expect(note.struggling, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(EffectCrashNote.lightBuildKey), '24');
      expect(prefs.getBool(EffectCrashNote.openKey), isFalse);
    });

    test('light stays for that build on the next starts, and a newer build tries again', () async {
      await start({EffectCrashNote.lightBuildKey: '24'}, build: '24');
      expect(note.struggling, isTrue);
      await start({EffectCrashNote.lightBuildKey: '24'}, build: '25');
      expect(note.struggling, isFalse);
    });

    test('begin writes the note, the last end clears it, nested effects need every end', () async {
      await start({});
      note.begin();
      note.begin();
      await settle();
      expect((await SharedPreferences.getInstance()).getBool(EffectCrashNote.openKey), isTrue);
      note.end();
      await settle();
      expect((await SharedPreferences.getInstance()).getBool(EffectCrashNote.openKey), isTrue, reason: 'one effect is still on screen');
      note.end();
      await settle();
      expect((await SharedPreferences.getInstance()).getBool(EffectCrashNote.openKey), isFalse);
      note.end(); // an extra end changes nothing
      expect(note.alive, 0);
    });

    test('going to the background clears the note (swiping the app away is not a failure) and coming back writes it again', () async {
      await start({});
      note.begin();
      await settle();
      note.didChangeAppLifecycleState(AppLifecycleState.paused);
      await settle();
      expect((await SharedPreferences.getInstance()).getBool(EffectCrashNote.openKey), isFalse);
      note.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect((await SharedPreferences.getInstance()).getBool(EffectCrashNote.openKey), isTrue);
      note.end();
    });
  });

  group('limits and memory pressure', () {
    test('applyPerformanceLimits puts the mode\'s sizes on the caches', () {
      final cache = GiftMovieCache();
      final images = ImageCache();
      final light = DevicePerformance(factsLoader: () async => const DeviceFacts())
        ..setForTest(facts: const DeviceFacts(totalRamMb: 5700), choice: PerformanceChoice.auto);
      applyPerformanceLimits(performance: light, movies: cache, images: images);
      expect(cache.maxBytes, light.giftMovieCacheBytes);
      expect(cache.capacity, light.giftMovieCapacity);
      expect(images.maximumSizeBytes, light.imageCacheBytes);

      final standard = DevicePerformance(factsLoader: () async => const DeviceFacts())..setForTest(facts: const DeviceFacts(totalRamMb: 11500, hardware: 'qcom'));
      applyPerformanceLimits(performance: standard, movies: cache, images: images);
      expect(cache.maxBytes, 64 * 1024 * 1024);
      expect(images.maximumSizeBytes, 100 * 1024 * 1024);
    });

    test('a memory warning gives back the decoded gift animations and the pictures', () async {
      final cache = GiftMovieCache(decode: (url) async => MovieEntity());
      await cache.load('a');
      await cache.load('b');
      expect(cache.length, 2);
      final images = ImageCache();
      MemoryPressureGuard.instance.release(movies: cache, images: images);
      expect(cache.length, 0);
      expect(cache.bytes, 0);
      expect(images.currentSize, 0);
    });
  });

  group('the effect queue follows the mode', () {
    tearDown(() => DevicePerformance.instance.setForTest(facts: const DeviceFacts(), choice: PerformanceChoice.auto, struggling: false));

    test('6 waiting effects on a standard phone, 2 in light mode, and a number given by the caller wins', () {
      expect(RoomEffectController().maxQueued, 6);
      DevicePerformance.instance.setForTest(choice: PerformanceChoice.light);
      expect(RoomEffectController().maxQueued, 2);
      expect(RoomEffectController(maxQueued: 4).maxQueued, 4);
    });
  });
}

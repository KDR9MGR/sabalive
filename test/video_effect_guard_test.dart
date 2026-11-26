import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/core/media/video_effect_guard.dart';
import 'package:sabalive/core/widgets/remote_media.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

/// The guard that switches MP4 effects off on a phone whose last run ended with a video player open (see video_effect_guard.dart),
/// and the manifest line that keeps Impeller off on Android.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final guard = VideoEffectGuard.instance;

  Future<void> start(Map<String, Object> saved, {String build = '24'}) async {
    SharedPreferences.setMockInitialValues(saved);
    guard.resetForTest();
    await guard.init(build: build);
  }

  Future<bool?> noteOpen() async => (await SharedPreferences.getInstance()).getBool(VideoEffectGuard.openKey);

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('VideoEffectGuard', () {
    test('a phone with no history plays video', () async {
      await start({});
      expect(guard.allowed, isTrue);
    });

    test('a player open at the end of the last run switches video off for this build', () async {
      await start({VideoEffectGuard.openKey: true});
      expect(guard.allowed, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(VideoEffectGuard.offBuildKey), '24');
      expect(prefs.getBool(VideoEffectGuard.openKey), isFalse, reason: 'the note is used up: one failure is counted once');
    });

    test('it stays off on the next start of the same build', () async {
      await start({VideoEffectGuard.openKey: true});
      final prefs = await SharedPreferences.getInstance();
      final kept = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
      await start(kept);
      expect(guard.allowed, isFalse);
    });

    test('a newer build tries video again', () async {
      await start({VideoEffectGuard.offBuildKey: '24'}, build: '25');
      expect(guard.allowed, isTrue);
    });

    test('begin writes the note, the release clears it', () async {
      await start({});
      guard.begin();
      await settle();
      expect(await noteOpen(), isTrue);
      guard.end();
      await settle();
      expect(await noteOpen(), isFalse);
    });

    test('several players share one note: it clears only when the last one is released', () async {
      await start({});
      guard.begin();
      guard.begin();
      guard.end();
      await settle();
      expect(guard.alive, 1);
      expect(await noteOpen(), isTrue);
      guard.end();
      await settle();
      expect(await noteOpen(), isFalse);
    });

    test('an extra end never goes below zero', () async {
      await start({});
      guard.end();
      expect(guard.alive, 0);
    });

    test('going to the background clears the note (a swipe-away is not a failure), coming back writes it again', () async {
      await start({});
      guard.begin();
      await settle();
      guard.didChangeAppLifecycleState(AppLifecycleState.paused);
      await settle();
      expect(await noteOpen(), isFalse);
      guard.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(await noteOpen(), isTrue);
      guard.end();
      await settle();
    });

    test('a player created while the app is in the background does not write the note', () async {
      await start({});
      guard.didChangeAppLifecycleState(AppLifecycleState.paused);
      guard.begin();
      await settle();
      expect(await noteOpen(), isNot(true));
      guard.end();
      guard.didChangeAppLifecycleState(AppLifecycleState.resumed);
    });
  });

  group('RemoteMedia with video switched off', () {
    tearDown(guard.resetForTest);

    testWidgets('a one-shot MP4 effect shows its stand-in and reports done without making a player', (t) async {
      await start({VideoEffectGuard.openKey: true});
      expect(guard.allowed, isFalse);
      var errors = 0;
      var finished = 0;
      await t.pumpWidget(
        MaterialApp(
          home: RemoteMedia(
            'https://x.co/e.mp4',
            loop: false,
            fallback: const SizedBox(key: Key('stand-in')),
            onError: () => errors++,
            onFinished: () => finished++,
          ),
        ),
      );
      await t.pump();
      expect(find.byKey(const Key('stand-in')), findsOneWidget);
      expect(errors, 1);
      expect(finished, 1);
      expect(guard.alive, 0, reason: 'no player was created');
    });

    testWidgets('a video thumbnail shows its stand-in and is not counted as an error', (t) async {
      await start({VideoEffectGuard.openKey: true});
      var errors = 0;
      await t.pumpWidget(
        MaterialApp(
          home: RemoteMedia(
            'https://x.co/e.mp4',
            animate: false,
            fallback: const SizedBox(key: Key('stand-in')),
            onError: () => errors++,
          ),
        ),
      );
      await t.pump();
      expect(find.byKey(const Key('stand-in')), findsOneWidget);
      expect(errors, 0);
    });

    testWidgets('a picture or an SVGA is not touched by the switch', (t) async {
      await start({VideoEffectGuard.openKey: true});
      expect(mediaKindFor('https://x.co/g.svga'), MediaKind.svga);
      expect(guard.allowed, isFalse);
    });
  });

  group('players are released one at a time', () {
    testWidgets('a player whose start failed is let go at once and its begin is paired with an end', (t) async {
      await start({});
      await t.pumpWidget(
        MaterialApp(
          home: RemoteMedia('https://x.co/e.mp4', loop: false, fallback: const SizedBox()),
        ),
      );
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(guard.alive, 1, reason: 'the player was made (it failed to start, under flutter_test)');
      await t.pumpWidget(const SizedBox());
      await t.pump();
      expect(guard.alive, 0, reason: 'nothing to wait for: no player ever existed');
    });

    testWidgets('a release that never answers gives up after 4 s, clears the note, and does not hold up the next one', (t) async {
      await start({});
      final stuck = _StuckController();
      final fine = _QuickController();
      var stuckDone = 0;
      var fineDone = 0;
      guard.begin();
      guard.begin();
      VideoPlayerDisposer.release(stuck, done: () {
        stuckDone++;
        guard.end();
      });
      VideoPlayerDisposer.release(fine, done: () {
        fineDone++;
        guard.end();
      });
      await t.pump(const Duration(seconds: 3));
      expect(stuckDone, 0, reason: 'still waiting');
      expect(fineDone, 0, reason: 'one release at a time: the next one waits its turn');
      await t.pump(const Duration(seconds: 2));
      expect(stuckDone, 1);
      await t.pump();
      expect(fineDone, 1);
      expect(guard.alive, 0);
      expect(fine.released, 1);
    });
  });

  group('Android renderer', () {
    test('Impeller is switched off in the manifest', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(
        RegExp(r'android:name="io\.flutter\.embedding\.android\.EnableImpeller"\s+android:value="false"').hasMatch(manifest),
        isTrue,
        reason: 'the graphics-driver crashes on cheap phones need the older renderer (owner, 2026-11-16)',
      );
    });
  });
}

/// A player whose release never answers (a phone's decoder that will not let go).
class _StuckController extends VideoPlayerController {
  _StuckController() : super.networkUrl(Uri.parse('https://x.co/stuck.mp4'));
  @override
  // ignore: must_call_super
  Future<void> dispose() => Completer<void>().future;
}

/// A player that is released at once.
class _QuickController extends VideoPlayerController {
  _QuickController() : super.networkUrl(Uri.parse('https://x.co/fine.mp4'));
  int released = 0;
  @override
  // ignore: must_call_super
  Future<void> dispose() async {
    released++;
  }
}

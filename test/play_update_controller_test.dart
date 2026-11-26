import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/state/play_update_controller.dart';
import 'package:sabalive/state/remote_config_controller.dart';

/// A stand-in for Google Play: what it answers, and how many times it was asked.
class FakePlay implements PlayUpdater {
  FakePlay({this.info = const PlayUpdateInfo(available: true), this.outcome = PlayUpdateOutcome.declined, this.checkThrows = false});

  PlayUpdateInfo info;
  PlayUpdateOutcome outcome;
  bool checkThrows;

  /// While set, the full-screen flow "stays open" until it completes (to look at the app while Google's screen is up).
  Completer<PlayUpdateOutcome>? hold;
  int checks = 0;
  int runs = 0;

  @override
  Future<PlayUpdateInfo> check() async {
    checks++;
    if (checkThrows) throw StateError('Play cannot be asked (not installed from Play)');
    return info;
  }

  @override
  Future<PlayUpdateOutcome> runImmediate() async {
    runs++;
    return hold != null ? hold!.future : outcome;
  }
}

Future<RemoteConfigController> config({Map<String, bool>? flags}) async {
  final c = RemoteConfigController(
    fetch: () async => {'feature_flags': flags ?? <String, bool>{}},
    buildNumber: () async => 24,
    isIos: false,
  );
  await c.refresh(force: true);
  return c;
}

PlayUpdateController make(FakePlay play, RemoteConfigController cfg, {bool android = true, bool staging = false, DateTime Function()? clock}) =>
    PlayUpdateController(updater: play, config: cfg, isAndroid: android, stagingBuild: staging, clock: clock);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('when Play is NOT asked, or cannot answer: nobody is locked out', () {
    test('an iPhone never asks', () async {
      final play = FakePlay();
      final c = make(play, await config(), android: false);
      await c.start();
      expect(play.checks, 0);
      expect(c.locked, isFalse);
    });

    test('a staging build never asks', () async {
      final play = FakePlay();
      final c = make(play, await config(), staging: true);
      await c.start();
      expect(play.checks, 0);
      expect(c.locked, isFalse);
    });

    test('the panel switch off: never asks', () async {
      final play = FakePlay();
      final c = make(play, await config(flags: {kPlayUpdateFlag: false}));
      await c.start();
      expect(play.checks, 0);
      expect(c.locked, isFalse);
    });

    test('the panel switch is on by default (an untouched server asks)', () async {
      final play = FakePlay(info: const PlayUpdateInfo(available: false));
      final c = make(play, await config());
      await c.start();
      expect(play.checks, 1);
    });

    test('a copy not installed from Play (Play refuses to answer): no lock, the flow is never started', () async {
      final play = FakePlay(checkThrows: true);
      final c = make(play, await config());
      await c.start();
      expect(play.checks, 1);
      expect(play.runs, 0);
      expect(c.locked, isFalse);
    });

    test('up to date: no lock', () async {
      final play = FakePlay(info: const PlayUpdateInfo(available: false));
      final c = make(play, await config());
      await c.start();
      expect(play.runs, 0);
      expect(c.locked, isFalse);
    });
  });

  group('Play has a newer version', () {
    test('Google\'s screen starts at once, and the app is covered while it is up', () async {
      final play = FakePlay()..hold = Completer<PlayUpdateOutcome>();
      final c = make(play, await config());
      final started = c.start();
      await Future<void>.delayed(Duration.zero);
      expect(play.runs, 1, reason: 'forced straight away: no waiting days, no priority');
      expect(c.state, PlayUpdateState.updating);
      expect(c.locked, isTrue);
      play.hold!.complete(PlayUpdateOutcome.done);
      await started;
      expect(c.locked, isTrue, reason: 'finished: Play restarts the app on the new version, so the cover stays until then');
    });

    test('the person backs out: the lock screen stays, and its button runs the flow again', () async {
      final play = FakePlay(outcome: PlayUpdateOutcome.declined);
      final c = make(play, await config());
      await c.start();
      expect(c.state, PlayUpdateState.blocked);
      expect(c.storeFallback, isFalse, reason: 'backing out says nothing about the in-app flow: try it again');
      await c.retry();
      expect(play.checks, 2, reason: 'a flow needs a fresh answer from Play each time');
      expect(play.runs, 2);
      expect(c.state, PlayUpdateState.blocked);
    });

    test('it updated meanwhile: the retry finds nothing to do and lets them in', () async {
      final play = FakePlay(outcome: PlayUpdateOutcome.declined);
      final c = make(play, await config());
      await c.start();
      play.info = const PlayUpdateInfo(available: false);
      await c.retry();
      expect(c.locked, isFalse);
      expect(play.runs, 1);
    });

    test('the flow fails: locked, and the button now opens the Play listing (never a dead end)', () async {
      final play = FakePlay(outcome: PlayUpdateOutcome.failed);
      final c = make(play, await config());
      await c.start();
      expect(c.state, PlayUpdateState.blocked);
      expect(c.storeFallback, isTrue);
    });

    test('Play will not run its own screen for this phone: locked at once, listing fallback, flow never started', () async {
      final play = FakePlay(info: const PlayUpdateInfo(available: true, immediateAllowed: false));
      final c = make(play, await config());
      await c.start();
      expect(play.runs, 0);
      expect(c.state, PlayUpdateState.blocked);
      expect(c.storeFallback, isTrue);
    });

    test('an update this app started earlier is still in progress: it is resumed', () async {
      final play = FakePlay(info: const PlayUpdateInfo(available: false, inProgress: true), outcome: PlayUpdateOutcome.done);
      final c = make(play, await config());
      await c.start();
      expect(play.runs, 1);
      expect(c.locked, isTrue);
    });

    test('two asks at the same moment are one ask', () async {
      final play = FakePlay(outcome: PlayUpdateOutcome.declined);
      final c = make(play, await config());
      await Future.wait([c.check(run: true), c.check(run: true)]);
      expect(play.checks, 1);
    });

    test('listeners hear about each change, and only changes', () async {
      final play = FakePlay(outcome: PlayUpdateOutcome.declined);
      final c = make(play, await config());
      var heard = 0;
      c.addListener(() => heard++);
      await c.start(); // idle -> updating -> blocked
      expect(heard, 2);
      await c.recheck(); // still blocked
      expect(heard, 2);
    });
  });

  group('coming back to the app (resume)', () {
    test('not locked and asked a moment ago: not asked again; after the gap: asked again, and the flow runs', () async {
      var now = DateTime(2026, 11, 12, 10);
      final play = FakePlay(info: const PlayUpdateInfo(available: false));
      final c = make(play, await config(), clock: () => now);
      await c.start();
      expect(play.checks, 1);
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(play.checks, 1, reason: 'a permission box also "resumes" the app: not every time');
      now = now.add(const Duration(minutes: 5));
      play.info = const PlayUpdateInfo(available: true);
      play.outcome = PlayUpdateOutcome.declined;
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(play.checks, 2);
      expect(play.runs, 1);
      expect(c.state, PlayUpdateState.blocked);
    });

    test('locked: a resume only looks (it never restarts the flow by itself); updated meanwhile = unlocked', () async {
      final play = FakePlay(outcome: PlayUpdateOutcome.declined);
      final c = make(play, await config());
      await c.start();
      expect(play.runs, 1);
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(play.runs, 1, reason: 'a person who keeps backing out is not thrown into Google\'s screen on every return');
      expect(c.locked, isTrue);
      play.info = const PlayUpdateInfo(available: false); // they updated from the Play listing
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(c.locked, isFalse);
    });

    test('a resume while Google\'s screen is up is ignored', () async {
      final play = FakePlay()..hold = Completer<PlayUpdateOutcome>();
      final c = make(play, await config());
      final started = c.start();
      await Future<void>.delayed(Duration.zero);
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(play.checks, 1);
      play.hold!.complete(PlayUpdateOutcome.declined);
      await started;
    });

    test('only a resume counts: pausing does nothing', () async {
      final play = FakePlay(info: const PlayUpdateInfo(available: false));
      final c = make(play, await config(), clock: () => DateTime(2030));
      await c.start();
      c.didChangeAppLifecycleState(AppLifecycleState.paused);
      await Future<void>.delayed(Duration.zero);
      expect(play.checks, 1);
    });
  });

  test('the panel switch goes off while the lock is up: the person is let in', () async {
    var flags = <String, bool>{};
    final cfg = RemoteConfigController(fetch: () async => {'feature_flags': flags}, buildNumber: () async => 24, isIos: false);
    await cfg.refresh(force: true);
    final play = FakePlay(outcome: PlayUpdateOutcome.declined);
    final c = make(play, cfg);
    await c.start();
    expect(c.locked, isTrue);
    flags = {kPlayUpdateFlag: false};
    await cfg.refresh(force: true);
    expect(c.locked, isFalse);
  });
}

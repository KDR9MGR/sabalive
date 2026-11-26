import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/features/release/play_update_gate.dart';
import 'package:sabalive/features/release/update_lock_watcher.dart';
import 'package:sabalive/features/release/update_required_gate.dart';
import 'package:sabalive/state/play_update_controller.dart';
import 'package:sabalive/state/remote_config_controller.dart';

class StubPlay implements PlayUpdater {
  StubPlay({this.info = const PlayUpdateInfo(available: true), this.outcome = PlayUpdateOutcome.declined});
  PlayUpdateInfo info;
  PlayUpdateOutcome outcome;
  int runs = 0;

  @override
  Future<PlayUpdateInfo> check() async => info;

  @override
  Future<PlayUpdateOutcome> runImmediate() async {
    runs++;
    return outcome;
  }
}

Future<PlayUpdateController> controller(WidgetTester t, StubPlay play) async {
  final cfg = RemoteConfigController(fetch: () async => {'feature_flags': <String, bool>{}}, buildNumber: () async => 24, isIos: false);
  final c = PlayUpdateController(updater: play, config: cfg, isAndroid: true, stagingBuild: false);
  await t.runAsync(c.start);
  return c;
}

Future<void> pumpGate(WidgetTester t, PlayUpdateController c, {List<Uri>? opened}) => t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: PlayUpdateGate(
        controller: c,
        storeUrl: 'https://play.google.com/store/apps/details?id=com.sabalive.in',
        launcher: (u) async {
          opened?.add(u);
          return true;
        },
        child: const Scaffold(body: Text('the app')),
      ),
    ));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PlayUpdateGate', () {
    testWidgets('nothing newer on Play: the app is just there', (t) async {
      final c = await controller(t, StubPlay(info: const PlayUpdateInfo(available: false)));
      await pumpGate(t, c);
      expect(find.text('the app'), findsOneWidget);
      expect(find.byKey(const Key('play-update-screen')), findsNothing);
    });

    testWidgets('a newer version on Play, not taken: the app is covered by the Update required screen', (t) async {
      final c = await controller(t, StubPlay());
      await pumpGate(t, c);
      expect(find.byKey(const Key('play-update-screen')), findsOneWidget);
      expect(find.text('Update required'), findsOneWidget);
      expect(find.text(UpdateRequiredScreen.defaultMessage), findsOneWidget, reason: 'the same words the server gate uses, already translated');
      expect(find.text('Update now'), findsOneWidget);
    });

    testWidgets('the button runs Google\'s flow again; if the person backs out again the screen stays', (t) async {
      final play = StubPlay();
      final c = await controller(t, play);
      final opened = <Uri>[];
      await pumpGate(t, c, opened: opened);
      expect(play.runs, 1);
      await t.runAsync(() async {});
      await t.tap(find.text('Update now'));
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
      expect(play.runs, 2);
      expect(opened, isEmpty, reason: 'backing out is not a failure: no listing');
      expect(find.byKey(const Key('play-update-screen')), findsOneWidget);
    });

    testWidgets('the flow fails: the same tap also opens the Play listing, so the button is never a dead end', (t) async {
      final play = StubPlay(outcome: PlayUpdateOutcome.failed);
      final c = await controller(t, play);
      final opened = <Uri>[];
      await pumpGate(t, c, opened: opened);
      // the first (automatic) run already failed: the listing is now the way
      expect(c.storeFallback, isTrue);
      await t.tap(find.text('Update now'));
      await t.pump();
      expect(opened.single.toString(), contains('play.google.com'));
      expect(play.runs, 1, reason: 'the in-app flow is not run again once it failed');
    });

    testWidgets('they updated: the screen goes away by itself', (t) async {
      final play = StubPlay();
      final c = await controller(t, play);
      await pumpGate(t, c);
      expect(find.byKey(const Key('play-update-screen')), findsOneWidget);
      play.info = const PlayUpdateInfo(available: false);
      await t.runAsync(c.recheck);
      await t.pump();
      expect(find.byKey(const Key('play-update-screen')), findsNothing);
      expect(find.text('the app'), findsOneWidget);
    });
  });

  group('UpdateLockWatcher', () {
    final signal = ValueNotifier<int>(0);
    var locked = false;

    Future<List<String>> pump(WidgetTester t, {bool startLocked = false}) async {
      final calls = <String>[];
      locked = startLocked;
      await t.pumpWidget(UpdateLockWatcher(
        listenable: signal,
        isLocked: () => locked,
        onLocked: () => calls.add('ended the live'),
        child: const SizedBox(),
      ));
      return calls;
    }

    testWidgets('the app becomes covered: the running live is taken down once', (t) async {
      final calls = await pump(t);
      expect(calls, isEmpty);
      locked = true;
      signal.value++;
      expect(calls, ['ended the live']);
      signal.value++; // still covered: not again
      expect(calls, ['ended the live']);
    });

    testWidgets('covered, then free, then covered again: taken down again', (t) async {
      final calls = await pump(t);
      locked = true;
      signal.value++;
      locked = false;
      signal.value++;
      locked = true;
      signal.value++;
      expect(calls.length, 2);
    });

    testWidgets('already covered when the app first builds: the live (if any) is taken down', (t) async {
      final calls = await pump(t, startLocked: true);
      await t.pump();
      expect(calls, ['ended the live']);
    });

    testWidgets('never covered: nothing happens', (t) async {
      final calls = await pump(t);
      signal.value++;
      await t.pump();
      expect(calls, isEmpty);
    });
  });
}

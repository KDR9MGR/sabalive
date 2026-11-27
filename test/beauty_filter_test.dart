import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/services/ar_filters.dart';
import 'package:sabalive/services/beauty_filter.dart';
import 'package:sabalive/services/beauty_looks.dart';

/// The bridge to the phone's own beauty filter for lives on MS cloud (owner, 2026-11-08: "build beauty for ms cloud in next bundle").
/// The picture work itself is Android code (android/app/src/main/kotlin/com/sabalive/in/beauty) that needs a phone; these checks hold what Dart promises:
/// the levels are held inside 0..1, an iPhone never calls the channel, and every failure is an honest "false", never an exception.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.sabalive.in/beauty');
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(calls.clear);
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

  group('BeautyParams', () {
    test('the defaults are the mild first-time preset of the panel, and off', () {
      const p = BeautyParams();
      expect((p.enabled, p.smooth, p.whiten, p.redness, p.sharpness), (false, 0.5, 0.3, 0.1, 0.1));
      expect(BeautyParams.off, p);
    });

    test('clamped holds every level inside 0..1 (a NaN is 0)', () {
      final p = BeautyParams(enabled: true, smooth: 1.7, whiten: -0.4, redness: double.nan, sharpness: 0.25).clamped;
      expect((p.enabled, p.smooth, p.whiten, p.redness, p.sharpness), (true, 1.0, 0.0, 0.0, 0.25));
    });

    test('equal levels are equal', () {
      expect(const BeautyParams(enabled: true, smooth: 0.2), const BeautyParams(enabled: true, smooth: 0.2));
      expect(const BeautyParams(enabled: true, smooth: 0.2) == const BeautyParams(enabled: false, smooth: 0.2), isFalse);
    });

    test('the look and the strength count as part of the levels', () {
      final a = BeautyParams(enabled: true, look: beautyLookById('rosy'), strength: 0.6);
      expect(a, BeautyParams(enabled: true, look: beautyLookById('rosy'), strength: 0.6));
      expect(a.hashCode, BeautyParams(enabled: true, look: beautyLookById('rosy'), strength: 0.6).hashCode);
      expect(a == BeautyParams(enabled: true, look: beautyLookById('glow'), strength: 0.6), isFalse);
      expect(a == BeautyParams(enabled: true, look: beautyLookById('rosy'), strength: 0.7), isFalse);
      expect(a == const BeautyParams(enabled: true), isFalse);
    });

    test('an AR filter counts as part of the levels and as something to do', () {
      const a = BeautyParams(arFilter: 'halo');
      expect(a, const BeautyParams(arFilter: 'halo'));
      expect(a.hashCode, const BeautyParams(arFilter: 'halo').hashCode);
      expect(a == const BeautyParams(arFilter: 'crown_3d'), isFalse);
      expect(a == const BeautyParams(), isFalse);
      expect(a.clamped.arFilter, 'halo');
      expect(a.enabled, isFalse, reason: 'the AR filter works with Beauty off');
      expect(a.wantsFilter, isTrue);
      expect(const BeautyParams(enabled: true).wantsFilter, isTrue);
      expect(const BeautyParams().wantsFilter, isFalse);
      expect(BeautyParams.off.wantsFilter, isFalse);
    });

    test('no look is the old behaviour: the default strength and no colour stage', () {
      const p = BeautyParams(enabled: true);
      expect(p.look, isNull);
      expect(p.strength, kDefaultLookStrength);
      expect(p.grade().isNone, isTrue);
    });
  });

  group('on an iPhone (or anything that is not Android)', () {
    test('nothing is supported and the channel is never called', () async {
      answer((_) => true);
      final f = BeautyFilter(channel: channel, isAndroid: false);
      expect(f.supported, isFalse);
      expect(await f.available(), isFalse);
      expect(await f.attach('t1'), isFalse);
      expect(await f.setParams(const BeautyParams(enabled: true)), isFalse);
      await f.detach();
      expect(calls, isEmpty);
    });
  });

  group('on Android', () {
    BeautyFilter make() => BeautyFilter(channel: channel, isAndroid: true);

    test('supported; available asks the phone', () async {
      answer((_) => true);
      expect(make().supported, isTrue);
      expect(await make().available(), isTrue);
      expect(calls.single.method, 'available');
    });

    test('attach sends the track id; an empty id is refused without a call', () async {
      answer((_) => true);
      expect(await make().attach('abc-123'), isTrue);
      expect(calls.single.method, 'attach');
      expect(calls.single.arguments, {'trackId': 'abc-123'});
      calls.clear();
      expect(await make().attach(''), isFalse);
      expect(calls, isEmpty);
    });

    test('set sends the levels held inside 0..1, and no colour stage when no look is chosen', () async {
      answer((_) => true);
      expect(await make().setParams(const BeautyParams(enabled: true, smooth: 3, whiten: -1, redness: 0.4, sharpness: 0.2)), isTrue);
      expect(calls.single.method, 'set');
      final args = calls.single.arguments as Map;
      expect({for (final k in ['on', 'smooth', 'whiten', 'redness', 'sharpness']) k: args[k]},
          {'on': true, 'smooth': 1.0, 'whiten': 0.0, 'redness': 0.4, 'sharpness': 0.2});
      final grade = args['grade'] as Map;
      expect(grade.keys, unorderedEquals(['exposure', 'lift', 'contrast', 'saturation', 'warmth', 'tint', 'glow', 'fade', 'glowR', 'glowG', 'glowB', 'amount']));
      expect([for (final k in ['exposure', 'lift', 'contrast', 'saturation', 'warmth', 'tint', 'glow', 'fade', 'amount']) grade[k]], everyElement(0.0));
    });

    test('set sends the chosen look\'s colour stage scaled by the strength', () async {
      answer((_) => true);
      final glow = beautyLookById('glow')!;
      await make().setParams(BeautyParams(enabled: true, look: glow, strength: 0.5));
      final grade = (calls.single.arguments as Map)['grade'] as Map;
      expect(grade['exposure'], closeTo(0.07 * 0.5, 1e-9));
      expect(grade['contrast'], closeTo(-0.05 * 0.5, 1e-9));
      expect(grade['glow'], closeTo(0.70 * 0.5, 1e-9));
      expect(grade['fade'], closeTo(0.03 * 0.5, 1e-9));
      expect(grade['amount'], 0.5, reason: 'the shader fades its highlight shoulder in with the strength');
      expect([grade['glowR'], grade['glowG'], grade['glowB']], [1.0, 0.93, 0.85], reason: 'the colour of the bloom is not scaled');
    });

    test('a look is sent only while the filter is on', () async {
      answer((_) => true);
      await make().setParams(BeautyParams(enabled: false, look: beautyLookById('golden'), strength: 1));
      final grade = (calls.single.arguments as Map)['grade'] as Map;
      expect(grade['warmth'], 0.0);
      expect(grade['glow'], 0.0);
    });

    test('a budget phone gets the look without its bloom', () async {
      answer((_) => true);
      final budget = BeautyFilter(channel: channel, isAndroid: true, budgetPhone: () => true);
      await budget.setParams(BeautyParams(enabled: true, look: beautyLookById('glow'), strength: 1));
      final grade = (calls.single.arguments as Map)['grade'] as Map;
      expect(grade['glow'], 0.0);
      expect(grade['exposure'], closeTo(0.07, 1e-9), reason: 'the rest of the look stays');
    });

    test('a strength outside 0..1 is held inside it before it is sent', () async {
      answer((_) => true);
      await make().setParams(BeautyParams(enabled: true, look: beautyLookById('studio'), strength: 4));
      expect(((calls.single.arguments as Map)['grade'] as Map)['exposure'], closeTo(0.16, 1e-9));
    });

    test('set sends the AR filter id (or null) and whether this is a budget phone', () async {
      answer((_) => true);
      await make().setParams(const BeautyParams(arFilter: 'butterfly_3d'));
      var args = calls.last.arguments as Map;
      expect(args['ar'], 'butterfly_3d');
      expect(args['light'], isFalse);
      expect(args['on'], isFalse, reason: 'beauty stays off');
      await BeautyFilter(channel: channel, isAndroid: true, budgetPhone: () => true).setParams(const BeautyParams(enabled: true));
      args = calls.last.arguments as Map;
      expect(args['ar'], isNull);
      expect(args['light'], isTrue);
    });

    test('arStatus asks the phone and turns the answer into a state', () async {
      answer((c) => c.method == 'arStatus' ? 'tracking' : true);
      expect(await make().arStatus(), ArState.tracking);
      expect(calls.single.method, 'arStatus');
      answer((_) => 'failed: the face model did not load');
      expect(await make().arStatus(), ArState.failed);
      answer((_) => null);
      expect(await make().arStatus(), ArState.off);
      answer((_) => throw PlatformException(code: 'boom'));
      expect(await make().arStatus(), ArState.off);
    });

    test('arStatus on an iPhone is off and never calls the channel', () async {
      answer((_) => 'tracking');
      expect(await BeautyFilter(channel: channel, isAndroid: false).arStatus(), ArState.off);
      expect(calls, isEmpty);
    });

    test('detach tells the phone', () async {
      answer((_) => true);
      await make().detach();
      expect(calls.single.method, 'detach');
    });

    test('a phone that says no, says nothing or throws gives false and never an exception', () async {
      answer((_) => false);
      expect(await make().attach('t'), isFalse);
      expect(await make().setParams(const BeautyParams(enabled: true)), isFalse, reason: 'the filter switched itself off');

      answer((_) => null);
      expect(await make().available(), isFalse);
      expect(await make().attach('t'), isFalse);

      answer((_) => throw PlatformException(code: 'boom'));
      expect(await make().available(), isFalse);
      expect(await make().attach('t'), isFalse);
      expect(await make().setParams(const BeautyParams(enabled: true)), isFalse);
      await make().detach(); // must not throw
    });

    test('with no handler at all (the plugin is missing) every answer is false', () async {
      expect(await make().available(), isFalse);
      expect(await make().attach('t'), isFalse);
      expect(await make().setParams(BeautyParams.off), isFalse);
    });
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/services/beauty_filter.dart';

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

    test('set sends the levels held inside 0..1', () async {
      answer((_) => true);
      expect(await make().setParams(const BeautyParams(enabled: true, smooth: 3, whiten: -1, redness: 0.4, sharpness: 0.2)), isTrue);
      expect(calls.single.method, 'set');
      expect(calls.single.arguments, {'on': true, 'smooth': 1.0, 'whiten': 0.0, 'redness': 0.4, 'sharpness': 0.2});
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

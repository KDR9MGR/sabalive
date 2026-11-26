import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/services/webrtc_audio_options.dart';
import 'package:sabalive/state/remote_config_controller.dart';

/// Echo fix A (owner, 2026-11-11): on Android the video library is started by the app, once, with the phone's built-in echo canceller OFF so WebRTC's software canceller works in the
/// media audio mode our lives use. A server switch brings the old behaviour back. The sound itself needs a phone; these checks hold what the code promises.
void main() {
  Future<RemoteConfigController> config(Map<String, dynamic>? row) async {
    final c = RemoteConfigController(fetch: () async => row, buildNumber: () async => 12, isIos: false);
    await c.refresh(force: true);
    return c;
  }

  group('the options', () {
    test('keep the media audio session LiveKit would use, and switch the built-in echo canceller and noise suppressor off', () {
      final o = softwareEchoCancelOptions();
      expect(o['androidUseHardwareAudioProcessing'], isFalse);
      expect(o['androidAudioConfiguration'], {
        'manageAudioFocus': true,
        'androidAudioMode': 'normal',
        'androidAudioFocusMode': 'gain',
        'androidAudioStreamType': 'music',
        'androidAudioAttributesUsageType': 'media',
        'androidAudioAttributesContentType': 'unknown',
      }, reason: 'the very same media session as LiveKitClient.initialize(mediaPlayback()): volume keys, gift sounds and music stay on the media volume');
      expect(o.keys.toSet(), {'androidAudioConfiguration', 'androidUseHardwareAudioProcessing'}, reason: 'nothing else is changed');
    });
  });

  group('when it is wanted', () {
    test('on Android unless the server switches the built-in canceller back on; never anywhere else', () async {
      expect(softwareEchoCancelWanted(await config(null), isAndroid: true), isTrue, reason: 'no answer from the server = the fix is on');
      expect(softwareEchoCancelWanted(await config({'feature_flags': <String, dynamic>{}}), isAndroid: true), isTrue);
      expect(softwareEchoCancelWanted(await config({'feature_flags': {kHardwareAudioProcessingFlag: false}}), isAndroid: true), isTrue);
      expect(softwareEchoCancelWanted(await config({'feature_flags': {kHardwareAudioProcessingFlag: true}}), isAndroid: true), isFalse, reason: 'the owner can roll it back with no release');
      expect(softwareEchoCancelWanted(await config(null), isAndroid: false), isFalse, reason: 'an iPhone has no such option and is not touched');
      expect(kHardwareAudioProcessingFlag, 'rtc_hardware_audio_processing');
    });
  });

  group('starting the library', () {
    test('Android: initialised once with the options before LiveKit starts it', () async {
      final seen = <Map<String, dynamic>>[];
      await initialiseSoftwareEchoCancel(config: await config(null), isAndroid: true, initialise: (o) async => seen.add(o));
      expect(seen, hasLength(1));
      expect(seen.single['androidUseHardwareAudioProcessing'], isFalse);
    });

    test('an iPhone, or the server switch, means the library is left alone', () async {
      final seen = <Map<String, dynamic>>[];
      await initialiseSoftwareEchoCancel(config: await config(null), isAndroid: false, initialise: (o) async => seen.add(o));
      await initialiseSoftwareEchoCancel(config: await config({'feature_flags': {kHardwareAudioProcessingFlag: true}}), isAndroid: true, initialise: (o) async => seen.add(o));
      expect(seen, isEmpty);
    });

    test('a failure never stops the live: it is swallowed and the library starts as it always did', () async {
      await initialiseSoftwareEchoCancel(config: await config(null), isAndroid: true, initialise: (_) async => throw Exception('plugin not ready'));
    });
  });

  // ---- echo fix B (owner, 2026-11-12: "FIX B go for it"): the call audio session with the built-in canceller ON, behind a server switch, off by default ----
  group('fix B: the options', () {
    test('the call audio session LiveKit uses for a room with a microphone, and the built-in echo canceller and noise suppressor ON', () {
      final o = callAudioModeOptions();
      expect(o['androidUseHardwareAudioProcessing'], isTrue);
      expect(o['androidAudioConfiguration'], {
        'manageAudioFocus': true,
        'androidAudioMode': 'inCommunication',
        'androidAudioFocusMode': 'gain',
        'androidAudioStreamType': 'voiceCall',
        'androidAudioAttributesUsageType': 'voiceCommunication',
        'androidAudioAttributesContentType': 'speech',
      }, reason: 'the very same session as LiveKitClient.initialize(communication())');
      expect(o.keys.toSet(), {'androidAudioConfiguration', 'androidUseHardwareAudioProcessing'}, reason: 'nothing else is changed');
    });

    test('it is the opposite of fix A on both things that matter: session and built-in canceller', () {
      final a = softwareEchoCancelOptions();
      final b = callAudioModeOptions();
      expect(a['androidUseHardwareAudioProcessing'], isNot(b['androidUseHardwareAudioProcessing']));
      expect((a['androidAudioConfiguration'] as Map)['androidAudioMode'], 'normal');
      expect((b['androidAudioConfiguration'] as Map)['androidAudioMode'], 'inCommunication');
    });
  });

  group('fix B: when it is wanted', () {
    test('only on Android and only when the server switch is on: the default is OFF (fix A stays the default)', () async {
      expect(kCallAudioModeFlag, 'rtc_call_audio_mode');
      expect(callAudioModeWanted(await config(null), isAndroid: true), isFalse, reason: 'no answer from the server = not on');
      expect(callAudioModeWanted(await config({'feature_flags': <String, dynamic>{}}), isAndroid: true), isFalse);
      expect(callAudioModeWanted(await config({'feature_flags': {kCallAudioModeFlag: false}}), isAndroid: true), isFalse);
      expect(callAudioModeWanted(await config({'feature_flags': {kCallAudioModeFlag: true}}), isAndroid: true), isTrue);
      expect(callAudioModeWanted(await config({'feature_flags': {kCallAudioModeFlag: true}}), isAndroid: false), isFalse, reason: 'an iPhone is never touched');
    });

    test('with fix B on, fix A steps aside (they are two answers to one question); the old built-in switch changes nothing then', () async {
      final b = await config({'feature_flags': {kCallAudioModeFlag: true}});
      expect(softwareEchoCancelWanted(b, isAndroid: true), isFalse);
      final both = await config({'feature_flags': {kCallAudioModeFlag: true, kHardwareAudioProcessingFlag: true}});
      expect(callAudioModeWanted(both, isAndroid: true), isTrue, reason: 'fix B wins');
      expect(softwareEchoCancelWanted(both, isAndroid: true), isFalse);
      final off = await config({'feature_flags': {kCallAudioModeFlag: false}});
      expect(softwareEchoCancelWanted(off, isAndroid: true), isTrue, reason: 'switched off again: back to fix A, the default');
    });

    test('exactly one of the three set-ups applies: A (default), B (switch on) or the old built-in one (its own switch)', () async {
      for (final (flags, a, b) in [
        (<String, dynamic>{}, true, false),
        ({kCallAudioModeFlag: true}, false, true),
        ({kHardwareAudioProcessingFlag: true}, false, false),
        ({kCallAudioModeFlag: true, kHardwareAudioProcessingFlag: true}, false, true),
      ]) {
        final c = await config({'feature_flags': flags});
        expect(softwareEchoCancelWanted(c, isAndroid: true), a, reason: 'A with $flags');
        expect(callAudioModeWanted(c, isAndroid: true), b, reason: 'B with $flags');
      }
    });
  });

  group('fix B: starting the library', () {
    test('Android with the switch on: initialised once with the call options, and fix A does nothing', () async {
      final c = await config({'feature_flags': {kCallAudioModeFlag: true}});
      final seen = <Map<String, dynamic>>[];
      await initialiseSoftwareEchoCancel(config: c, isAndroid: true, initialise: (o) async => seen.add(o));
      await initialiseCallAudioMode(config: c, isAndroid: true, initialise: (o) async => seen.add(o));
      expect(seen, hasLength(1));
      expect(seen.single['androidUseHardwareAudioProcessing'], isTrue);
      expect((seen.single['androidAudioConfiguration'] as Map)['androidAudioMode'], 'inCommunication');
    });

    test('switch off (the default), or an iPhone: the library is left alone by fix B', () async {
      final seen = <Map<String, dynamic>>[];
      await initialiseCallAudioMode(config: await config(null), isAndroid: true, initialise: (o) async => seen.add(o));
      await initialiseCallAudioMode(config: await config({'feature_flags': {kCallAudioModeFlag: true}}), isAndroid: false, initialise: (o) async => seen.add(o));
      expect(seen, isEmpty);
    });

    test('a failure never stops the live: it is swallowed and the library starts as it always did', () async {
      await initialiseCallAudioMode(config: await config({'feature_flags': {kCallAudioModeFlag: true}}), isAndroid: true, initialise: (_) async => throw Exception('plugin not ready'));
    });

    test('the session LiveKit is started with: call for fix B, the one-way media session for everything else', () async {
      final call = audioSessionOptionsForLives(config: await config({'feature_flags': {kCallAudioModeFlag: true}}), isAndroid: true);
      expect(call.android.audioMode?.name, 'inCommunication');
      expect(call.android.usageType?.name, 'voiceCommunication');
      for (final c in [await config(null), await config({'feature_flags': {kHardwareAudioProcessingFlag: true}})]) {
        final media = audioSessionOptionsForLives(config: c, isAndroid: true);
        expect(media.android.audioMode?.name, 'normal', reason: 'fix A and the old behaviour keep the media session');
        expect(media.android.usageType?.name, 'media');
      }
      final iphone = audioSessionOptionsForLives(config: await config({'feature_flags': {kCallAudioModeFlag: true}}), isAndroid: false);
      expect(iphone.android.audioMode?.name, 'normal', reason: 'an iPhone keeps what it always had');
    });
  });
}

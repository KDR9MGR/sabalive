import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/services/livekit_music_engine.dart';
import 'package:sabalive/services/local_music_service.dart';

/// Playing a song into a live on MS cloud (owner, 2026-11-09: "play music fix"). The sound work is Android code (android/app/src/main/kotlin/com/sabalive/in/music) that needs a
/// phone; these checks hold what Dart promises: the existing music controller drives it unchanged, and every state the mixer reports reaches the controller.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.sabalive.in/music');
  final calls = <MethodCall>[];
  var startAnswer = true;

  setUp(() {
    calls.clear();
    startAnswer = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'start' ? startAnswer : true;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

  /// The phone says something (what the Kotlin mixer does).
  Future<void> phoneSays(String method, Map<String, Object?> args) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
  }

  LiveKitMusicEngine make({bool android = true}) => LiveKitMusicEngine(channel: channel, isAndroid: android);

  group('the engine', () {
    test('start sends the file, only-me and the volume; the volume slider is remembered for the next song', () async {
      final e = make();
      await e.adjustAudioMixingVolume(35);
      await e.startAudioMixing(filePath: '/music/a.mp3', loopback: true, cycle: 1);
      final start = calls.firstWhere((c) => c.method == 'start');
      expect(start.arguments, {'path': '/music/a.mp3', 'onlyMe': true, 'volume': 35});
    });

    test('pause, resume, stop and volume reach the phone, the volume held inside 0..100', () async {
      final e = make();
      await e.pauseAudioMixing();
      await e.resumeAudioMixing();
      await e.stopAudioMixing();
      await e.adjustAudioMixingVolume(250);
      expect(calls.map((c) => c.method), ['pause', 'resume', 'stop', 'setVolume']);
      expect(calls.last.arguments, {'volume': 100});
    });

    test('what the phone says reaches the listeners as Agora states, and a removed listener hears nothing', () async {
      final e = make();
      final heard = <(AudioMixingStateType, AudioMixingReasonType)>[];
      final handler = RtcEngineEventHandler(onAudioMixingStateChanged: (s, r) => heard.add((s, r)));
      e.registerEventHandler(handler);
      await phoneSays('state', {'state': 'playing'});
      await phoneSays('state', {'state': 'paused'});
      await phoneSays('state', {'state': 'completed'});
      await phoneSays('state', {'state': 'failed', 'reason': 'cannotOpen'});
      expect(heard, [
        (AudioMixingStateType.audioMixingStatePlaying, AudioMixingReasonType.audioMixingReasonOk),
        (AudioMixingStateType.audioMixingStatePaused, AudioMixingReasonType.audioMixingReasonOk),
        (AudioMixingStateType.audioMixingStateStopped, AudioMixingReasonType.audioMixingReasonAllLoopsCompleted),
        (AudioMixingStateType.audioMixingStateFailed, AudioMixingReasonType.audioMixingReasonCanNotOpen),
      ]);
      e.unregisterEventHandler(handler);
      await phoneSays('state', {'state': 'playing'});
      expect(heard, hasLength(4));
    });

    test('a phone that cannot start the song reports a failure, and an iPhone never calls the channel', () async {
      final heard = <AudioMixingStateType>[];
      final e = make();
      e.registerEventHandler(RtcEngineEventHandler(onAudioMixingStateChanged: (s, _) => heard.add(s)));
      startAnswer = false;
      await e.startAudioMixing(filePath: '/x.mp3', loopback: false, cycle: 1);
      expect(heard, [AudioMixingStateType.audioMixingStateFailed]);

      calls.clear();
      heard.clear();
      final ios = make(android: false);
      ios.registerEventHandler(RtcEngineEventHandler(onAudioMixingStateChanged: (s, _) => heard.add(s)));
      expect(ios.supported, isFalse);
      expect(await ios.available(), isFalse);
      await ios.startAudioMixing(filePath: '/x.mp3', loopback: false, cycle: 1);
      expect(calls, isEmpty);
      expect(heard, [AudioMixingStateType.audioMixingStateFailed]);
    });

    test('the facts the mixer reports are kept for the sheet', () async {
      final e = make();
      expect(e.diagnostic, isEmpty);
      await phoneSays('diag', {'text': '48000 Hz x1, float, scale 32768'});
      expect(e.diagnostic, '48000 Hz x1, float, scale 32768');
    });
  });

  group('the existing music controller drives it unchanged', () {
    late LiveKitMusicEngine engine;
    late LocalMusicController music;

    setUp(() {
      engine = make();
      music = LocalMusicController(engine);
      music.queue.add(MusicTrack('Song A', '/music/a.mp3'));
      music.queue.add(MusicTrack('Song B', '/music/b.mp3'));
    });
    tearDown(() => music.dispose());

    test('a song plays, the sheet learns it, the next one follows when it is over', () async {
      await music.next(); // not started yet (index -1): starts song 0
      expect(calls.where((c) => c.method == 'start').single.arguments, {'path': '/music/a.mp3', 'onlyMe': false, 'volume': 60});
      expect(music.starting, isTrue);
      await phoneSays('state', {'state': 'playing'});
      expect(music.playing, isTrue);
      expect(music.starting, isFalse);

      await phoneSays('state', {'state': 'completed'});
      await pumpEventQueue();
      expect(calls.where((c) => c.method == 'start').last.arguments, {'path': '/music/b.mp3', 'onlyMe': false, 'volume': 60});
    });

    test('pause and resume reach the phone; stop empties the queue', () async {
      await music.next();
      await phoneSays('state', {'state': 'playing'});
      await music.pause();
      expect(calls.map((c) => c.method), contains('pause'));
      await music.resume();
      expect(calls.map((c) => c.method), contains('resume'));
      await music.stop();
      expect(calls.map((c) => c.method).last, 'stop');
      expect(music.queue, isEmpty);
    });

    test('a song the phone cannot open says so and the queue moves on', () async {
      await music.next();
      await phoneSays('state', {'state': 'failed', 'reason': 'cannotOpen'});
      await pumpEventQueue();
      expect(calls.where((c) => c.method == 'start').last.arguments, {'path': '/music/b.mp3', 'onlyMe': false, 'volume': 60});
    });

    test('the host does not hear it on this phone (only with "Only I can hear it"); Agora would', () {
      expect(music.hostHearsOwnMusic, isFalse);
    });
  });
}

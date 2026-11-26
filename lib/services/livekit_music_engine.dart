import 'dart:io' show Platform;

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart';

import 'crash_reporting.dart';

/// Playing a song from the phone into a live that is on MS cloud (owner, 2026-11-09: "play music fix").
///
/// Agora mixes a song into the microphone for us; the MS cloud server does not. On Android the phone does it itself: android/app/src/main/kotlin/com/sabalive/in/music decodes the
/// song and adds it to the outgoing microphone audio (through the video library's capture hook), so everybody in the room hears it with the host's voice, exactly as on Agora.
///
/// This class lets the existing [LocalMusicController] (the queue, the sheet, next / previous, volume, "only I can hear it") drive that mixer WITHOUT any change to the
/// controller: it answers the seven calls the controller makes on an `RtcEngine` and reports the mixer's state back in Agora's vocabulary (`onAudioMixingStateChanged`).
/// Nothing else of `RtcEngine` is used, so every other member does nothing (`noSuchMethod`).
///
/// A song is heard only while the host's microphone is live (muting the microphone mutes the music too, as on Agora). A PK battle moves the live to another room; the mixer is
/// not tied to a room, so the song just goes on.
class LiveKitMusicEngine implements RtcEngine {
  LiveKitMusicEngine({@visibleForTesting MethodChannel? channel, @visibleForTesting bool? isAndroid})
      : _channel = channel ?? const MethodChannel('com.sabalive.in/music'),
        _isAndroid = isAndroid ?? Platform.isAndroid {
    _channel.setMethodCallHandler(_fromPhone);
  }

  final MethodChannel _channel;
  final bool _isAndroid;
  final List<RtcEngineEventHandler> _handlers = [];

  /// What the mixer said about the sound it found on this phone (sample rate, number format, loudness), for the music sheet and the crash log. Empty until it speaks.
  String diagnostic = '';

  /// Only Android has the mixer (an iPhone's MS cloud lives say "not available in this live yet").
  bool get supported => _isAndroid;

  /// True when the mixer can be used on this phone right now (the video library's plugin is up).
  Future<bool> available() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } catch (e) {
      debugPrint('music available: $e');
      return false;
    }
  }

  @override
  void registerEventHandler(RtcEngineEventHandler eventHandler) => _handlers.add(eventHandler);

  @override
  void unregisterEventHandler(RtcEngineEventHandler eventHandler) => _handlers.remove(eventHandler);

  @override
  Future<void> startAudioMixing({required String filePath, required bool loopback, required int cycle, int startPos = 0}) async {
    // [loopback] is Agora's word for "only this phone hears it"; [cycle] is always 1 here (the controller moves to the next song itself)
    final ok = await _call('start', {'path': filePath, 'onlyMe': loopback, 'volume': _volume});
    if (!ok) _say(AudioMixingStateType.audioMixingStateFailed, AudioMixingReasonType.audioMixingReasonCanNotOpen);
  }

  int _volume = 60;

  @override
  Future<void> adjustAudioMixingVolume(int volume) async {
    _volume = volume.clamp(0, 100);
    await _call('setVolume', {'volume': _volume});
  }

  @override
  Future<void> pauseAudioMixing() => _call('pause');

  @override
  Future<void> resumeAudioMixing() => _call('resume');

  @override
  Future<void> stopAudioMixing() => _call('stop');

  Future<bool> _call(String method, [Map<String, Object?>? args]) async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } catch (e) {
      debugPrint('music $method: $e');
      return false;
    }
  }

  /// The phone tells how the song is doing: `state` (playing / paused / stopped / completed / failed) and, for a failure, a reason; `diag` is a line of facts about the sound.
  Future<dynamic> _fromPhone(MethodCall call) async {
    final args = call.arguments is Map ? Map<String, Object?>.from(call.arguments as Map) : const <String, Object?>{};
    switch (call.method) {
      case 'state':
        final reason = args['reason'] as String?;
        switch (args['state']) {
          case 'playing':
            _say(AudioMixingStateType.audioMixingStatePlaying, AudioMixingReasonType.audioMixingReasonOk);
          case 'paused':
            _say(AudioMixingStateType.audioMixingStatePaused, AudioMixingReasonType.audioMixingReasonOk);
          case 'stopped':
            _say(AudioMixingStateType.audioMixingStateStopped, AudioMixingReasonType.audioMixingReasonStoppedByUser);
          case 'completed':
            _say(AudioMixingStateType.audioMixingStateStopped, AudioMixingReasonType.audioMixingReasonAllLoopsCompleted);
          case 'failed':
            _say(AudioMixingStateType.audioMixingStateFailed,
                reason == 'cannotOpen' ? AudioMixingReasonType.audioMixingReasonCanNotOpen : AudioMixingReasonType.audioMixingReasonInterruptedEof);
        }
      case 'diag':
        diagnostic = (args['text'] as String?) ?? '';
        CrashReporting.log('music mixer: $diagnostic');
    }
    return null;
  }

  void _say(AudioMixingStateType state, AudioMixingReasonType reason) {
    for (final h in List<RtcEngineEventHandler>.of(_handlers)) {
      h.onAudioMixingStateChanged?.call(state, reason);
    }
  }

  /// Everything else of an `RtcEngine` is not used for music.
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

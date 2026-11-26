import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../state/remote_config_controller.dart';
import 'crash_reporting.dart';

/// ECHO FIX A (owner, 2026-11-11: "for echo lets go with FIX A"; the reasoning is in HANDOFF.md, 2026-11-10 "ECHO FIX PLAN").
///
/// The video library's Android plugin turns the PHONE'S BUILT-IN echo canceller and noise suppressor ON by default (`androidUseHardwareAudioProcessing`, Android 10+), and when it does,
/// WebRTC switches its own software echo canceller OFF. Our lives run the audio session as LiveKit's one-way media playback preset (volume keys stay on the media volume, gift sounds and
/// music stay on the media slider), and the built-in canceller is made for call mode: in media mode it gets no usable reference signal, so a host, seat guest or PK host speaking on the
/// loudspeaker is heard again by the others (echo).
///
/// The fix keeps the media session exactly as it is and tells the plugin to leave the built-in canceller OFF, so WebRTC's software canceller (AEC3) and noise suppression do the job.
/// The plugin's `initialize` is FIRST-CALL-WINS, so this is called once, BEFORE `LiveKitClient.initialize` (which then leaves the audio device as this made it).
///
/// A server switch brings the old behaviour back with no release: `app_config.feature_flags.rtc_hardware_audio_processing = true` (read when the first live opens; default false).
/// iPhone and every other platform are not touched (the option only exists on Android).
const String kHardwareAudioProcessingFlag = 'rtc_hardware_audio_processing';

/// ECHO FIX B (owner, 2026-11-12: "FIX B go for it"; BUILT, OFF BY DEFAULT, to be tried on two phones against fix A).
///
/// Fix A's software canceller only knows the sound WebRTC itself plays (the other people's voices). A gift's own soundtrack, an entry effect or the music mixer's "only I can hear it"
/// playback come out of the loudspeaker from the app's OWN players, which WebRTC never sees, so an open microphone sends them back into the live. The phone's built-in canceller works
/// on the phone's final speaker output, but only in CALL mode. Fix B therefore runs the whole audio session the way LiveKit runs a room with a microphone
/// (`AudioSessionOptions.communication()`: AudioManager mode IN_COMMUNICATION, voice-call stream, voice-communication usage) AND leaves the built-in canceller and noise suppressor ON
/// (the plugin's default). A phone that has no built-in canceller falls back to WebRTC's software one by itself.
///
/// Side effects the owner accepted by asking for it (they are what the phone test must weigh): the volume keys move the CALL volume for the live's voices (gift sounds and music stay on the
/// media slider), a Bluetooth headset drops to call-quality sound, the live's voices can sound quieter, and the speaker button of a host should now mean loudspeaker versus earpiece (expected
/// from how Android call mode routes sound; check it on the phone).
/// Whether a given phone really cancels the app's own sounds in call mode depends on the phone's audio chip: that is what the test is for.
///
/// Server switch: `app_config.feature_flags.rtc_call_audio_mode = true` turns it on (read when the first live of an app run opens; default false = fix A). It wins over
/// [kHardwareAudioProcessingFlag]. Android only: an iPhone is never touched.
const String kCallAudioModeFlag = 'rtc_call_audio_mode';

/// LiveKit's own conversion of an Android audio session to the plugin's option map (the same keys and `.name` values `LiveKitClient.initialize` sends).
// ignore: experimental_member_use
Map<String, dynamic> _androidAudioConfigurationMap(lk.AndroidAudioSessionConfiguration c) => <String, dynamic>{
      if (c.manageAudioFocus != null) 'manageAudioFocus': c.manageAudioFocus!,
      if (c.audioMode != null) 'androidAudioMode': c.audioMode!.name,
      if (c.focusMode != null) 'androidAudioFocusMode': c.focusMode!.name,
      if (c.streamType != null) 'androidAudioStreamType': c.streamType!.name,
      if (c.usageType != null) 'androidAudioAttributesUsageType': c.usageType!.name,
      if (c.contentType != null) 'androidAudioAttributesContentType': c.contentType!.name,
    };

/// The options for the first `WebRTC.initialize`: the media audio session (what `LiveKitClient.initialize(initialAudioSessionOptions: mediaPlayback())` would pass to the plugin) plus
/// the built-in echo canceller and noise suppressor switched off.
Map<String, dynamic> softwareEchoCancelOptions() {
  // ignore: experimental_member_use
  const media = lk.AndroidAudioSessionConfiguration.media;
  return <String, dynamic>{
    'androidAudioConfiguration': _androidAudioConfigurationMap(media),
    'androidUseHardwareAudioProcessing': false,
  };
}

/// Fix B's options for the first `WebRTC.initialize`: the call audio session (what `LiveKitClient.initialize(initialAudioSessionOptions: communication())` would pass) and the
/// built-in echo canceller and noise suppressor ON, said out loud instead of left to the plugin's default.
Map<String, dynamic> callAudioModeOptions() {
  // ignore: experimental_member_use
  const call = lk.AndroidAudioSessionConfiguration.communication;
  return <String, dynamic>{
    'androidAudioConfiguration': _androidAudioConfigurationMap(call),
    'androidUseHardwareAudioProcessing': true,
  };
}

/// Whether Fix B (call audio mode) is wanted on this phone: Android, and the server switch is on (default off).
bool callAudioModeWanted(RemoteConfigController config, {required bool isAndroid}) => isAndroid && config.flag(kCallAudioModeFlag, defaultValue: false);

/// Whether the software echo canceller (fix A) is wanted on this phone: Android, and the server has neither switched fix B on nor the built-in canceller back on.
bool softwareEchoCancelWanted(RemoteConfigController config, {required bool isAndroid}) =>
    isAndroid && !callAudioModeWanted(config, isAndroid: isAndroid) && !config.flag(kHardwareAudioProcessingFlag, defaultValue: false);

/// The audio session `LiveKitClient.initialize` is told to start with: the call session for fix B, the one-way media session for everything else (fix A, the old behaviour, an iPhone).
// ignore: experimental_member_use
lk.AudioSessionOptions audioSessionOptionsForLives({RemoteConfigController? config, bool? isAndroid}) {
  final call = callAudioModeWanted(config ?? RemoteConfigController.instance, isAndroid: isAndroid ?? Platform.isAndroid);
  // ignore: experimental_member_use
  return call ? const lk.AudioSessionOptions.communication() : const lk.AudioSessionOptions.mediaPlayback();
}

/// Starts the video library with the software echo canceller when it is wanted (see above). Never throws: if it fails the library starts as it always did.
Future<void> initialiseSoftwareEchoCancel({RemoteConfigController? config, bool? isAndroid, Future<void> Function(Map<String, dynamic> options)? initialise}) async {
  final on = softwareEchoCancelWanted(config ?? RemoteConfigController.instance, isAndroid: isAndroid ?? Platform.isAndroid);
  if (!on) return;
  try {
    await (initialise ?? (o) => rtc.WebRTC.initialize(options: o))(softwareEchoCancelOptions());
    CrashReporting.log('audio: software echo cancellation (built-in canceller off)');
  } catch (e) {
    debugPrint('software echo cancellation could not be set: $e');
  }
}

/// Starts the video library in call audio mode when fix B is wanted (see above). Never throws: if it fails the library starts as it always did.
Future<void> initialiseCallAudioMode({RemoteConfigController? config, bool? isAndroid, Future<void> Function(Map<String, dynamic> options)? initialise}) async {
  final on = callAudioModeWanted(config ?? RemoteConfigController.instance, isAndroid: isAndroid ?? Platform.isAndroid);
  if (!on) return;
  try {
    await (initialise ?? (o) => rtc.WebRTC.initialize(options: o))(callAudioModeOptions());
    CrashReporting.log('audio: call audio mode (fix B: built-in canceller on, call session)');
  } catch (e) {
    debugPrint('call audio mode could not be set: $e');
  }
}

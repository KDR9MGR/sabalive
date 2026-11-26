import '../core/media/device_performance.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config/agora_config.dart';
import '../config/supabase_client.dart';

class AgoraToken {
  AgoraToken({
    required this.token,
    required this.appId,
    required this.channelName,
    required this.uid,
  });
  final String token;
  final String appId;
  final String channelName;
  final int uid;
}

/// Owns the single shared [RtcEngine] instance for the app. One live screen
/// (broadcast or watch) at a time holds it via [ensureEngine]/[release] —
/// Agora's SDK is not designed to run multiple engines concurrently.
class AgoraService {
  AgoraService._();
  static final AgoraService instance = AgoraService._();

  RtcEngine? _engine;
  bool _asBroadcaster = false;
  String? _channelName;

  /// The release that is still finishing, if any. A viewer who goes from one live straight to another (the PK battle's "go to their
  /// room") starts the next screen while the last one is still closing its engine: the next engine waits for that, so there are never two.
  Future<void>? _releasing;

  Future<RtcEngine> ensureEngine() async {
    final closing = _releasing;
    if (closing != null) await closing;
    final existing = _engine;
    if (existing != null) return existing;
    final engine = createAgoraRtcEngine();
    await engine.initialize(RtcEngineContext(appId: AgoraConfig.appId));
    await engine.enableVideo();
    // Required once, before any setBeautyEffectOptions call actually does
    // anything — Agora's beauty filter ships as an opt-in native extension,
    // not part of the base video pipeline. Viewer-only engines never call
    // setBeautyEffectOptions, so enabling it for them is a harmless no-op,
    // not extra per-frame cost — simpler than conditionally skipping it.
    try {
      await engine.enableExtension(
        provider: 'agora_video_filters_clear_vision',
        extension: 'clear_vision',
      );
    } catch (_) {
      // Beauty just won't visibly do anything on a device/build without
      // this extension available — never worth failing engine setup over.
    }
    // Raw SDK defaults are 960x540@15fps and a generic audio profile — too
    // soft for a live-streaming app. Portrait HD at 24fps with an
    // auto-managed bitrate is the standard profile for vertical social
    // live streaming.
    //
    // The audio scenario is game-streaming, not chatroom: chatroom puts the
    // phone in call-volume mode on Android, where the app's own media sound
    // (the sound inside an MP4 gift) came out silent or very quiet; this one
    // keeps everything on media volume and is also the music-quality scenario
    // that playing a song into an audio room needs.
    final host = DevicePerformance.instance.hostVideo; // 720 x 1280 at 24 fps; 540 x 960 at 20 fps on a budget phone in light mode
    await engine.setVideoEncoderConfiguration(
      VideoEncoderConfiguration(
        dimensions: VideoDimensions(width: host.width, height: host.height),
        // 24 fps looks the same on a phone-sized live and cuts the camera, beauty filter
        // and encoder work by a fifth, which is what keeps a host's phone from heating up.
        frameRate: host.fps,
        bitrate: 0, // standardBitrate — SDK auto-picks the optimal bitrate
        orientationMode: OrientationMode.orientationModeAdaptive,
      ),
    );
    await engine.setAudioProfile(
      profile: AudioProfileType.audioProfileDefault,
      scenario: AudioScenarioType.audioScenarioGameStreaming,
    );
    _engine = engine;
    return engine;
  }

  /// Auto-renews the channel token before it expires, so a stream or call
  /// doesn't silently drop after the token's ~1h TTL. Registered as its own
  /// handler (Agora invokes every registered handler), separate from each
  /// screen's own UI event handler.
  void registerAutoTokenRenewal(
    RtcEngine engine, {
    required String channelName,
    required bool asBroadcaster,
  }) {
    _asBroadcaster = asBroadcaster;
    _channelName = channelName;
    engine.registerEventHandler(
      RtcEngineEventHandler(
        onTokenPrivilegeWillExpire: (connection, token) async {
          try {
            // Reads _asBroadcaster/_channelName live rather than the captured
            // params, so a mid-session switchRole()/switchChannel() call (e.g.
            // claiming a seat, or a PK battle moving to its shared channel) is
            // honored on the next renewal instead of renewing a token for a
            // role or channel this client isn't actually in anymore.
            final fresh = await fetchToken(
              channelName: _channelName ?? channelName,
              asBroadcaster: _asBroadcaster,
            );
            await engine.renewToken(fresh.token);
          } catch (_) {
            // Best-effort — if this fails the SDK will surface a connection
            // failure via onConnectionStateChanged when the old token expires.
          }
        },
      ),
    );
  }

  /// Switches an already-joined client between audience and broadcaster —
  /// e.g. a viewer claiming/releasing an audio-room seat — without leaving
  /// the channel. Agora's documented pattern for this: a fresh role-scoped
  /// token, renewToken, setClientRole, then updateChannelMediaOptions to
  /// actually flip the publish flag (setClientRole alone doesn't). Falls
  /// back to a full leave+rejoin if any step fails, so a seat claim never
  /// ends up silently not publishing.
  Future<void> switchRole(
    RtcEngine engine, {
    required String channelName,
    required bool asBroadcaster,
  }) async {
    try {
      final fresh = await fetchToken(
        channelName: channelName,
        asBroadcaster: asBroadcaster,
      );
      await engine.renewToken(fresh.token);
      await engine.setClientRole(
        role: asBroadcaster
            ? ClientRoleType.clientRoleBroadcaster
            : ClientRoleType.clientRoleAudience,
      );
      await engine.updateChannelMediaOptions(
        ChannelMediaOptions(publishMicrophoneTrack: asBroadcaster),
      );
      if (asBroadcaster) {
        await engine.enableLocalAudio(true);
        await engine.muteLocalAudioStream(false);
      } else {
        await engine.muteLocalAudioStream(true);
      }
      _asBroadcaster = asBroadcaster;
    } catch (_) {
      final fresh = await fetchToken(
        channelName: channelName,
        asBroadcaster: asBroadcaster,
      );
      await engine.leaveChannel();
      await engine.joinChannel(
        token: fresh.token,
        channelId: fresh.channelName,
        uid: fresh.uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: asBroadcaster
              ? ClientRoleType.clientRoleBroadcaster
              : ClientRoleType.clientRoleAudience,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
          publishCameraTrack: false,
          publishMicrophoneTrack: asBroadcaster,
        ),
      );
      _asBroadcaster = asBroadcaster;
    }
  }

  /// Moves an already-joined client to a DIFFERENT channel entirely — e.g.
  /// two PK hosts (and their viewers) converging on a shared battle channel,
  /// or returning to their own solo channel once it ends. Unlike [switchRole]
  /// (a role change within the same channel), Agora has no primitive for
  /// moving channels other than a full leave+rejoin — this isn't a fallback
  /// being chosen over something lighter, it's the only mechanism available.
  Future<void> switchChannel(
    RtcEngine engine, {
    required String newChannelName,
    required bool asBroadcaster,
    bool publishCamera = false,
  }) async {
    final fresh = await fetchToken(
      channelName: newChannelName,
      asBroadcaster: asBroadcaster,
    );
    await engine.leaveChannel();
    await engine.joinChannel(
      token: fresh.token,
      channelId: fresh.channelName,
      uid: fresh.uid,
      options: ChannelMediaOptions(
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        clientRoleType: asBroadcaster
            ? ClientRoleType.clientRoleBroadcaster
            : ClientRoleType.clientRoleAudience,
        autoSubscribeAudio: true,
        autoSubscribeVideo: true,
        // audio rooms never publish the camera; a video PK host does (a video live's host keeps publishing it across the switch)
        publishCameraTrack: asBroadcaster && publishCamera,
        publishMicrophoneTrack: asBroadcaster,
      ),
    );
    _asBroadcaster = asBroadcaster;
    _channelName = newChannelName;
  }

  /// A VIDEO PK battle puts two hosts' video in front of every viewer. The hosts send a second, small stream (360 x 640 at 15 fps)
  /// for the whole battle and the viewers take that one for both halves of the split screen, so a viewer's total stays about what
  /// one HD host costs (Agora bills the resolutions a user receives together; to be measured). [on] false puts the sender back to
  /// Agora's default (the small stream only when somebody asks for it). Best effort: a phone that refuses just keeps the big stream.
  Future<void> setBattleDualStream(RtcEngine engine, {required bool on}) async {
    try {
      await engine.setDualStreamMode(
        mode: on ? SimulcastStreamMode.enableSimulcastStream : SimulcastStreamMode.autoSimulcastStream,
        streamConfig: on
            ? const SimulcastStreamConfig(dimensions: VideoDimensions(width: 360, height: 640), kBitrate: 400, framerate: 15)
            : null,
      );
    } catch (_) {}
  }

  /// The viewer's side of [setBattleDualStream]: ask for the small stream of a host (or the big one again after the battle).
  Future<void> setRemoteBattleQuality(RtcEngine engine, int uid, {required bool low}) async {
    try {
      await engine.setRemoteVideoStreamType(uid: uid, streamType: low ? VideoStreamType.videoStreamLow : VideoStreamType.videoStreamHigh);
    } catch (_) {}
  }

  /// Applies (or clears, when [enabled] is false) real-time beauty
  /// filtering to the local camera feed. Swallows failures the same way
  /// enabling the extension above does — a low-end device or a build
  /// without the clear_vision extension just won't visibly change anything,
  /// which is preferable to the whole broadcast erroring out over a filter.
  Future<void> setBeautyEffect(
    RtcEngine engine, {
    required bool enabled,
    required BeautyOptions options,
  }) async {
    try {
      await engine.setBeautyEffectOptions(enabled: enabled, options: options);
    } catch (_) {}
  }

  /// Camera + microphone are only needed to broadcast, not to watch.
  Future<bool> requestBroadcastPermissions() async {
    final statuses = await [Permission.camera, Permission.microphone].request();
    return statuses.values.every((s) => s.isGranted);
  }

  /// Mints a short-lived token via the `agora-token` Edge Function. Throws
  /// if the caller isn't signed in or the function rejects the request.
  Future<AgoraToken> fetchToken({
    required String channelName,
    required bool asBroadcaster,
  }) async {
    final res = await supabase.functions.invoke(
      'agora-token',
      body: {
        'channelName': channelName,
        'role': asBroadcaster ? 'publisher' : 'subscriber',
      },
    );
    final data = res.data as Map<String, dynamic>;
    return AgoraToken(
      token: data['token'] as String,
      appId: data['appId'] as String,
      channelName: data['channelName'] as String,
      uid: data['uid'] as int,
    );
  }

  Future<void> release() {
    final engine = _engine;
    _engine = null;
    if (engine == null) return _releasing ?? Future<void>.value();
    final done = () async {
      await engine.leaveChannel();
      await engine.release();
    }();
    // ensureEngine only needs to know that it has finished, not whether it went well
    final tracked = done.then<void>((_) {}, onError: (Object _) {});
    _releasing = tracked;
    tracked.whenComplete(() {
      if (identical(_releasing, tracked)) _releasing = null;
    });
    return done;
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:agora_rtc_engine/agora_rtc_engine.dart' show AudioVolumeInfo;
import 'package:flutter/widgets.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../config/supabase_client.dart';
import '../core/media/device_performance.dart';
import '../core/network/room_link.dart';
import 'ar_filters.dart';
import 'beauty_filter.dart';
import 'webrtc_audio_options.dart';

/// A live room on the hosted LiveKit server ("MS cloud" / LiveCore), owner 2026-11-06. One [LiveKitSession] is one phone's connection to one room, from joining until [release].
///
/// WHY IT SPEAKS "AGORA": the three live screens decide who is talking, which seat a voice belongs to and who left by an Agora-style uid (`live_stream_seats.agora_uid`,
/// `live_streams.host_agora_uid`, `SeatSpeaking`). So that this server can sit next to Agora without rewriting any of that, every person on MS cloud gets a stable 32-bit number
/// worked out from their account id ([liveKitUidOf]); every phone works out the same number for the same person, the screens store and read it exactly like an Agora uid, and
/// this class reports volume, joins and leaves in Agora's shapes ([AudioVolumeInfo], uids), with this phone's own voice as uid 0 as Agora does.
///
/// WHAT IT DOES NOT DO (yet): PK battles (they move people between Agora channels), the local music mixer, the funny voice: those stay Agora-only (the beauty filter is the phone's own, lib/services/beauty_filter.dart, Android only since 2026-11-08), and the
/// screens hide them in an MS cloud room. See docs/STREAMING_SERVER_SWAP.md.

/// A stable, non-zero 32-bit number for [identity] (a Supabase user id): FNV-1a over its UTF-8 bytes, lower-cased. Zero is kept free because the volume reports use 0 for "this phone".
int liveKitUidOf(String identity) {
  var hash = 0x811C9DC5;
  for (final b in utf8.encode(identity.trim().toLowerCase())) {
    hash ^= b;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash == 0 ? 1 : hash;
}

/// One person LiveKit says is talking: who, whether it is this phone, and how loud (0 to 1).
typedef LiveKitSpeaker = ({String identity, bool isLocal, double level});

/// LiveKit's "active speakers" -> Agora's volume report. LiveKit already decided these people are speaking, so each one is reported comfortably above the screens' thresholds
/// (10 for another person, 25 for this phone); a louder voice just reports higher. An empty list means nobody is talking.
List<AudioVolumeInfo> volumeInfosFor(Iterable<LiveKitSpeaker> speakers) => [
      for (final s in speakers)
        AudioVolumeInfo(
          uid: s.isLocal ? 0 : liveKitUidOf(s.identity),
          volume: math.max(120, (s.level.clamp(0.0, 1.0) * 255).round()),
          vad: 1,
        ),
    ];

/// What the microphone does when a role change reconnects this phone. Becoming a speaker again keeps the person's OWN choice ([micWanted], the mute button), so somebody who muted
/// and is reconnected stays muted (it used to start with the microphone ON whatever the button said: the screen showed "muted" while the room heard the person). Leaving the seat
/// clears the choice: the next seat starts unmuted, which is what the screens ([_myMuted] is reset) and a new seat row in the database (`is_muted` false) both say.
({bool micOn, bool micWanted}) micAfterRoleChange({required bool asBroadcaster, required bool micWanted}) =>
    asBroadcaster ? (micOn: micWanted, micWanted: micWanted) : (micOn: false, micWanted: true);

/// What a person is told when the connection to an MS cloud room ends for [reason] (a `DisconnectReason` name). Never mentions the vendor.
String liveKitFailureMessage(String? reason) => switch (reason) {
      'duplicateIdentity' => 'You joined this live from another device.',
      'participantRemoved' => 'The host removed you from this live.',
      'roomDeleted' || 'roomClosed' => 'This live has ended.',
      'serverShutdown' || 'migration' => 'The live server is restarting. Please join again in a moment.',
      'joinFailure' || 'connectionTimeout' || 'signalClose' || 'disconnected' => 'Could not connect to the live. Check your internet and try again.',
      _ => 'The connection to the live was lost.',
    };

/// The answer of the `livekit-token` Edge Function.
@immutable
class LiveKitToken {
  const LiveKitToken({required this.token, required this.url, required this.identity});

  final String token;
  final String url;
  final String identity;

  /// Reads the function's JSON; a missing piece is an error, not a half token.
  factory LiveKitToken.fromJson(Object? json) {
    if (json is! Map) throw Exception('The live server gave no token');
    final token = json['token'];
    final url = json['url'];
    final identity = json['identity'];
    if (token is! String || token.isEmpty || url is! String || !url.startsWith('wss://') || identity is! String || identity.isEmpty) {
      throw Exception('The live server gave an unusable token');
    }
    return LiveKitToken(token: token, url: url, identity: identity);
  }
}

typedef LiveKitTokenFetcher = Future<LiveKitToken> Function({required String roomName, required bool publish});

/// Mints a token through the `livekit-token` function (staging: the same checks as `agora-token`: signed in, not banned, and only the host or a seat holder may publish).
Future<LiveKitToken> fetchLiveKitToken({required String roomName, required bool publish}) async {
  final res = await supabase.functions.invoke(
    'livekit-token',
    body: {'channelName': roomName, 'role': publish ? 'publisher' : 'subscriber'},
  );
  return LiveKitToken.fromJson(res.data);
}

/// What a screen wants to hear about, in Agora's terms.
class LiveKitEvents {
  const LiveKitEvents({
    this.onJoined,
    this.onUserJoined,
    this.onUserOffline,
    this.onVolume,
    this.onReconnecting,
    this.onFailed,
    this.onVideoChanged,
    this.onJoinedRoom,
    this.onMyLink,
    this.onHostLink,
  });

  /// How good THIS phone's connection to the media server is now (the server's own judgement of it): the screen turns it into the "Your internet is weak" notice.
  final void Function(LinkQuality quality)? onMyLink;

  /// How good the HOST's connection is, as the media server sees it (a viewer's screen: "The host's internet is weak").
  final void Function(LinkQuality quality)? onHostLink;

  /// Connected to a room; the argument is the room's name (the live's own, or a PK battle's `pk-{battleId}`). Called on every connect, so a screen that switches rooms
  /// for a battle learns which room it is in now (what Agora's `onJoinChannelSuccess` tells with the channel).
  final void Function(String room)? onJoinedRoom;

  /// Connected; the argument is this phone's own uid.
  final void Function(int localUid)? onJoined;

  /// Somebody else is in the room (also called once for each person already there when this phone connects).
  final void Function(int uid)? onUserJoined;
  final void Function(int uid)? onUserOffline;

  /// Who is talking (an empty list: nobody).
  final void Function(List<AudioVolumeInfo> speakers)? onVolume;
  final void Function(bool reconnecting)? onReconnecting;

  /// The connection ended for good (not because this phone left): a sentence for the person.
  final void Function(String message)? onFailed;

  /// A video picture appeared, went away or changed: rebuild what draws it.
  final VoidCallback? onVideoChanged;
}

class LiveKitSession {
  LiveKitSession._({
    required this.roomName,
    required this.audioOnly,
    required this.events,
    required this.hostIdentity,
    required LiveKitTokenFetcher fetchToken,
  })  : _currentRoom = roomName,
        _fetchToken = fetchToken;

  final String roomName;
  final bool audioOnly;
  final LiveKitEvents events;

  /// The room's host (their account id), so [hostVideo] picks the host's picture when several people publish.
  final String? hostIdentity;
  final LiveKitTokenFetcher _fetchToken;

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  bool _publisher = false;
  bool _closed = false;
  bool _frontCamera = true;
  String _identity = '';

  /// The room this phone is in now: [roomName] (the live's own), or a PK battle's shared room while a battle runs ([switchRoom]).
  String _currentRoom;
  String get currentRoom => _currentRoom;

  /// Whether the person wants their microphone on (the host's mute button). Kept so a room change (a PK battle) does not unmute somebody who muted.
  bool _micWanted = true;

  /// The beauty filter of this live (Android; lib/services/beauty_filter.dart). [_beautyWanted] is what the host chose; [_beautyTrackId] is the camera track the filter sits on
  /// (null until the host switches Beauty on for the first time: a live that never uses it never touches the filter).
  final BeautyFilter _beauty = BeautyFilter();
  BeautyParams _beautyWanted = BeautyParams.off;
  String? _beautyTrackId;

  static bool _initialised = false;
  static Future<void>? _releasing;

  /// This phone's own uid (what its voice is called in the volume reports of OTHER phones).
  int get localUid => liveKitUidOf(_identity);
  bool get isPublisher => _publisher;
  bool get connected => _room?.connectionState == lk.ConnectionState.connected;

  /// Connects to [roomName]. A host or seat holder passes [asBroadcaster] (the function refuses anyone who may not publish: that error is thrown as it is).
  static Future<LiveKitSession> start({
    required String roomName,
    required bool asBroadcaster,
    required bool audioOnly,
    String? hostIdentity,
    bool micOn = true,
    bool cameraOn = true,
    LiveKitEvents events = const LiveKitEvents(),
    @visibleForTesting LiveKitTokenFetcher? tokenFetcher,
  }) async {
    final closing = _releasing;
    if (closing != null) await closing; // one connection at a time, like the Agora engine
    await _initialiseOnce();
    final session = LiveKitSession._(
      roomName: roomName,
      audioOnly: audioOnly,
      events: events,
      hostIdentity: hostIdentity?.toLowerCase(),
      fetchToken: tokenFetcher ?? fetchLiveKitToken,
    );
    final token = await session._fetchToken(roomName: roomName, publish: asBroadcaster);
    await session._connect(token, asBroadcaster: asBroadcaster, micOn: micOn, cameraOn: cameraOn);
    return session;
  }

  /// Media volume (not call volume) unless the server switches the call audio mode on (echo fix B): the same choice the Agora engine makes with its game-streaming scenario, so a
  /// gift's own sound and music stay on the media slider. The video library starts ONCE per app run (the first start wins), so the switch is read here, when the first live opens.
  static Future<void> _initialiseOnce() async {
    if (_initialised) return;
    _initialised = true;
    try {
      // echo fixes (lib/services/webrtc_audio_options.dart): the video library's first start. A = the phone's built-in echo canceller off (default); B = call audio mode with the built-in
      // canceller on (server switch rtc_call_audio_mode). Each is a no-op on an iPhone or when the server says not to; at most one of them acts.
      await initialiseSoftwareEchoCancel();
      await initialiseCallAudioMode();
      // ignore: experimental_member_use
      await lk.LiveKitClient.initialize(initialAudioSessionOptions: audioSessionOptionsForLives());
    } catch (e) {
      debugPrint('LiveKit initialise: $e'); // connecting still works with the defaults
    }
  }

  Future<void> _connect(LiveKitToken token, {required bool asBroadcaster, required bool micOn, required bool cameraOn}) async {
    _identity = token.identity;
    _publisher = asBroadcaster;
    // 720 x 1280 at 24 fps on every phone but a budget phone in light mode, which sends 540 x 960 at 20 fps (cooler, and far less encoder work on a weak chip)
    final light = DevicePerformance.instance.light;
    final room = lk.Room(
      roomOptions: lk.RoomOptions(
        adaptiveStream: true,
        dynacast: true,
        // 24 fps looks the same on a phone-sized live and keeps the host's phone cooler (the same choice the Agora path makes)
        defaultCameraCaptureOptions: lk.CameraCaptureOptions(
          maxFrameRate: DevicePerformance.instance.hostVideo.fps.toDouble(),
          params: light ? lk.VideoParametersPresets.h540_169 : lk.VideoParametersPresets.h720_169,
        ),
      ),
    );
    final listener = room.createListener();
    listener
      ..on<lk.ActiveSpeakersChangedEvent>(_onSpeakers)
      ..on<lk.ParticipantConnectedEvent>((e) => events.onUserJoined?.call(liveKitUidOf(e.participant.identity)))
      ..on<lk.ParticipantDisconnectedEvent>((e) => events.onUserOffline?.call(liveKitUidOf(e.participant.identity)))
      ..on<lk.TrackSubscribedEvent>((_) => events.onVideoChanged?.call())
      ..on<lk.TrackUnsubscribedEvent>((_) => events.onVideoChanged?.call())
      ..on<lk.TrackMutedEvent>((_) => events.onVideoChanged?.call())
      ..on<lk.TrackUnmutedEvent>((_) => events.onVideoChanged?.call())
      ..on<lk.LocalTrackPublishedEvent>((_) {
        events.onVideoChanged?.call();
        _resyncBeauty(); // a new camera track (camera back on, camera switched) needs the filter put on it again
      })
      ..on<lk.LocalTrackUnpublishedEvent>((_) => events.onVideoChanged?.call())
      ..on<lk.ParticipantConnectionQualityUpdatedEvent>((e) {
        final q = linkFromLiveKit(e.connectionQuality.name);
        if (e.participant is lk.LocalParticipant) events.onMyLink?.call(q);
        if (hostIdentity != null && e.participant.identity.toLowerCase() == hostIdentity && e.participant is! lk.LocalParticipant) events.onHostLink?.call(q);
      })
      ..on<lk.RoomReconnectingEvent>((_) => events.onReconnecting?.call(true))
      ..on<lk.RoomReconnectedEvent>((_) => events.onReconnecting?.call(false))
      ..on<lk.RoomDisconnectedEvent>(_onDisconnected);
    _room = room;
    _listener = listener;
    await room.connect(token.url, token.token, connectOptions: const lk.ConnectOptions(autoSubscribe: true));
    if (_closed) return;
    // somebody who was already here does not trigger a "connected" event: tell the screen about each of them now
    for (final p in room.remoteParticipants.values) {
      events.onUserJoined?.call(liveKitUidOf(p.identity));
    }
    events.onJoined?.call(localUid);
    events.onJoinedRoom?.call(_currentRoom);
    if (asBroadcaster) {
      final me = room.localParticipant;
      if (micOn) await me?.setMicrophoneEnabled(true);
      if (cameraOn && !audioOnly) await me?.setCameraEnabled(true);
    }
    // people expect to hear a live out loud
    unawaited(setSpeaker(true));
    events.onVideoChanged?.call();
  }

  void _onSpeakers(lk.ActiveSpeakersChangedEvent e) {
    events.onVolume?.call(volumeInfosFor([
      for (final p in e.speakers) (identity: p.identity, isLocal: p is lk.LocalParticipant, level: p.audioLevel),
    ]));
  }

  void _onDisconnected(lk.RoomDisconnectedEvent e) {
    if (_closed || _switching) return; // this phone left (or is changing seat): not a failure
    events.onFailed?.call(liveKitFailureMessage(e.reason?.name));
  }

  bool _switching = false;

  /// Starts or stops publishing the microphone (a host's mic button; a seat holder who is muted). No-op for someone who may not publish.
  Future<void> setMicEnabled(bool on) async {
    _micWanted = on;
    if (!_publisher) return;
    await _room?.localParticipant?.setMicrophoneEnabled(on);
  }

  Future<void> setCameraEnabled(bool on) async {
    if (!_publisher || audioOnly) return;
    await _room?.localParticipant?.setCameraEnabled(on);
    events.onVideoChanged?.call();
    if (on) _resyncBeauty();
  }

  /// Front <-> back camera of the host.
  Future<void> switchCamera() async {
    final track = _localVideoTrack;
    if (track == null) return;
    final next = !_frontCamera;
    try {
      await track.setCameraPosition(next ? lk.CameraPosition.front : lk.CameraPosition.back);
      _frontCamera = next;
      _resyncBeauty(); // the switch made a new camera track
    } catch (e) {
      debugPrint('switchCamera: $e');
    }
  }

  Future<void> setSpeaker(bool on) async {
    try {
      await lk.AudioManager.instance.setSpeakerOutputPreferred(on);
    } catch (e) {
      debugPrint('setSpeaker: $e');
    }
  }

  /// A viewer who takes a seat may publish; a seat holder who loses it may not. MS cloud decides this by the TOKEN, so the phone gets a new one and reconnects (a blink of a second
  /// or two; Agora has a lighter way, this server does not). Does nothing when the role is already the wanted one.
  Future<void> switchRole({required bool asBroadcaster}) async {
    if (_closed || _publisher == asBroadcaster) return;
    final token = await _fetchToken(roomName: _currentRoom, publish: asBroadcaster);
    final mic = micAfterRoleChange(asBroadcaster: asBroadcaster, micWanted: _micWanted);
    _micWanted = mic.micWanted;
    _switching = true;
    try {
      await _teardownRoom();
      await _connect(token, asBroadcaster: asBroadcaster, micOn: mic.micOn, cameraOn: false);
    } finally {
      _switching = false;
    }
  }

  /// Moves this phone to another room of the same server and back: a PK battle's shared room (`pk-{battleId}`) while the battle runs, then the live's own room again
  /// (what `PkChannelSwitcher` does on Agora by leaving and joining a channel). A new token is asked for the room (the server decides who may publish there:
  /// `livekit-token` with battle_access.ts), the old room is left and the new one joined with [asBroadcaster] / [publishCamera]. The microphone stays as the person
  /// left it ([setMicEnabled]). Does nothing when this phone is already in [room] with that role. A viewer's role change inside a battle is this call again.
  Future<void> switchRoom(String room, {required bool asBroadcaster, bool publishCamera = false}) async {
    if (_closed || room.isEmpty) return;
    if (room == _currentRoom && asBroadcaster == _publisher) return;
    final token = await _fetchToken(roomName: room, publish: asBroadcaster);
    if (_closed) return;
    _switching = true;
    try {
      await _teardownRoom();
      _currentRoom = room;
      await _connect(token, asBroadcaster: asBroadcaster, micOn: _micWanted, cameraOn: publishCamera && !audioOnly);
    } finally {
      _switching = false;
    }
  }

  /// The picture [identity] (an account id) publishes in the room this phone is in, or null: this phone's own camera, or a host in a PK battle's shared room.
  lk.VideoTrack? videoOf(String identity) {
    final room = _room;
    if (room == null || identity.isEmpty) return null;
    final id = identity.toLowerCase();
    final me = room.localParticipant;
    if (me != null && me.identity.toLowerCase() == id) {
      for (final pub in me.videoTrackPublications) {
        if (pub.track != null && !pub.muted) return pub.track;
      }
      return null;
    }
    for (final p in room.remoteParticipants.values) {
      if (p.identity.toLowerCase() != id) continue;
      for (final pub in p.videoTrackPublications) {
        final t = pub.track;
        if (t != null && pub.subscribed && !pub.muted) return t;
      }
    }
    return null;
  }

  /// True when [identity] is this phone's own account.
  bool isLocalIdentity(String identity) => _identity.isNotEmpty && _identity.toLowerCase() == identity.toLowerCase();

  /// True when this phone can filter its camera in this live: a publisher in a VIDEO live, on a phone that has the filter (Android).
  bool get beautySupported => _publisher && !audioOnly && _beauty.supported;

  /// Sets the beauty levels (the host's Beauty panel). Returns false when the filter could not be put on the camera (not a host, no camera yet, not Android, or the filter switched
  /// itself off after repeated failures): the live goes out without it. With [BeautyParams.enabled] false the filter stays on the track at no cost.
  Future<bool> setBeauty(BeautyParams params) async {
    _beautyWanted = params.clamped;
    if (!beautySupported) return false;
    if (!_beautyWanted.wantsFilter && _beautyTrackId == null) return true; // never switched on: nothing to attach
    return _syncBeauty();
  }

  /// What the AR face filters are doing on the camera (off / loading / searching / tracking / failed), for the host's picker.
  Future<ArState> arStatus() => _beauty.arStatus();

  Future<bool> _syncBeauty() async {
    final id = _localVideoTrack?.mediaStreamTrack.id;
    if (id == null || id.isEmpty) return false;
    if (id != _beautyTrackId) {
      if (!await _beauty.attach(id)) return false;
      _beautyTrackId = id;
    }
    return _beauty.setParams(_beautyWanted);
  }

  /// A camera track came or changed: if Beauty is (or was) on, put the filter on the new one.
  void _resyncBeauty() {
    if (_closed || !beautySupported) return;
    if (!_beautyWanted.wantsFilter && _beautyTrackId == null) return;
    unawaited(_syncBeauty().catchError((Object _) => false));
  }

  lk.LocalVideoTrack? get _localVideoTrack {
    for (final pub in _room?.localParticipant?.videoTrackPublications ?? const <lk.LocalTrackPublication<lk.LocalVideoTrack>>[]) {
      final t = pub.track;
      if (t != null) return t;
    }
    return null;
  }

  /// This phone's own camera picture (the host's preview), or null.
  lk.VideoTrack? get localVideo {
    for (final pub in _room?.localParticipant?.videoTrackPublications ?? const <lk.LocalTrackPublication<lk.LocalVideoTrack>>[]) {
      if (pub.track != null && !pub.muted) return pub.track;
    }
    return null;
  }

  /// The picture of the host (else of anybody who is publishing video), or null while there is none.
  lk.VideoTrack? get hostVideo {
    final room = _room;
    if (room == null) return null;
    lk.VideoTrack? any;
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.videoTrackPublications) {
        final t = pub.track;
        if (t == null || !pub.subscribed || pub.muted) continue;
        if (hostIdentity != null && p.identity.toLowerCase() == hostIdentity) return t;
        any ??= t;
      }
    }
    return any;
  }

  /// A draw-ready widget for [track] filling its box (cover), mirrored when it is this phone's front camera.
  Widget video(lk.VideoTrack track, {bool mirror = false}) => lk.VideoTrackRenderer(
        track,
        fit: lk.VideoViewFit.cover,
        mirrorMode: mirror ? lk.VideoViewMirrorMode.mirror : lk.VideoViewMirrorMode.off,
      );

  bool get frontCamera => _frontCamera;

  Future<void> _teardownRoom() async {
    final room = _room;
    final listener = _listener;
    _room = null;
    _listener = null;
    if (_beautyTrackId != null) {
      _beautyTrackId = null;
      unawaited(_beauty.detach());
    }
    try {
      await listener?.dispose();
    } catch (_) {}
    try {
      await room?.disconnect();
    } catch (_) {}
    try {
      await room?.dispose();
    } catch (_) {}
  }

  /// Leaves the room and frees everything. Safe to call twice. A following [start] waits for this to finish.
  Future<void> release() {
    if (_closed) return _releasing ?? Future<void>.value();
    _closed = true;
    final done = _teardownRoom();
    final tracked = done.then<void>((_) {}, onError: (Object _) {});
    _releasing = tracked;
    tracked.whenComplete(() {
      if (identical(_releasing, tracked)) _releasing = null;
    });
    return done;
  }
}

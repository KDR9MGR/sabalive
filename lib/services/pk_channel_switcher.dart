import 'dart:async';
import 'dart:math' as math;

import 'package:agora_rtc_engine/agora_rtc_engine.dart';

import 'agora_service.dart';

typedef AgoraChannelSwitch =
    Future<void> Function(RtcEngine engine, {required String newChannelName, required bool asBroadcaster, required bool publishCamera});

/// The same move on MS cloud: leave the room this phone is in and join [room] (a battle's `pk-{id}`, or the live's own).
typedef PkRoomMove = Future<void> Function(String room, {required bool asBroadcaster, required bool publishCamera});

/// Moves a live's audio to a PK battle's shared Agora channel (or, on MS cloud, its shared ROOM: [PkChannelSwitcher.room]) while the battle runs, and back to the live's own channel when it ends.
///
/// Agora has no lighter way to change channel than leave + rejoin, and everybody in both rooms does it (the hosts, the seat guests, the
/// audience), so the screens call [sync] with what the [PkBattleController] says and this class makes sure each phone ends up in the
/// right channel exactly once, even if the answers arrive quickly one after another.
class PkChannelSwitcher {
  PkChannelSwitcher({
    required RtcEngine? Function() engine,
    required this.ownChannel,
    required this.broadcaster,
    this.publishCamera,
    this.stagger = false,
    this.onError,
    AgoraChannelSwitch? switcher,
  })  : _ready = (() => engine() != null),
        _move = ((channel, {required asBroadcaster, required publishCamera}) =>
            (switcher ?? _viaAgoraService)(engine()!, newChannelName: channel, asBroadcaster: asBroadcaster, publishCamera: publishCamera));

  /// The MS cloud version (a live on LiveKit): [ready] is true once this phone is connected, [switchTo] leaves its room and joins another
  /// (`LiveKitSession.switchRoom`). Everything else is the same as on Agora: who publishes, the camera, the stagger, one switch after the other.
  PkChannelSwitcher.room({
    required bool Function() ready,
    required PkRoomMove switchTo,
    required this.ownChannel,
    required this.broadcaster,
    this.publishCamera,
    this.stagger = false,
    this.onError,
  })  : _ready = ready,
        _move = switchTo;

  /// Is this phone connected (the engine has joined / the MS cloud room is up)? A switch is never started before that.
  final bool Function() _ready;

  /// Leaves the room this phone is in and joins the given one.
  final PkRoomMove _move;

  /// The live's own channel (the stream id).
  final String ownChannel;

  /// Does this phone publish audio? The host and (in an audio live) a guest on a seat do; a plain listener does not. The argument is
  /// true for the battle's channel, false for the live's own: in a VIDEO battle the guests only listen.
  final bool Function(bool inBattle) broadcaster;

  /// Does this phone publish its camera? Only a video live's host (in both channels). Null = never.
  final bool Function(bool inBattle)? publishCamera;

  /// Listeners spread their switch over about 1.5 s, so a room of hundreds does not ask for a token in the same second.
  final bool stagger;
  final void Function(Object error)? onError;
  final math.Random _random = math.Random();

  late String _target = ownChannel;
  Future<void> _last = Future<void>.value();

  /// The channel this phone is in, null until its first join has succeeded. A switch is never started before that: the first join
  /// is still on its way and would land in the old channel after it (a viewer who opens a room in the middle of a battle).
  String? _at;

  /// Is this phone in a battle's shared channel right now (not the live's own)?
  bool get inSharedChannel => _at != null && _at != ownChannel;

  /// The phone is in the right channel but its role changed (a viewer was just seated, or left a seat, during a battle): join the same
  /// channel again with the role [broadcaster] says now. Outside a battle there is nothing to do: the screen changes the role itself.
  Future<void> reapply() {
    _last = _last.then((_) async {
      final at = _at;
      if (!_ready() || at == null || at == ownChannel) return;
      try {
        await _move(at, asBroadcaster: broadcaster(true), publishCamera: publishCamera?.call(true) ?? false);
      } catch (error) {
        onError?.call(error);
      }
    });
    return _last;
  }

  /// Call from the screen's `onJoinChannelSuccess` with the channel that was joined (the first join, and every later one).
  void markJoined(String channel) {
    _at = channel;
    if (_target != channel) _last = _last.then((_) => _go(_target)); // the battle was already on when we got in
  }

  static Future<void> _viaAgoraService(RtcEngine engine,
          {required String newChannelName, required bool asBroadcaster, required bool publishCamera}) =>
      AgoraService.instance.switchChannel(engine, newChannelName: newChannelName, asBroadcaster: asBroadcaster, publishCamera: publishCamera);

  /// [sharedChannel] = the battle's channel while it is live, null otherwise (back to the live's own channel).
  Future<void> sync(String? sharedChannel) {
    final target = sharedChannel ?? ownChannel;
    if (_target == target) return _last;
    _target = target;
    // one switch after the other: a quick "joined, then over" must not run two leave + rejoin at once
    _last = _last.then((_) => _go(target));
    return _last;
  }

  Future<void> _go(String target) async {
    // not joined yet (markJoined will come back), already there, or a newer answer already replaced this one
    if (!_ready() || _at == null || _at == target || _target != target) return;
    if (stagger) {
      await Future<void>.delayed(Duration(milliseconds: _random.nextInt(1500)));
      if (_target != target) return;
    }
    try {
      final inBattle = target != ownChannel;
      await _move(
        target,
        asBroadcaster: broadcaster(inBattle),
        publishCamera: publishCamera?.call(inBattle) ?? false,
      );
      _at = target;
    } catch (error) {
      onError?.call(error);
    }
  }
}

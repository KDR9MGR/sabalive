import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../config/feature_flags.dart';
import '../../data/pk_battles_repository.dart';
import '../../data/live_hearts_repository.dart';
import '../../data/notice_feed.dart';
import '../../services/pk_channel_switcher.dart';
import '../../services/crash_reporting.dart';
import '../../state/pk_battle_controller.dart';
import '../../config/supabase_client.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/send_failure.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/share_links.dart';
import '../../core/utils/share_sheet.dart';
import '../../core/utils/viewer_list_sheet.dart';
import '../../core/utils/viewer_picker_sheet.dart';
import '../../core/widgets/app_avatar.dart';
import '../../core/network/room_link.dart';
import '../../core/widgets/connection_banner.dart';
import '../../services/agora_link.dart';
import '../../core/widgets/keyboard_lift.dart';
import '../../data/live_emojis_repository.dart';
import '../../data/level_banner_images.dart';
import '../../data/models.dart';
import '../../data/profile_cache.dart';
import '../../state/room_moderation.dart';
import '../../data/social_repository.dart';
import '../../router/app_nav.dart';
import '../../services/agora_errors.dart';
import '../../services/ar_filters.dart';
import '../../services/auto_natural_look.dart';
import '../../services/beauty_filter.dart';
import '../../services/beauty_looks.dart';
import '../../services/agora_service.dart';
import '../../services/livekit_music_engine.dart';
import '../../services/livekit_session.dart';
import '../../services/local_music_service.dart';
import '../../data/store_repository.dart';
import '../../state/active_live_session_controller.dart';
import '../../state/blocks_controller.dart';
import '../../state/live_streams_controller.dart';
import '../../state/wallet_controller.dart';
import '../../theme/app_colors.dart';
import '../messages/messages_screen.dart';
import 'seat_move.dart';
import 'widgets/ar_filter_picker.dart';
import 'widgets/beauty_looks_row.dart';
import 'widgets/chat_composer.dart';
import 'widgets/room_admins_sheet.dart';
import 'widgets/emote_overlay.dart';
import 'widgets/room_effect.dart';
import 'widgets/room_hearts.dart';
import 'widgets/room_skin_sheet.dart';
import 'widgets/user_actions_sheet.dart';
import 'widgets/wave_colors.dart';
import 'widgets/gift_sheet.dart';
import 'widgets/live_emoji_sheet.dart';
import 'widgets/live_chat_bubble.dart';
import 'widgets/room_chat_state.dart';
import 'widgets/lucky_box_badge.dart';
import 'widgets/music_sheet.dart';
import 'widgets/live_minimized_bubble.dart';
import 'widgets/seat_room.dart';
import 'widgets/cp_seats.dart';
import 'widgets/seat_snapshot.dart';
import 'widgets/seat_speaking.dart';
import 'widgets/speaking_waves.dart';
import 'widgets/pk_battle_arena.dart';
import 'widgets/pk_battle_widgets.dart';
import 'widgets/stream_diamonds.dart';
import 'widgets/room_effect_tool.dart';
import 'widgets/tool_grid.dart';
import '../../core/i18n/text.dart';

/// Host's own broadcast view — real Agora publish + real Realtime chat tied
/// to the [LiveStream] row created just before this screen was pushed.
/// [audioOnly] flips it to a voice room with guest seats instead of camera.
class LiveBroadcastScreen extends StatefulWidget {
  const LiveBroadcastScreen({
    super.key,
    required this.stream,
    this.token,
    this.audioOnly = false,
    this.openPk = false,
  });
  final LiveStream stream;

  /// The Agora token (null when the live is on MS cloud, which mints its own inside [LiveKitSession]).
  final AgoraToken? token;
  final bool audioOnly;

  /// Go Live -> PK: open the PK invite sheet as soon as the room is up.
  final bool openPk;

  @override
  State<LiveBroadcastScreen> createState() => _LiveBroadcastScreenState();
}

class _LiveBroadcastScreenState extends State<LiveBroadcastScreen>
    with WidgetsBindingObserver {
  RtcEngine? _engine;

  /// The connection when this live is on MS cloud (`widget.stream.rtcProvider`); null for an Agora live. Exactly one of [_engine] and [_lk] is ever set.
  LiveKitSession? _lk;
  bool get _onLiveKit => widget.stream.onLiveKit;
  int _viewers = 0;
  // The PK battle layer (audio lives, while PK is switched on). Null = no PK here.
  PkBattleController? _pk;
  PkChannelSwitcher? _pkSwitcher;
  // video PK: the split screen is on while a battle counts down or runs; the hosts' video uids in the shared channel
  bool _pkStage = false;
  final Set<int> _pkUids = {};
  final List<LiveChatLine> _chat = [];
  RealtimeChannel? _chatChannel;
  RealtimeChannel? _viewerChannel;
  String? _error;
  bool _reconnecting = false;
  String? _connectionFailure;

  final _input = TextEditingController();
  final FocusNode _chatFocus = FocusNode();
  // who may moderate this live (the host, and the host's room admins) and whose chat is off
  late final RoomModeration _mod = RoomModeration(
    streamId: widget.stream.id,
    hostId: widget.stream.host.id,
    myId: supabase.auth.currentUser?.id,
  );
  Timer? _ticker;
  // a notifier, so the once-a-second tick repaints just the clock pill, not the whole screen
  final _elapsed = ValueNotifier<Duration>(Duration.zero);
  // The stream's own start time, so the timer is always "now minus start" — it
  // can't restart, drift, or fall behind while the app is in the background.
  late final DateTime _startedAt = widget.stream.startedAt ?? DateTime.now();
  bool _micMuted = false;
  bool _speakerOn = true;

  // Beauty — real Agora clear_vision filter (see AgoraService.setBeautyEffect),
  // not just a UI toggle. Defaults chosen as a mild, natural-looking preset
  // for the moment someone first turns it on — 0 on every slider would mean
  // "on" but invisible, which reads as broken.
  bool _beautyOn = false;
  double _beautySmooth = 0.5;
  double _beautyWhiten = 0.3;
  double _beautyRedness = 0.1;
  double _beautySharpness = 0.1;
  // A "look" (Natural, Glow, Rosy, Golden, Studio; lib/services/beauty_looks.dart) fills the four sliders above with its preset and adds a colour stage in the phone's
  // own filter, so it exists on MS cloud lives only (Agora's filter has no colour stage). The strength scales the whole look.
  BeautyLook? _beautyLook;
  double _beautyStrength = kDefaultLookStrength;
  // An AR face filter (hearts, a crown, a halo ...; lib/services/ar_filters.dart) drawn on the host's face inside the video by the phone's own filter: MS cloud lives only.
  // It works whether or not Beauty is on.
  String? _arFilter;
  // Picking an AR filter brings the Natural look by itself (never over a choice of the host): see AutoNaturalLook.
  final AutoNaturalLook _autoLook = AutoNaturalLook();
  ({double smooth, double whiten, double redness, double sharpness})? _autoSaved;

  // Seat controls — real and synced everywhere (live_stream_seats /
  // live_streams.seat_count / locked_seats). Video mode shows seats too now
  // (a slim strip, not the full backdrop) but has no add/remove UI — only
  // audio rooms let the host resize the room.
  late int _seatCount = widget.stream.seatCount;

  /// The two couple (CP) seats are on (seats 24 and 25, above the grid). The host switches them with [_toggleCpSeats].
  bool _cpSeats = false;
  bool _cpBusy = false;
  Set<int> _lockedSeats = {};
  final Map<int, AppUser> _seatOccupants = {};
  final Set<int> _mutedSeats = {};
  // who is talking right now (Agora volume reports mapped back to seats)
  final _speaking = SeatSpeaking();
  Set<int> _speakingSeats = {};
  bool _hostSpeaking = false;
  late final StreamDiamonds _diamonds =
      StreamDiamonds(widget.stream.id, onChanged: () {
        if (mounted) setState(() {});
      });
  /// The sum of everybody's hearts in this live (viewers tap; the host sees the number and the hearts float for the host too).
  late final RoomHearts _heartsCtl = RoomHearts(
    streamId: widget.stream.id,
    api: isRealId(widget.stream.id) ? const SupabaseLiveHeartsApi() : null,
    meId: supabase.auth.currentUser?.id,
  );
  RealtimeChannel? _seatsChannel;

  /// Bumped whenever a seat changes hands, so a profile lookup that finishes late cannot paint the
  /// previous occupant over the current one.
  final Map<int, int> _seatGen = {};
  /// Counts seats that changed hands (a Realtime insert or delete): lets a seat read that was already in flight
  /// notice it is out of date (see _reconcileSeats).
  int _seatChanges = 0;
  int _bumpSeat(int seat) {
    _seatChanges++;
    return _seatGen[seat] = (_seatGen[seat] ?? 0) + 1;
  }

  /// Seats whose guest's Agora connection ended (they quit or dropped) -> that guest's id. Hidden at
  /// once instead of waiting for the server to sweep the seat; shown again if they reconnect.
  final Map<int, String> _goneSeats = {};

  void _hideGoneSeat(int uid) {
    final seat = _speaking.seatOfUid(uid);
    if (seat == null || !mounted) return;
    final occupant = _seatOccupants[seat];
    if (occupant == null || occupant.id == widget.stream.host.id) return;
    setState(() {
      _goneSeats[seat] = occupant.id;
      _seatOccupants.remove(seat);
      _mutedSeats.remove(seat);
      _speakingSeats = {..._speakingSeats}..remove(seat);
    });
  }

  void _showBackSeat(int uid) {
    final seat = _speaking.seatOfUid(uid);
    if (seat != null && _goneSeats.remove(seat) != null) unawaited(_reconcileSeats());
  }

  // Video-only: empty seats are host-approval-gated (same request_pk_seat/
  // approve_pk_seat_request flow PK battles use), so viewers can't just
  // self-serve claim one the way audio-room guests still can.
  final List<({String requestId, AppUser requester})> _pendingSeatRequests = [];
  RealtimeChannel? _seatRequestsChannel;

  Timer? _heartbeat;

  late final ActiveLiveSessionController _session;

  @override
  void initState() {
    super.initState();
    CrashReporting.key('screen', 'broadcast');
    CrashReporting.log('opened own live (hosting) ${widget.stream.id}');
    // For didPopRoute() below — this screen is mounted by the app-root
    // overlay in app.dart, not pushed as a Navigator route, so there's no
    // ModalRoute for the usual PopScope/BackButtonListener mechanisms to
    // attach to. WidgetsBindingObserver.didPopRoute() intercepts the
    // system back button/gesture at the binding level instead, independent
    // of Route nesting.
    WidgetsBinding.instance.addObserver(this);
    _session = context.read<ActiveLiveSessionController>()..backHandler = _end;
    if (widget.audioOnly) _diamonds.start();
    unawaited(_heartsCtl.start());
    // Keeps the screen (and the Agora publish + heartbeat timers) from
    // being suspended by a display timeout mid-broadcast — that was
    // dropping the whole stream for every viewer, not just this device.
    WakelockPlus.enable().catchError((_) {});
    _join();
    _subscribeChat();
    _loadSeatLockState();
    _subscribeViewerCount();
    _mod.addListener(() {
      if (mounted) setState(() {});
    });
    unawaited(_mod.start());
    _subscribeSeats();
    if (!widget.audioOnly) _subscribeSeatRequests();
    // PK battles move people between Agora channels: an MS cloud live has none yet
    _startPk(); // on MS cloud too: the battle moves everybody between rooms (PkChannelSwitcher.room)
    if (widget.audioOnly) {
      // Audio rooms no longer give the host a seat of their own outside the
      // numbered grid — the host just occupies seat 1 like anyone else,
      // and can move to any other open seat via the seat menu below.
      // Shown immediately (before the claim RPC even lands) so the host
      // sees themself seated the instant the room opens, not after a
      // round trip through the server and back via Realtime.
      _seatOccupants[1] = widget.stream.host;
      _autoClaimHostSeat();
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        final d = DateTime.now().difference(_startedAt);
        _elapsed.value = d.isNegative ? Duration.zero : d;
      }
    });
    // Keeps the stream row from being auto-ended as stale while this
    // screen is genuinely up and broadcasting.
    final liveStreams = context.read<LiveStreamsController>();
    _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
      liveStreams.heartbeat(widget.stream.id);
      // BUG FIX: this never existed before — in an audio room the host
      // occupies a real live_stream_seats row (seat 1) same as any guest,
      // but nothing ever refreshed its last_heartbeat_at. Every audio
      // broadcast's own host seat went stale and got swept by
      // finalize_stale_presence ~90-150s in, every single time (not an
      // intermittent network thing like the viewer-side bug — this one
      // was 100% guaranteed since the call was simply missing).
      if (widget.audioOnly) {
        supabase
            .rpc('heartbeat_seat', params: {'p_stream_id': widget.stream.id})
            .catchError((e) => debugPrint('host heartbeat_seat failed: $e'));
      }
    });
  }


  // ---- what the connection reports, whichever server it comes from (Agora's handler and the MS cloud adapter both call these)

  void _onVolume(List<AudioVolumeInfo> speakers) {
    if (_onLiveKit) _bindLiveKitSeats();
    final next = _speaking.seatsFor(
      speakers,
      occupants: _seatOccupants,
      hostId: widget.stream.host.id,
      mySeat: [for (final e in _seatOccupants.entries) if (e.value.id == widget.stream.host.id) e.key].firstOrNull,
      meMuted: _micMuted,
    );
    final hostNow = _speaking.hostTalking(
      speakers,
      iAmHost: true,
      meMuted: _micMuted,
    );
    // somebody is talking whose seat this phone has no Agora uid for yet: read the seats again
    if (_speaking.needsSeatRefresh()) unawaited(_reconcileSeats());
    if (mounted && (!SeatSpeaking.same(next, _speakingSeats) || hostNow != _hostSpeaking)) {
      setState(() {
        _speakingSeats = next;
        _hostSpeaking = hostNow;
      });
    }
  }

  /// On MS cloud everybody's uid is worked out from their account id, so a guest's seat is known without waiting for the seat row to carry it.
  void _bindLiveKitSeats() {
    for (final e in _seatOccupants.entries) {
      if (e.value.id != widget.stream.host.id) _speaking.bindSeat(e.key, liveKitUidOf(e.value.id));
    }
    _speaking.hostUid = liveKitUidOf(widget.stream.host.id);
  }

  /// The live on MS cloud: connect as the host and publish the microphone (and the camera in a video live).
  Future<void> _joinLiveKit() async {
    try {
      final session = await LiveKitSession.start(
        roomName: widget.stream.id,
        asBroadcaster: true,
        audioOnly: widget.audioOnly,
        hostIdentity: widget.stream.host.id,
        events: LiveKitEvents(
          // viewers tell the host from a guest on a seat by this uid, exactly as they do with an Agora uid
          onJoined: (uid) {
            supabase
                .rpc('set_host_agora_uid', params: {'p_stream_id': widget.stream.id, 'p_uid': uid})
                .catchError((e) {
              debugPrint('set_host_agora_uid failed: $e');
            });
          },
          // which room this phone is in now: the live's own, or a PK battle's (the switcher must know, as it does from Agora's onJoinChannelSuccess)
          onJoinedRoom: (room) => _pkSwitcher?.markJoined(room),
          onVolume: _onVolume,
          onUserJoined: (uid) {
            _bindLiveKitSeats();
            _showBackSeat(uid);
          },
          onUserOffline: (uid) {
            _bindLiveKitSeats();
            _hideGoneSeat(uid);
          },
          // my own camera picture appeared or changed
          onVideoChanged: () {
            if (mounted) setState(() {});
          },
          onMyLink: (q) {
            if (mounted) _link.mine(q);
          },
          onReconnecting: (r) {
            if (mounted) setState(() => _reconnecting = r);
          },
          onFailed: (message) {
            if (!mounted) return;
            setState(() {
              _connectionFailure = message;
              _error = message;
            });
          },
        ),
      );
      if (!mounted) {
        unawaited(session.release());
        return;
      }
      setState(() => _lk = session);
      // the first connect reported its room before this screen held the session, so a battle that was already on could not switch yet: say it again now
      _pkSwitcher?.markJoined(session.currentRoom);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _join() async {
    if (_onLiveKit) return _joinLiveKit();
    final token = widget.token;
    if (token == null) {
      if (mounted) setState(() => _error = 'This live has no connection token');
      return;
    }
    try {
      final engine = await AgoraService.instance.ensureEngine();
      engine.registerEventHandler(
        RtcEngineEventHandler(
          onAudioVolumeIndication: (connection, speakers, speakerNumber, totalVolume) => _onVolume(speakers),
          // A guest on a seat leaving (or dropping) frees their seat on this screen now, not when
          // the server sweeps it. Agora only reports people who were publishing.
          onUserOffline: (connection, remoteUid, reason) {
            _hideGoneSeat(remoteUid);
            _pkUserGone(remoteUid);
          },
          onUserJoined: (connection, remoteUid, elapsed) {
            _showBackSeat(remoteUid);
            _pkUserSeen(remoteUid);
          },
          onError: (err, msg) {
            if (mounted) setState(() => _error = agoraErrorMessage(err, msg));
          },
          onNetworkQuality: (connection, remoteUid, txQuality, rxQuality) {
            if (mounted && remoteUid == 0) _link.mine(linkOfAgora(txQuality, rxQuality));
          },
          onConnectionStateChanged: (connection, state, reason) {
            CrashReporting.log('connection: $state / $reason');
            if (!mounted) return;
            setState(() {
              _reconnecting =
                  state == ConnectionStateType.connectionStateReconnecting;
              _connectionFailure =
                  state == ConnectionStateType.connectionStateFailed
                      ? agoraFailureMessage(reason)
                      : null;
            });
          },
          // Persist the host's actual assigned uid so viewers can tell
          // them apart from a seat-holder who also becomes a broadcaster
          // in this same channel — onUserJoined alone no longer uniquely
          // identifies "the host" once more than one broadcaster can join.
          onJoinChannelSuccess: (connection, elapsed) {
            _pkSwitcher?.markJoined(connection.channelId ?? '');
            final uid = connection.localUid;
            if (uid != null) {
              supabase
                  .rpc(
                    'set_host_agora_uid',
                    params: {'p_stream_id': widget.stream.id, 'p_uid': uid},
                  )
                  .catchError((e) {
                    debugPrint('set_host_agora_uid failed: $e');
                  });
            }
          },
        ),
      );
      AgoraService.instance.registerAutoTokenRenewal(
        engine,
        channelName: token.channelName,
        asBroadcaster: true,
      );
      if (widget.audioOnly) {
        await engine.enableLocalVideo(false);
      } else {
        await engine.startPreview();
      }
      await engine.enableAudioVolumeIndication(
        interval: 300,
        smooth: 3,
        reportVad: true,
      );
      await engine.joinChannel(
        token: token.token,
        channelId: token.channelName,
        uid: token.uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          // Left implicit, these default to "on" per Agora's docs, but that
          // default has already proven unreliable on this SDK build for the
          // audience's autoSubscribe flags (see watch_live_screen.dart) —
          // explicit here too, since this is the actual camera/mic publish
          // every viewer depends on.
          publishCameraTrack: !widget.audioOnly,
          publishMicrophoneTrack: true,
        ),
      );
      if (mounted) setState(() => _engine = engine);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  void _subscribeChat() {
    _chatChannel = supabase
        .channel('live-chat-${widget.stream.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_chat_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'live_stream_id',
            value: widget.stream.id,
          ),
          callback: (payload) => _appendChatRow(payload.newRecord),
        )
        .subscribe();
  }

  /// One-time fetch of the stream's actual current lock/seat-count state.
  /// Without this, `_lockedSeats`/`_seatCount` start from whatever
  /// `widget.stream` happened to hold at navigation time (often stale/empty)
  /// and only self-correct once some *other* live_streams update happens to
  /// fire — so re-entering this screen with seats already locked would
  /// wrongly show them unlocked until then.
  Future<void> _loadSeatLockState() async {
    final row = await readStreamRow(widget.stream.id, 'locked_seats, seat_count, room_skin_item_id, pinned_notice, chat_cleared_at');
    if (row == null || !mounted) return;
    unawaited(_applySkin(row['room_skin_item_id'] as String?));
    final locked = row['locked_seats'] as List?;
    final seatCount = row['seat_count'] as int?;
    _room.apply(row, initial: true);
    setState(() {
      if (locked != null) _lockedSeats = locked.cast<int>().toSet();
      if (seatCount != null) _seatCount = seatCount;
      final cp = row['cp_seats'];
      if (cp is bool) _cpSeats = cp;
    });
  }

  Future<void> _applySkin(String? itemId) async {
    String? url;
    try {
      url = await StoreRepository().assetUrlFor(itemId);
    } catch (_) {
      return; // keep whatever is showing
    }
    if (mounted && url != _skinUrl) setState(() => _skinUrl = url);
  }

  /// Viewer count comes from the DB, not Agora's onUserJoined/onUserOffline
  /// — Agora's Live Broadcasting profile doesn't report audience-role joins
  /// to other participants (by design, for scale to large audiences), so
  /// those callbacks never actually fired for real viewers. Each watch
  /// screen logs its own presence via join_live_stream/leave_live_stream,
  /// and a trigger keeps live_streams.viewer_count accurate from that.
  void _subscribeViewerCount() {
    _viewerChannel = supabase
        .channel('live-viewers-${widget.stream.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_streams',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.stream.id,
          ),
          callback: (payload) {
            final count = payload.newRecord['viewer_count'] as int?;
            final locked = payload.newRecord['locked_seats'] as List?;
            final seatCount = payload.newRecord['seat_count'] as int?;
            final cp = payload.newRecord['cp_seats'];
            if (!mounted) return;
            // the host equipped / removed a room skin
            if (payload.newRecord.containsKey('room_skin_item_id')) {
              unawaited(
                _applySkin(payload.newRecord['room_skin_item_id'] as String?),
              );
            }
            final cleared = _room.apply(payload.newRecord);
            setState(() {
              if (cleared) _chat.clear();
              if (count != null) _viewers = count;
              if (locked != null) {
                _lockedSeats = locked.cast<int>().toSet();
              }
              if (seatCount != null) _seatCount = seatCount;
              if (cp is bool) _cpSeats = cp;
            });
          },
        )
        .subscribe();
  }

  /// Live seat occupancy — who's actually sitting where, kept in sync across
  /// the host and every viewer via the same live_stream_seats row set.
  Timer? _seatSyncTimer;
  bool _sittingHostDown = false;

  /// Re-read the seats on a timer (see SeatSnapshot for why Realtime alone isn't
  /// enough) and make sure the host is on a seat in an audio room.
  void _startSeatSync() {
    _seatSyncTimer?.cancel();
    _seatSyncTimer = Timer.periodic(
      kHostSeatSyncEvery,
      (_) => unawaited(_reconcileSeats()),
    );
  }

  Future<void> _reconcileSeats({bool retry = true}) async {
    if (!mounted) return;
    final changesBefore = _seatChanges;
    final snap = await fetchSeatSnapshot(widget.stream.id);
    if (snap == null || !mounted) return;
    // A seat changed hands while this read was on its way, so it may already be out of date: applying it would
    // make that seat flicker out and back in. Skip it and look again shortly (the periodic read is the net).
    if (_seatChanges != changesBefore) {
      if (retry) Timer(const Duration(milliseconds: 1200), () => unawaited(_reconcileSeats(retry: false)));
      return;
    }
    final occupants = Map<int, AppUser>.of(snap.occupants);
    // hidden-because-gone seats stay hidden only while the same guest is still on them
    _goneSeats.removeWhere((seat, id) => occupants[seat]?.id != id);
    for (final seat in _goneSeats.keys) {
      occupants.remove(seat);
    }
    setState(() {
      for (final seat in _seatOccupants.keys) {
        if (!occupants.containsKey(seat)) {
          _speaking.unbindSeat(seat);
          _bumpSeat(seat);
        }
      }
      _seatOccupants
        ..clear()
        ..addAll(occupants);
      _mutedSeats
        ..clear()
        ..addAll(snap.muted);
      for (final e in snap.agoraUids.entries) {
        if (occupants.containsKey(e.key) || _goneSeats.containsKey(e.key)) {
          _speaking.bindSeat(e.key, e.value);
        }
      }
      if (snap.locked != null) _lockedSeats = snap.locked!;
      if (snap.seatCount != null) _seatCount = snap.seatCount!;
      if (snap.cpSeats != null) _cpSeats = snap.cpSeats!;
    });
    if (widget.audioOnly && snap.seatOf(widget.stream.host.id) == null) {
      unawaited(_sitHostDown(snap));
    }
  }

  /// The host of an audio room always has a seat. If theirs was freed (a lapse in
  /// heartbeats, a clean-up) and a guest has since taken seat 1, any free seat will do —
  /// the host must never be missing from their own room.
  Future<void> _sitHostDown(SeatSnapshot snap) async {
    if (_sittingHostDown) return;
    _sittingHostDown = true;
    try {
      // look again first: the opening claim may simply not have landed when the
      // snapshot was read, and claiming a second seat would move the host
      var fresh = await fetchSeatSnapshot(widget.stream.id) ?? snap;
      final hostId = widget.stream.host.id;
      final count = snap.seatCount ?? _seatCount;
      // with couple seats on, the host's place is the left one (seat 24): try it first
      if (fresh.cpSeats ?? _cpSeats) {
        if (fresh.seatOf(hostId) == null && !fresh.occupants.containsKey(kCpSeatLeft)) {
          try {
            await supabase.rpc(claimSeatRpc(kCpSeatLeft), params: {'p_stream_id': widget.stream.id, 'p_seat': kCpSeatLeft});
            await supabase.rpc('heartbeat_seat', params: {'p_stream_id': widget.stream.id});
          } catch (_) {
            fresh = await fetchSeatSnapshot(widget.stream.id) ?? fresh;
          }
        }
      }
      for (var seat = 1; seat <= count && fresh.seatOf(hostId) == null; seat++) {
        final locked = fresh.locked ?? _lockedSeats;
        if (fresh.occupants.containsKey(seat) || locked.contains(seat)) continue;
        try {
          await supabase.rpc(
            'claim_seat',
            params: {'p_stream_id': widget.stream.id, 'p_seat': seat},
          );
          await supabase.rpc(
            'heartbeat_seat',
            params: {'p_stream_id': widget.stream.id},
          );
          break;
        } catch (_) {
          // someone just took it (or it was ours all along) — look again, then move on
          fresh = await fetchSeatSnapshot(widget.stream.id) ?? fresh;
        }
      }
    } finally {
      _sittingHostDown = false;
    }
    if (mounted) unawaited(_reconcileSeats());
  }

  Future<void> _subscribeSeats() async {
    final rows = await supabase
        .from('live_stream_seats')
        .select(
          'seat_number, is_muted, agora_uid, profiles!live_stream_seats_occupant_id_fkey(*)',
        )
        .eq('live_stream_id', widget.stream.id);
    if (mounted) {
      setState(() {
        for (final r in rows as List) {
          final profileRow = r['profiles'] as Map<String, dynamic>?;
          if (profileRow != null) {
            final seat = r['seat_number'] as int;
            _speaking.bindSeat(seat, r['agora_uid'] as int?);
            _seatOccupants[seat] = AppUser.fromRow(profileRow);
            if (r['is_muted'] as bool? ?? false) _mutedSeats.add(seat);
          }
        }
      });
    }
    _seatsChannel = supabase
        .channel('live-seats-${widget.stream.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_stream_seats',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'live_stream_id',
            value: widget.stream.id,
          ),
          callback: (payload) async {
            final seat = payload.newRecord['seat_number'] as int;
            final occupantId = payload.newRecord['occupant_id'] as String;
            _speaking.bindSeat(seat, payload.newRecord['agora_uid'] as int?);
            // the host moved to another seat (claim_seat deletes the old row and inserts a new one that starts unmuted): if the microphone is muted, the new row must say so too,
            // or everybody's seat grid shows the host as live while the phone says muted (owner, 2026-11-18)
            final hostSeatMuted = widget.audioOnly && seatNeedsMuteSync(occupantIsMe: occupantId == widget.stream.host.id, iAmMuted: _micMuted);
            if (hostSeatMuted) unawaited(_carryMuteToSeat(seat));
            final gen = _bumpSeat(seat);
            _goneSeats.remove(seat);
            final profileRow = await ProfileCache.instance.get(occupantId);
            // the seat changed hands (or emptied) while the profile was on its way
            if (!mounted || profileRow == null || _seatGen[seat] != gen) return;
            setState(() {
              _seatOccupants[seat] = AppUser.fromRow(profileRow);
              if (!hostSeatMuted) _mutedSeats.remove(seat);
            });
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_stream_seats',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'live_stream_id',
            value: widget.stream.id,
          ),
          callback: (payload) {
            final seat = payload.newRecord['seat_number'] as int?;
            final muted = payload.newRecord['is_muted'] as bool?;
            final seatUid = payload.newRecord['agora_uid'] as int?;
            if (seat != null && seatUid != null) _speaking.bindSeat(seat, seatUid);
            // heartbeat_seat touches this same row every ~30s (it's a plain
            // UPDATE on last_heartbeat_at) and Postgres always broadcasts
            // the full row, so this callback fires constantly for every
            // seated person even when is_muted hasn't actually changed —
            // skip the rebuild entirely when nothing observable did.
            if (mounted &&
                seat != null &&
                muted != null &&
                muted != _mutedSeats.contains(seat)) {
              setState(() {
                if (muted) {
                  _mutedSeats.add(seat);
                } else {
                  _mutedSeats.remove(seat);
                }
              });
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'live_stream_seats',
          // Realtime can't filter DELETE events (a filtered listener silently never fires),
          // so this listens to every seat delete and keeps only this room's.
          callback: (payload) {
            if (payload.oldRecord['live_stream_id'] != widget.stream.id) return;
            final seat = payload.oldRecord['seat_number'] as int?;
            if (seat != null) {
              _speaking.unbindSeat(seat);
              _bumpSeat(seat);
              _goneSeats.remove(seat);
            }
            if (mounted && seat != null) {
              setState(() {
                _seatOccupants.remove(seat);
                _mutedSeats.remove(seat);
              });
            }
          },
        )
        .subscribe((status, [error]) {
          // the live data link (seats): a drop that lasts is told to the host as an internet problem (RoomLink)
          if (mounted) _link.server(up: status == RealtimeSubscribeStatus.subscribed);
          // a (re)connected channel replays nothing it missed — read the seats again
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(_reconcileSeats());
          }
        });
    _startSeatSync();
  }

  /// Pending "may I have a seat?" requests for this video stream — mirrors
  /// pk_battle_screen.dart's own _subscribeSeatRequests exactly, reusing the
  /// same pk_seat_requests table/RPCs (a seat request isn't a PK-specific
  /// thing, just host-approval-gated seating, same as PK's own side).
  Future<void> _subscribeSeatRequests() async {
    if (_subscribingRequests || _seatRequestsChannel != null) return;
    _subscribingRequests = true;
    try {
      await _subscribeSeatRequestsNow();
    } finally {
      _subscribingRequests = false;
    }
  }

  Future<void> _subscribeSeatRequestsNow() async {
    Future<void> load() async {
      final rows =
          (await supabase
                      .from('pk_seat_requests')
                      .select(
                        'id, profiles!pk_seat_requests_requester_id_fkey(*)',
                      )
                      .eq('live_stream_id', widget.stream.id)
                      .eq('status', 'pending')
                  as List)
              .cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _pendingSeatRequests
          ..clear()
          ..addAll([
            for (final r in rows)
              if (r['profiles'] != null)
                (
                  requestId: r['id'] as String,
                  requester: AppUser.fromRow(
                    r['profiles'] as Map<String, dynamic>,
                  ),
                ),
          ]);
      });
    }

    await load();
    _seatRequestsChannel = supabase
        .channel('live-seatreqs-${widget.stream.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pk_seat_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'live_stream_id',
            value: widget.stream.id,
          ),
          callback: (_) => load(),
        )
        .subscribe();
  }

  Future<void> _autoClaimHostSeat() async {
    try {
      // a room that already has couple seats (the host came back to it) keeps its host on the left one: seat 1 would pull them off it
      if (await fetchCpSeatsOn(widget.stream.id)) {
        if (mounted) {
          setState(() {
            _cpSeats = true;
            _seatOccupants.remove(1);
            _seatOccupants[kCpSeatLeft] = widget.stream.host;
          });
        }
        await supabase.rpc(claimSeatRpc(kCpSeatLeft), params: {'p_stream_id': widget.stream.id, 'p_seat': kCpSeatLeft});
        await supabase.rpc('heartbeat_seat', params: {'p_stream_id': widget.stream.id});
        return;
      }
      await supabase.rpc(
        'claim_seat',
        params: {'p_stream_id': widget.stream.id, 'p_seat': 1},
      );
      // Narrows the window before the periodic heartbeat's next (up to
      // 30s-away) tick has to land cleanly — see the fix in initState.
      await supabase.rpc(
        'heartbeat_seat',
        params: {'p_stream_id': widget.stream.id},
      );
    } catch (e) {
      debugPrint('auto-claim host seat failed: $e');
    }
  }

  int? _firstEmptySeat() {
    for (var i = 1; i <= _seatCount; i++) {
      if (!_seatOccupants.containsKey(i) && !_lockedSeats.contains(i)) return i;
    }
    return null;
  }

  // Removes the request from _pendingSeatRequests immediately on success
  // rather than waiting for the Realtime round-trip back through
  // _subscribeSeatRequests — the request sheet is a separate StatefulBuilder
  // route, not part of this State's own widget tree, so a plain setState()
  // here (paired with the sheet's own setSheetState call) is what actually
  // makes the badge count and the open sheet agree immediately.
  Future<void> _approveSeatRequest(String requestId, int seat) async {
    try {
      await supabase.rpc(
        'approve_pk_seat_request',
        params: {'p_request_id': requestId, 'p_seat': seat},
      );
      if (mounted) {
        setState(
          () =>
              _pendingSeatRequests.removeWhere((r) => r.requestId == requestId),
        );
      }
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    }
  }

  Future<void> _declineSeatRequest(String requestId) async {
    try {
      await supabase.rpc(
        'decline_pk_seat_request',
        params: {'p_request_id': requestId},
      );
      if (mounted) {
        setState(
          () =>
              _pendingSeatRequests.removeWhere((r) => r.requestId == requestId),
        );
      }
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    }
  }

  late final _effects = RoomEffectController(levelImageFor: LevelBannerImages.instance.charmImage, prewarmNotices: true, noticeFeed: NoticeFeed.instance.stream);
  final _emotes = EmoteController();
  final _link = RoomLink(); // what the host is told about the internet (weak connection, no internet)
  final _room = RoomChatState();
  String? _skinUrl;

  Future<void> _appendChatRow(Map<String, dynamic> row) async {
    final senderId = row['sender_id'] as String;
    final profileRow = await ProfileCache.instance.get(senderId);
    final sender = profileRow != null
        ? AppUser.fromRow(profileRow)
        : AppUser(id: senderId, name: 'Someone', username: '@user');
    if (!mounted) return;
    if (row['kind'] == 'gift') _diamonds.onGift();
    // A gift or an entry from a viewer: play it on screen, not just as a line.
    unawaited(
      _effects.handleRow(
        row,
        meId: supabase.auth.currentUser?.id,
        senderName: sender.name,
        sender: sender,
        giftById: context.read<WalletController>().giftById,
        loadItems: StoreRepository().itemsByIds,
      ),
    );
    // someone the user blocked: no chat line
    if (BlocksController.instance.isBlocked(senderId)) return;
    // an emote from someone with a picture circle on this screen (a seat; in a video live also the host's own
    // name pill) plays over it, and ALSO stays a chat line ("Name 😀", like a gift)
    _emotes.handleRow(
      row,
      hasCircle: (id) => (!widget.audioOnly && id == widget.stream.host.id) || _seatOccupants.values.any((u) => u.id == id),
    );
    setState(() {
      _chat.add(
        LiveChatLine(
          sender,
          chatTextOf(row['body'] as String),
          gift: row['kind'] == 'gift',
          system: row['kind'] == 'system',
          pinned: row['pinned'] as bool? ?? false,
          stickerUrl: row['kind'] == 'sticker'
              ? row['sticker_url'] as String?
              : null,
        ),
      );
    });
  }

  /// Emoji / GIF picker — its contents are managed from the admin panel. A
  /// plain emoji goes out as a normal chat message; a GIF as its own message.
  Future<void> _openQuickEmoji() async {
    final picked = await showLiveEmojiSheet(context);
    if (picked == null || !mounted) return;
    if (picked.isGif) {
      try {
        await LiveEmojisRepository().sendGif(widget.stream.id, picked.id);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
      return;
    }
    final emoji = picked.emoji;
    if (emoji == null || emoji.trim().isEmpty) return;
    await _sendChat(reaction: emoji);
  }

  /// Sends the composer's text; [reaction] (an emoji picked in the emoji sheet) is sent as a marked chat row instead and leaves what the host was typing alone.
  Future<void> _sendChat({String? reaction}) async {
    final text = reaction != null ? reactionBody(reaction) : _input.text.trim();
    if (text.trim().isEmpty) return;
    if (reaction == null) _input.clear();
    final me = supabase.auth.currentUser;
    try {
      await supabase.from('live_chat_messages').insert({
        'live_stream_id': widget.stream.id,
        'sender_id': me?.id,
        'body': text,
        'kind': 'text',
      });
      // The insert lands back via the live-chat Realtime subscription
      // (_appendChatRow), which appends it to _chat — no local echo here,
      // or it would show twice.
    } catch (e) {
      if (!mounted) return;
      // a message the internet did not let through is given back to the host (their box was cleared when they tapped send) and can be tapped again
      VoidCallback? retry;
      if (reaction != null) {
        retry = () => _sendChat(reaction: reaction);
      } else if (isNetworkError(e) && _input.text.isEmpty) {
        _input.text = text;
        retry = _sendChat;
      }
      showSendFailure(context, e, onRetry: retry);
    }
  }

  @override
  void dispose() {
    CrashReporting.log('left own live (hosting)');
    CrashReporting.key('screen', 'none');
    WidgetsBinding.instance.removeObserver(this);
    if (_session.backHandler == _end) _session.backHandler = null;
    _diamonds.dispose();
    _heartsCtl.dispose();
    _music?.dispose();
    WakelockPlus.disable().catchError((_) {});
    _ticker?.cancel();
    _elapsed.dispose();
    _heartbeat?.cancel();
    _input.dispose();
    _chatFocus.dispose();
    _mod.dispose();
    _effects.dispose();
    _emotes.dispose();
    _link.dispose();
    _chatChannel?.unsubscribe();
    _viewerChannel?.unsubscribe();
    _seatSyncTimer?.cancel();
    _seatsChannel?.unsubscribe();
    _seatRequestsChannel?.unsubscribe();
    _pk?.removeListener(_pkStageChanged);
    _pk?.dispose();
    AgoraService.instance.release();
    _lk?.release();
    super.dispose();
  }


  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // back from the background: the PK battle may have moved on while this phone heard nothing
    if (state == AppLifecycleState.resumed) unawaited(_pk?.refresh(resync: true));
    if (state == AppLifecycleState.resumed) unawaited(_reconcileSeats());
  }

  /// "Minimize" is hidden while already minimized (tapping the bubble's own
  /// X) — offering to minimize what's already minimized was confusing.
  Future<void> _end() async {
    final session = context.read<ActiveLiveSessionController>();
    final choice = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.bgElevated,
        title: const Text('End live stream?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_pk?.phase == PkPhase.live) ...[
              const Text('A PK battle is on: if you end now, the other host wins.'),
              const SizedBox(height: 10),
            ],
            Text('You streamed for ${_fmt(_elapsed.value)} to $_viewers viewer${_viewers == 1 ? '' : 's'}.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'keep'),
            child: const Text('Keep going'),
          ),
          if (!session.isMinimized)
            TextButton(
              onPressed: () => Navigator.pop(context, 'minimize'),
              child: const Text('Minimize'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'end'),
            child: const Text('End', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'minimize') {
      session.minimize();
      return;
    }
    if (choice != 'end') return;
    try {
      await context.read<LiveStreamsController>().endStream(widget.stream.id);
    } catch (_) {
      /* row may be gone; ending locally matters more */
    }
    // Ends the session slot — the root overlay (app.dart) stops building
    // this widget, which is what actually triggers dispose() (and all the
    // real cleanup above) now that this isn't a pushed route to pop.
    session.end();
  }

  static String _fmt(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String get _roomIdLabel => 'Room ID: ${shortDisplayId(widget.stream.id)}';

  void _snack(String msg) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
  );

  void _soon(String what) => _snack('$what — coming soon');

  /// The PK battle layer: audio lives only (video PK comes later), while PK is switched on. A new battle controller follows this live's
  /// battle rows, moves the audio to the battle's shared channel and back, and tells the server this live can be invited.
  void _startPk() {
    final enabled = widget.audioOnly ? FeatureFlags.pkLayerEnabled : FeatureFlags.pkVideoEnabled;
    if (!enabled || !isRealId(widget.stream.id)) return;
    final api = PkBattlesRepository();
    void failed(Object e) {
      if (mounted) _snack(friendlyError(e));
    }
    _pkSwitcher = _onLiveKit
        // MS cloud: the same move, between rooms (the battle's `pk-{id}` and this live's own)
        ? PkChannelSwitcher.room(
            ready: () => _lk?.connected ?? false,
            switchTo: (room, {required asBroadcaster, required publishCamera}) =>
                _lk!.switchRoom(room, asBroadcaster: asBroadcaster, publishCamera: publishCamera),
            ownChannel: widget.stream.id,
            broadcaster: (_) => true,
            publishCamera: widget.audioOnly ? null : (_) => true,
            onError: failed,
          )
        : PkChannelSwitcher(
            engine: () => _engine,
            ownChannel: widget.stream.id,
            broadcaster: (_) => true,
            publishCamera: widget.audioOnly ? null : (_) => true, // a video host keeps its camera on in the battle channel
            onError: failed,
          );
    final pk = _pk = PkBattleController(
      api: api,
      streamId: widget.stream.id,
      myHostId: widget.stream.host.id,
      onChannel: (channel) {
        unawaited(_pkSwitcher!.sync(channel));
        if (!widget.audioOnly && !_onLiveKit) {
          // video PK on Agora: send the small second stream for the battle (viewers take that one for both halves; MS cloud adapts by itself)
          final e = _engine;
          if (e != null) unawaited(AgoraService.instance.setBattleDualStream(e, on: channel != null));
        }
      },
    );
    if (!widget.audioOnly) pk.addListener(_pkStageChanged);
    unawaited(pk.start());
    // opponents must be on a build that can answer an invite: this live says so
    unawaited(api.setReady(widget.stream.id, true).catchError((_) {}));
    if (widget.openPk) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showPkInviteSheet(context, pk);
      });
    }
  }

  /// Guest seat requests are for VIDEO lives only. Audio rooms and audio PK have no requests: anyone takes a free seat at once.
  bool _subscribingRequests = false;

  /// Add seat / Remove seat during a battle: one at a time, between 4 and 8 seats (the host and up to seven guests).
  Future<void> _changePkSeats({required bool more}) async {
    final previous = _seatCount;
    final next = pkNextSeatCount(previous, more: more);
    if (next == previous) return;
    if (!more) {
      final above = _seatOccupants.keys.where((seat) => seat > next).toList()..sort();
      if (above.isNotEmpty) {
        _snack('Someone is sitting on seat ${above.last}');
        return;
      }
    }
    setState(() => _seatCount = next);
    try {
      await supabase.rpc(setSeatCountRpc(cpSeats: _cpSeats), params: {'p_stream_id': widget.stream.id, 'p_count': next});
    } catch (e) {
      if (mounted) {
        setState(() => _seatCount = previous);
        _snack(friendlyError(e));
      }
    }
  }

  /// Video PK: the split screen is on from the countdown until the battle is over.
  void _pkStageChanged() {
    final phase = _pk?.phase;
    final on = phase == PkPhase.countdown || phase == PkPhase.live;
    if (on != _pkStage && mounted) {
      setState(() {
        _pkStage = on;
        if (!on) _pkUids.clear();
      });
    }
  }

  void _pkUserSeen(int uid) {
    if (!_pkStage || !_pkUids.add(uid) || !mounted) return;
    setState(() {});
  }

  void _pkUserGone(int uid) {
    if (_pkUids.remove(uid) && mounted) setState(() {});
  }

  /// The two videos side by side: my camera, and the opponent host's once they have joined the shared channel.
  /// The host's own camera picture on MS cloud (mirrored for the front camera, like a mirror), black until the camera starts.
  Widget _liveKitPreview(LiveKitSession lk) {
    final track = lk.localVideo;
    if (track == null) return const ColoredBox(color: Colors.black);
    return lk.video(track, mirror: lk.frontCamera);
  }

  /// Video PK on MS cloud: my camera on the left and the opponent host's picture on the right, both from the shared room. Rebuilt whenever the battle changes
  /// (the opponent's profile arrives after the battle starts) and, through [onVideoChanged], whenever a picture appears or goes.
  Widget _liveKitPkStage(LiveKitSession lk) {
    final pk = _pk!;
    return ListenableBuilder(
      listenable: pk,
      builder: (context, _) {
        final theirId = pk.opponent?.id;
        final mine = lk.videoOf(widget.stream.host.id);
        final theirs = theirId == null ? null : lk.videoOf(theirId);
        return PkVideoBackdrop(
          child: Padding(
            padding: pkVideoStagePadding(context),
            child: PkVideoStage(
              controller: pk,
              me: widget.stream.host,
              left: mine == null ? const PkVideoWaiting() : lk.video(mine, mirror: lk.frontCamera),
              right: theirs == null ? const PkVideoWaiting() : lk.video(theirs),
            ),
          ),
        );
      },
    );
  }

  Widget _pkVideoStage() {
    final engine = _engine!;
    final pk = _pk!;
    final channel = pk.battle?.agoraChannel;
    final opponentUid = _pkUids.isEmpty ? null : _pkUids.first;
    // the stage sits on the PK gradient (set in the panel), not on plain black
    return PkVideoBackdrop(
      child: Padding(
        padding: pkVideoStagePadding(context),
        child: PkVideoStage(
          controller: pk,
          me: widget.stream.host,
          left: AgoraVideoView(
            key: const ValueKey('pk-local-video'),
            controller: VideoViewController(rtcEngine: engine, canvas: const VideoCanvas(uid: 0)),
          ),
          right: opponentUid == null || channel == null
              ? const PkVideoWaiting()
              : AgoraVideoView(
                  key: ValueKey('pk-remote-video-$opponentUid'),
                  controller: VideoViewController.remote(
                    rtcEngine: engine,
                    canvas: VideoCanvas(uid: opponentUid),
                    connection: RtcConnection(channelId: channel),
                  ),
                ),
        ),
      ),
    );
  }

  /// Invite PK (tab 0) / Random PK (tab 1) in the Tools sheet.
  void _pkFromHere(int tab) {
    final pk = _pk;
    if (pk != null && pk.inBattle) {
      _snack('A PK battle is already on'); // one battle at a time: a second invite would only be refused
    } else if (pk != null) {
      showPkInviteSheet(context, pk, initialTab: tab);
    } else if (!FeatureFlags.pkBattleEnabled) {
      _soon('PK battles');
    } else if (!widget.audioOnly) {
      _snack('Video PK is coming soon');
    } else {
      _snack('Start a PK from Go Live: choose the PK tab'); // the old PK screens are the fallback (pk_layer off)
    }
  }

  /// The host's new seat row starts unmuted; the microphone is muted, so the row is told (the phone itself stays muted through the move).
  Future<void> _carryMuteToSeat(int seat) async {
    if (mounted) setState(() => _mutedSeats.add(seat));
    try {
      await supabase.rpc('set_seat_mute', params: {'p_stream_id': widget.stream.id, 'p_muted': true});
    } catch (e) {
      debugPrint('carry mute to seat $seat failed: $e');
    }
  }

  Future<void> _toggleMic() async {
    setState(() => _micMuted = !_micMuted);
    try {
      final lk = _lk;
      if (lk != null) {
        await lk.setMicEnabled(!_micMuted);
      } else {
        await _engine?.muteLocalAudioStream(_micMuted);
      }
    } catch (_) {}
    // Audio rooms: the host occupies a numbered seat like anyone else, so
    // their own mute needs to update that seat's is_muted too — otherwise
    // everyone else's seat shows the mic-off badge when muted, but the
    // host's own seat never did, since this only ever touched the local
    // Agora stream, never the DB flag the seat grid actually renders from.
    if (widget.audioOnly) {
      int? mySeat;
      for (final entry in _seatOccupants.entries) {
        if (entry.value.id == widget.stream.host.id) {
          mySeat = entry.key;
          break;
        }
      }
      if (mySeat case final seat?) {
        setState(() {
          if (_micMuted) {
            _mutedSeats.add(seat);
          } else {
            _mutedSeats.remove(seat);
          }
        });
      }
      try {
        await supabase.rpc(
          'set_seat_mute',
          params: {'p_stream_id': widget.stream.id, 'p_muted': _micMuted},
        );
      } catch (_) {}
    }
  }

  Future<void> _toggleSpeaker() async {
    setState(() => _speakerOn = !_speakerOn);
    try {
      final lk = _lk;
      if (lk != null) {
        await lk.setSpeaker(_speakerOn);
      } else {
        await _engine?.setEnableSpeakerphone(_speakerOn);
      }
    } catch (_) {}
  }

  /// Tells the host once that the filter did not start (a slider moves many times; one notice is enough).
  bool _beautyWarned = false;

  Future<void> _applyBeauty() async {
    if (_onLiveKit) {
      // MS cloud has no filter of its own: the phone's GPU filter (lib/services/beauty_filter.dart) smooths the camera before it is sent
      final ok = await _lk?.setBeauty(BeautyParams(
            enabled: _beautyOn,
            smooth: _beautySmooth,
            whiten: _beautyWhiten,
            redness: _beautyRedness,
            sharpness: _beautySharpness,
            look: _beautyLook,
            strength: _beautyStrength,
            arFilter: _arFilter,
          )) ??
          false;
      if (!ok && (_beautyOn || _arFilter != null) && mounted && !_beautyWarned) {
        _beautyWarned = true;
        _snack('The beauty filter could not start on this phone');
      }
      return;
    }
    final engine = _engine;
    if (engine == null) return;
    await AgoraService.instance.setBeautyEffect(
      engine,
      enabled: _beautyOn,
      options: BeautyOptions(
        lighteningContrastLevel: LighteningContrastLevel.lighteningContrastNormal,
        smoothnessLevel: _beautySmooth,
        lighteningLevel: _beautyWhiten,
        rednessLevel: _beautyRedness,
        sharpnessLevel: _beautySharpness,
      ),
    );
  }

  /// Puts the four sliders where the chosen look sets them at the current strength (the host may move them by hand afterwards).
  void _fillSlidersFromLook() {
    final look = _beautyLook;
    if (look == null) return;
    final levels = look.levels(_beautyStrength);
    _beautySmooth = levels.smooth;
    _beautyWhiten = levels.whiten;
    _beautyRedness = levels.redness;
    _beautySharpness = levels.sharpness;
  }

  /// The AR filter changed: the Natural look comes with the first one (and goes with it), unless the host has made their own Beauty choice.
  void _onArFilterPicked(String? id) {
    final step = _autoLook.onArFilterChanged(previous: _arFilter, next: id, beautyOn: _beautyOn, chosenLook: _beautyLook);
    _arFilter = id;
    switch (step) {
      case AutoLookStep.apply:
        _autoSaved = (smooth: _beautySmooth, whiten: _beautyWhiten, redness: _beautyRedness, sharpness: _beautySharpness);
        _beautyLook = AutoNaturalLook.look;
        _beautyStrength = AutoNaturalLook.strength;
        _beautyOn = true;
        _fillSlidersFromLook();
      case AutoLookStep.revert:
        final saved = _autoSaved;
        if (saved != null) {
          _beautySmooth = saved.smooth;
          _beautyWhiten = saved.whiten;
          _beautyRedness = saved.redness;
          _beautySharpness = saved.sharpness;
        }
        _autoSaved = null;
        _beautyLook = null;
        _beautyStrength = kDefaultLookStrength;
        _beautyOn = false;
      case AutoLookStep.none:
        break;
    }
  }

  Future<void> _openBeautyPanel() async {
    // MS cloud lives have the phone's own filter on Android; an iPhone's MS cloud live does not have one yet
    if (_onLiveKit && !(_lk?.beautySupported ?? false)) {
      _snack('The beauty filter is not available in this live yet');
      return;
    }
    var tab = 0; // 0 = Beauty, 1 = AR filters (MS cloud lives only)
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (context, setSheetState) {
          Widget tabButton(String label, int index) {
            final on = tab == index;
            return Expanded(
              child: GestureDetector(
                key: ValueKey('beauty-tab-$index'),
                onTap: () => setSheetState(() => tab = index),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    gradient: on ? AppColors.primaryGradient : null,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: on ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            );
          }

          Future<void> apply() async {
            setSheetState(() {});
            setState(() {});
            await _applyBeauty();
          }

          Widget slider(String label, double value, ValueChanged<double> onChanged) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Slider(
                  value: value,
                  onChanged: _beautyOn
                      ? (v) {
                          _autoLook.hostTouchedBeauty();
                          onChanged(v);
                          apply();
                        }
                      : null,
                  activeColor: AppColors.primaryBright,
                ),
              ],
            );
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_onLiveKit) ...[
                    Row(children: [tabButton('Beauty', 0), const SizedBox(width: 8), tabButton('AR filters', 1)]),
                    const SizedBox(height: 14),
                  ],
                  if (_onLiveKit && tab == 1)
                    ArFilterPicker(
                      selected: _arFilter,
                      onPick: (id) {
                        _onArFilterPicked(id);
                        apply();
                      },
                      statusLoader: () => _lk?.arStatus() ?? Future.value(ArState.off),
                    )
                  else ...[
                  Row(
                    children: [
                      const Text(
                        'Beauty',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const Spacer(),
                      Switch(
                        value: _beautyOn,
                        activeThumbColor: AppColors.primaryBright,
                        onChanged: (v) {
                          _autoLook.hostTouchedBeauty();
                          _beautyOn = v;
                          apply();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_onLiveKit) ...[
                    BeautyLooksRow(
                      selected: _beautyLook,
                      strength: _beautyStrength,
                      onPick: (look) {
                        _autoLook.hostTouchedBeauty();
                        _beautyLook = look;
                        if (look != null) {
                          _beautyOn = true; // choosing a look switches the filter on: a look that does nothing reads as broken
                          _fillSlidersFromLook();
                        }
                        apply();
                      },
                      onStrength: (v) {
                        _autoLook.hostTouchedBeauty();
                        _beautyStrength = v;
                        _fillSlidersFromLook();
                        apply();
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  slider('Smooth', _beautySmooth, (v) => _beautySmooth = v),
                  slider('Whiten', _beautyWhiten, (v) => _beautyWhiten = v),
                  slider('Redness', _beautyRedness, (v) => _beautyRedness = v),
                  slider('Sharpen', _beautySharpness, (v) => _beautySharpness = v),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────────────────── Tools sheet
  Future<void> _openTools() async {
    final tools = <ToolSpec>[
      // The PK entry points inside a live (audio and video). They stay visible; they become the real Invite / Random PK
      // (the PK battle layer, see HANDOFF.md) and until then only point to Go Live -> PK, or say "coming soon" while PK is off.
      // on iOS only where PK really works (the App Store refuses a tool that only says "coming soon")
      if (FeatureFlags.pkToolsVisible(audioOnly: widget.audioOnly)) ...[
        ToolSpec(
          Icons.bolt_rounded,
          'Invite PK',
          const Color(0xFFFF7A45),
          () => _pkFromHere(0),
        ),
        ToolSpec(
          Icons.casino_rounded,
          'Random PK',
          const Color(0xFFFF5C5C),
          () => _pkFromHere(1),
        ),
      ],
      if (_pk?.phase == PkPhase.live && _pk!.amHost)
        ToolSpec(Icons.stop_circle_outlined, 'End PK', AppColors.danger, () => confirmEndPk(context, _pk!)),
      if (FeatureFlags.gamesEntryVisible) ToolSpec(
        Icons.sports_esports_rounded,
        'Games',
        AppColors.primaryBright,
        () => AppNav.games(context),
      ),
      if (FeatureFlags.walletEntriesVisible) ToolSpec(
        Icons.savings_rounded,
        'Coin Bag',
        AppColors.gold,
        () => AppNav.wallet(context),
      ),
      // Songs from the phone: the host of an audio room or a video live.
      ToolSpec(
        Icons.music_note_rounded,
        'Play music',
        AppColors.pink,
        _openMusic,
      ),
      if (FeatureFlags.comingSoonVisible)
        ToolSpec(
          Icons.campaign_rounded,
          'Funny voice',
          AppColors.magenta,
          () => _soon('Voice effects'),
        ),
      if (!FeatureFlags.iosCoreOnly) ToolSpec(
        Icons.wallpaper_rounded,
        'Room skin',
        const Color(0xFF2DD4BF),
        () {
          if (widget.audioOnly) {
            showRoomSkinSheet(context);
          } else {
            _snack('Room skins are for audio rooms');
          }
        },
      ),
      ToolSpec(
        Icons.ios_share_rounded,
        'Share',
        AppColors.diamond,
        _shareStream,
      ),
      if (FeatureFlags.directMessagesVisible) ToolSpec(Icons.inbox_rounded, 'Inbox', const Color(0xFF818CF8), () {
        AppNav.open(context, const MessagesScreen());
      }),
      ToolSpec(
        Icons.settings_voice_rounded,
        'Voice Control',
        const Color(0xFF34D399),
        () {
          _toggleMic();
          _snack(_micMuted ? 'Microphone muted' : 'Microphone on');
        },
      ),
      ToolSpec(Icons.volume_up_rounded, 'Speaker', AppColors.success, () {
        _toggleSpeaker();
        _snack(_speakerOn ? 'Speaker on' : 'Speaker off');
      }),
      // audio and video lives: mutes the sound of gift effects on THIS phone (a microphone near the speaker would send it back into the live)
      roomEffectToolSpec(context, say: _snack),
      ToolSpec(
        Icons.assignment_rounded,
        'Notice',
        AppColors.goldDeep,
        _editNotice,
      ),
      // audio and video lives: the host picks up to 5 room admins who share the moderation tools
      if (_mod.serverHasModeration)
        ToolSpec(
          Icons.shield_rounded,
          'Room admins',
          AppColors.gold,
          () => showRoomAdminsSheet(context, moderation: _mod, streamId: widget.stream.id),
        ),
      ToolSpec(
        Icons.speaker_notes_off_rounded,
        'Clear chat',
        const Color(0xFFFB923C),
        _clearChat,
      ),
      ToolSpec(
        Icons.block_rounded,
        'Block viewer',
        AppColors.danger,
        _blockViewer,
      ),
    ];

    await showToolGridSheet(context, title: 'Tools', tools: tools);
  }

  /// Gifting targets a seated participant — only people actually on a seat
  /// are real enough participants to gift, per Rey's scoping. Who it goes to
  /// (one seated person, or everyone via "All") is now picked inside the
  /// gift sheet itself via its avatar row, not a separate picker step.
  /// Everyone worth gifting: the host themself plus anyone currently
  /// seated, deduped by id. Previously only seated guests were offered —
  /// a video host (who, unlike audio, doesn't auto-occupy a seat) had no
  /// way to gift themselves at all. Matches the same helper on the
  /// viewer screens.
  List<AppUser> _giftRecipients() {
    final byId = <String, AppUser>{widget.stream.host.id: widget.stream.host};
    for (final u in _seatOccupants.values) {
      byId[u.id] = u;
    }
    return byId.values.toList();
  }

  Future<void> _pickGift() async {
    final choice = await showGiftSheet(
      context,
      hostName: widget.stream.host.name,
      recipients: pkGiftSheetRecipients(_giftRecipients(), _pk),
    );
    if (choice == null || !mounted) return;
    final pk = _pk;
    final pkSide = pk == null
        ? null
        : pkGiftSideFor(
            pk,
            recipientId: choice.recipient?.id,
            myHostId: widget.stream.host.id,
            sendToAll: choice.sendToAll,
          );
    if (pk != null && pkSide != null) {
      // a gift to either host of a battle counts for that host's side (the other host is a recipient in the sheet)
      final side = await sendPkGift(context, pk, choice.gift, choice.quantity, to: pkSide);
      if (side != null && mounted) {
        _effects.enqueue(
          RoomEffect.gift(
            gift: choice.gift,
            senderName: 'You',
            senderId: supabase.auth.currentUser?.id,
            count: choice.quantity,
            playSound: senderHearsOwnGift(micOpen: true), // the host's microphone is open
          ),
        );
      }
      return;
    }
    if (choice.sendToAll) {
      // One server action for everyone and the whole quantity (send_gift_to_all_v2): charged up front (price x people x quantity, which the gift sheet shows
      // on its button), one chat line "sent 10x <gift> to 5 people".
      await _sendGiftToAll(choice.gift, quantity: choice.quantity);
      return;
    }
    final recipient = choice.recipient;
    if (recipient == null) return;
    await _sendGift(choice.gift, recipient, quantity: choice.quantity);
  }

  Future<void> _sendGiftToAll(Gift gift, {int quantity = 1}) async {
    final wallet = context.read<WalletController>();
    final messenger = ScaffoldMessenger.of(context);
    final int people;
    try {
      people = await wallet.sendGiftToAll(
        gift,
        liveStreamId: widget.stream.id,
        quantity: quantity,
        fallbackRecipients: _giftRecipients(),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      return;
    }
    if (!mounted) return;
    _effects.enqueue(
      RoomEffect.gift(
        gift: gift,
        senderName: 'You',
        senderId: supabase.auth.currentUser?.id,
        toAll: true,
        count: quantity,
        recipientCount: people > 0 ? people : null,
        playSound: senderHearsOwnGift(micOpen: true), // the host's microphone is open: silent here, the receivers hear it
      ),
    );
  }

  // No local chat echo here anymore — send_gift now inserts a real kind
  // 'gift' live_chat_messages row server-side (one per unit sent), which
  // arrives back through this screen's own Realtime chat subscription like
  // any other message, visible to the host AND every viewer, not just
  // whoever tapped Send. Adding a local echo on top would double it up.
  // The gift ANIMATION is different: rows from this user are skipped by the
  // effect controller, so the sender plays their own here.
  Future<void> _sendGift(
    Gift gift,
    AppUser recipient, {
    int quantity = 1,
  }) async {
    final wallet = context.read<WalletController>();
    final messenger = ScaffoldMessenger.of(context);
    var sent = 0;
    try {
      // the whole quantity is one server action: it all goes or none of it does
      await wallet.sendGift(gift, recipient, liveStreamId: widget.stream.id, quantity: quantity);
      sent = quantity;
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
    if (sent > 0 && mounted) {
      _effects.enqueue(
        RoomEffect.gift(
          gift: gift,
          senderName: 'You',
          senderId: supabase.auth.currentUser?.id,
          playSound: senderHearsOwnGift(micOpen: true), // the host's microphone is open: silent here, the receivers hear it
          count: sent,
        ),
      );
    }
  }

  /// Removes a viewer from this live and stops them rejoining it.
  Future<void> _blockViewer() async {
    final viewer = await pickViewer(
      context,
      streamId: widget.stream.id,
      hostId: widget.stream.host.id,
    );
    if (viewer == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgElevated,
        title: Text('Remove ${viewer.name}?'),
        content: const Text(
          "They'll be taken out of this live and won't be able to rejoin it.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Remove',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await SocialRepository().blockViewer(widget.stream.id, viewer.id);
      _snack('${viewer.name} was removed');
    } catch (e) {
      _snack(friendlyError(e));
    }
  }

  Future<void> _shareStream() => showShareSheet(
    context,
    title: '${widget.stream.host.name} is live on SABALIVE — join now!',
    url: liveShareUrl(widget.stream.id),
  );

  LocalMusicController? _music;

  /// Songs from the phone, played into the live (see LocalMusicController).
  void _openMusic() {
    if (_onLiveKit) {
      // MS cloud: the phone's own mixer adds the song to the microphone (Android only; an iPhone's MS cloud live has none yet)
      final music = _music;
      if (music == null) {
        final mixer = LiveKitMusicEngine();
        if (!mixer.supported || _lk == null) {
          _snack(_lk == null ? 'Still connecting — try again in a moment' : 'Playing music is not available in this live yet');
          return;
        }
        _music = LocalMusicController(mixer);
      }
      showMusicSheet(context, _music!);
      return;
    }
    final engine = _engine;
    if (engine == null) {
      _snack('Still connecting — try again in a moment');
      return;
    }
    showMusicSheet(context, _music ??= LocalMusicController(engine));
  }

  /// Clears the chat for everyone in the room: the server stamps the stream, and
  /// every screen (this one included) drops the lines it holds when that arrives.
  Future<void> _clearChat() async {
    try {
      await supabase.rpc('clear_live_chat', params: {'p_stream_id': widget.stream.id});
      if (!mounted) return;
      setState(_chat.clear);
      _snack('Chat cleared for everyone');
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    }
  }

  /// The room notice: pinned above the chat for every viewer (including anyone who
  /// joins later) until the host unpins it. Lives on the stream row, so pinning,
  /// editing and unpinning reach everyone straight away.
  Future<void> _editNotice() async {
    final existing = _room.notice;
    final controller = TextEditingController(text: existing ?? '');
    const unpinResult = '__unpin__';
    final result = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.bgElevated,
        title: const Text('Room notice'),
        content: TextField(
          controller: controller,
          maxLength: 120,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: tr('Pin a message for viewers'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          if (existing != null)
            TextButton(
              onPressed: () => Navigator.pop(context, unpinResult),
              child: const Text(
                'Unpin',
                style: TextStyle(color: AppColors.danger),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Pin'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    if (result != unpinResult && result.isEmpty) return;
    try {
      final notice = result == unpinResult ? null : result;
      await supabase.rpc(
        'set_live_notice',
        params: {'p_stream_id': widget.stream.id, 'p_notice': notice},
      );
      if (!mounted) return;
      setState(() => _room.notice = notice);
      _snack(notice == null ? 'Notice unpinned' : 'Notice pinned');
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    }
  }

  Future<void> _changeSeatCount(int delta) async {
    final previous = _seatCount;
    final next = nextSeatCount(previous, more: delta > 0, max: maxAudioSeatsFor(cpSeats: _cpSeats));
    if (next == previous) return;
    setState(() => _seatCount = next);
    try {
      await supabase.rpc(
        // while couple seats are on, the version that leaves seats 24 and 25 alone
        setSeatCountRpc(cpSeats: _cpSeats),
        params: {'p_stream_id': widget.stream.id, 'p_count': next},
      );
    } catch (e) {
      // the server refused (an older server only takes multiples of 5): show the seats that really exist
      if (mounted) {
        setState(() => _seatCount = previous);
        _snack(friendlyError(e));
      }
    }
  }

  /// The host switches the two couple (CP) seats on or off. On: the host moves to the left one in the same server step (so the room never has a moment without its host on a
  /// seat); off: whoever sat on a couple seat is taken off it and the host goes back to an ordinary seat. The screen follows at once; the seat read right after makes it match the server.
  Future<void> _toggleCpSeats() async {
    if (_cpBusy) return;
    final next = !_cpSeats;
    final host = widget.stream.host;
    // owner, 2026-11-20: a room with CP seats has 10 seats in all, so a bigger one is lowered to 8 ordinary seats (anyone on a seat that goes is taken off it, as with Remove 4)
    final countBefore = _seatCount;
    final cap = seatCountWithCpOn(countBefore);
    final lower = next && cap != countBefore;
    setState(() {
      _cpBusy = true;
      _cpSeats = next;
      if (lower) _seatCount = cap;
      _seatOccupants.removeWhere((seat, user) => user.id == host.id || (!next && isCpSeat(seat)));
      _mutedSeats.removeAll(kCpSeats);
      if (next) {
        _seatOccupants[kCpSeatLeft] = host;
      } else {
        final free = _firstEmptySeat();
        if (free != null) _seatOccupants[free] = host;
      }
    });
    try {
      await supabase.rpc('set_cp_seats', params: {'p_stream_id': widget.stream.id, 'p_on': next});
      if (lower) {
        try {
          // CP seats are on now, so the version that leaves seats 24 and 25 alone
          await supabase.rpc(setSeatCountRpc(cpSeats: true), params: {'p_stream_id': widget.stream.id, 'p_count': cap});
        } catch (e) {
          // the CP seats are on and the count did not change: show the seats that really exist (Remove 4 still works)
          if (mounted) {
            setState(() => _seatCount = countBefore);
            _snack(friendlyError(e));
          }
        }
      }
      await supabase.rpc('heartbeat_seat', params: {'p_stream_id': widget.stream.id});
    } catch (e) {
      if (mounted) {
        setState(() {
          _cpSeats = !next;
          if (lower) _seatCount = countBefore;
        });
        _snack(friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _cpBusy = false);
    }
    if (mounted) unawaited(_reconcileSeats());
  }

  Future<void> _seatMenu(int seat) async {
    final locked = _lockedSeats.contains(seat);
    final muted = _mutedSeats.contains(seat);
    final myId = supabase.auth.currentUser?.id;
    final occupant = _seatOccupants[seat];
    final isMySeat = occupant?.id == myId;
    // Audio rooms only — the host can move into any open seat, same as
    // guests, instead of only ever occupying a separate seat of their own.
    final canSitHere = widget.audioOnly && !isMySeat && occupant == null;
    final canModerate = occupant != null && !isMySeat;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.bgElevated,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                occupant != null
                    ? 'Seat $seat · ${occupant.name}'
                    : 'Seat $seat',
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (canSitHere)
              ListTile(
                leading: const Icon(Icons.event_seat_rounded),
                title: const Text('Sit here'),
                onTap: () => Navigator.pop(context, 'sit'),
              ),
            ListTile(
              leading: Icon(
                locked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
              ),
              title: Text(locked ? 'Unlock seat' : 'Lock seat'),
              onTap: () => Navigator.pop(context, 'lock'),
            ),
            if (canModerate) ...[
              ListTile(
                leading: const Icon(Icons.more_horiz_rounded),
                title: const Text('More: profile, report, ban text'),
                onTap: () => Navigator.pop(context, 'user'),
              ),
              ListTile(
                leading: Icon(
                  muted ? Icons.mic_rounded : Icons.mic_off_rounded,
                ),
                title: Text(muted ? 'Unmute' : 'Mute'),
                onTap: () => Navigator.pop(context, 'mute'),
              ),
              ListTile(
                leading: const Icon(Icons.person_remove_rounded),
                title: const Text('Kick from seat'),
                onTap: () => Navigator.pop(context, 'kick'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.block_rounded,
                  color: AppColors.danger,
                ),
                title: const Text(
                  'Ban from seats',
                  style: TextStyle(color: AppColors.danger),
                ),
                onTap: () => Navigator.pop(context, 'ban'),
              ),
            ] else if (!widget.audioOnly && occupant == null) ...[
              // Video seats are request-only — an empty seat's tap shows
              // whoever's asked to join, approving them straight into this
              // seat, instead of the old fake "Invite someone" stub.
              if (_pendingSeatRequests.isEmpty)
                const ListTile(
                  leading: Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.textMuted,
                  ),
                  title: Text(
                    'No pending seat requests',
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                )
              else
                for (final r in _pendingSeatRequests)
                  ListTile(
                    leading: AppAvatar(
                      name: r.requester.name,
                      imageUrl: r.requester.avatarUrl,
                      size: 36,
                    ),
                    title: Text(r.requester.name),
                    trailing: const Text('Approve'),
                    onTap: () =>
                        Navigator.pop(context, 'approve:${r.requestId}'),
                  ),
            ] else if (FeatureFlags.comingSoonVisible)
              // only says "coming soon": hidden on iOS
              ListTile(
                leading: const Icon(Icons.person_add_alt_1_rounded),
                title: const Text('Invite someone'),
                onTap: () => Navigator.pop(context, 'invite'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'user' && occupant != null) {
      await _openUser(occupant);
    } else if (choice == 'sit') {
      try {
        await supabase.rpc(
          claimSeatRpc(seat), // a couple seat has its own function
          params: {'p_stream_id': widget.stream.id, 'p_seat': seat},
        );
      } catch (e) {
        if (mounted) _snack(friendlyError(e));
      }
    } else if (choice == 'mute') {
      try {
        await supabase.rpc(
          'host_set_seat_mute',
          params: {
            'p_stream_id': widget.stream.id,
            'p_seat': seat,
            'p_muted': !muted,
          },
        );
        if (mounted) {
          _snack(
            '${occupant?.name ?? 'Seat $seat'} ${!muted ? 'muted' : 'unmuted'}',
          );
        }
      } catch (e) {
        if (mounted) _snack(friendlyError(e));
      }
    } else if (choice == 'kick') {
      try {
        await supabase.rpc(
          'kick_seat_occupant',
          params: {'p_stream_id': widget.stream.id, 'p_seat': seat},
        );
        if (mounted) {
          setState(() {
            _seatOccupants.remove(seat);
            _mutedSeats.remove(seat);
            _speaking.unbindSeat(seat);
          });
        }
        if (mounted)
          _snack('${occupant?.name ?? 'User'} removed from the seat');
      } catch (e) {
        if (mounted) _snack(friendlyError(e));
      }
    } else if (choice == 'ban') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppColors.bgElevated,
          title: const Text('Ban from seats?'),
          content: Text(
            '${occupant?.name ?? 'This user'} won\'t be able to take a seat in this stream again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Ban'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await supabase.rpc(
          'ban_seat_occupant',
          params: {'p_stream_id': widget.stream.id, 'p_seat': seat},
        );
        if (mounted) {
          setState(() {
            _seatOccupants.remove(seat);
            _mutedSeats.remove(seat);
            _speaking.unbindSeat(seat);
          });
        }
        if (mounted) _snack('${occupant?.name ?? 'User'} banned from seats');
      } catch (e) {
        if (mounted) _snack(friendlyError(e));
      }
    } else if (choice == 'lock') {
      final wantLocked = !locked;
      setState(() {
        if (wantLocked) {
          _lockedSeats.add(seat);
        } else {
          _lockedSeats.remove(seat);
        }
      });
      try {
        await supabase.rpc(
          'set_seat_lock',
          params: {
            'p_stream_id': widget.stream.id,
            'p_seat': seat,
            'p_locked': wantLocked,
          },
        );
        if (mounted) _snack('Seat $seat ${wantLocked ? 'locked' : 'unlocked'}');
      } catch (e) {
        // Roll back the optimistic change — otherwise a failed write here
        // leaves the UI showing "locked" while the DB (and everyone else)
        // still sees it unlocked, until the next unrelated live_streams
        // update silently snaps the display back — looking like the lock
        // randomly reverted itself.
        if (mounted) {
          setState(() {
            if (wantLocked) {
              _lockedSeats.remove(seat);
            } else {
              _lockedSeats.add(seat);
            }
          });
          _snack(friendlyError(e));
        }
      }
    } else if (choice == 'invite') {
      _soon('Seat invites');
    } else if (choice != null && choice.startsWith('approve:')) {
      await _approveSeatRequest(choice.substring('approve:'.length), seat);
    }
  }

  Future<void> _openRequests() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.bgElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Seat requests',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 16),
                if (_pendingSeatRequests.isEmpty) ...[
                  Icon(
                    Icons.group_add_rounded,
                    size: 40,
                    color: AppColors.textMuted.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No one has asked to join yet.',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ] else
                  for (final r in _pendingSeatRequests)
                    ListTile(
                      leading: AppAvatar(
                        name: r.requester.name,
                        imageUrl: r.requester.avatarUrl,
                        size: 40,
                      ),
                      title: Text(r.requester.name),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AppColors.danger,
                            ),
                            onPressed: () async {
                              await _declineSeatRequest(r.requestId);
                              setSheetState(() {});
                            },
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.check_rounded,
                              color: AppColors.success,
                            ),
                            onPressed: () async {
                              final seat = _firstEmptySeat();
                              if (seat == null) {
                                _snack('No empty seats right now');
                                return;
                              }
                              await _approveSeatRequest(r.requestId, seat);
                              setSheetState(() {});
                            },
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────── build
  //
  // This widget is mounted by the app-root overlay in app.dart (via
  // ActiveLiveSessionController), not pushed as a Navigator route. Back
  // button handling is didPopRoute() above (WidgetsBindingObserver), not
  // PopScope/BackButtonListener — see that method's own doc comment. When
  // minimized, this returns just the bare bubble Stack with nothing
  // wrapping it, so taps/back-navigation flow straight through to
  // whatever's actually on screen underneath.
  @override
  Widget build(BuildContext context) {
    final minimized = context.watch<ActiveLiveSessionController>().isMinimized;
    return minimized ? _buildMinimized() : _buildFull(context);
  }

  Widget _buildMinimized() {
    // No Material wrapper here on purpose — LiveMinimizedBubble doesn't use
    // any Material-dependent widgets (no InkWell/splash), and Material's own
    // ink-detection layer claims hit-tests across its ENTIRE bounds even
    // with type: transparency and nothing painted. A bare Stack only
    // hit-tests where its children actually are, letting empty space fall
    // through to whatever's underneath.
    return Stack(
      children: [
        LiveMinimizedBubble(
          host: widget.stream.host,
          onTap: () => context.read<ActiveLiveSessionController>().restore(),
          onClose: _end,
        ),
      ],
    );
  }

  Widget _buildFull(BuildContext context) {
    final diamonds = context.watch<WalletController>().diamonds;

    return Scaffold(
      backgroundColor: Colors.black,
      // The camera stage keeps its size when the keyboard opens (resizing a live video
      // surface on every keyboard frame is slow and can crash some phones).
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.audioOnly)
            // during a battle the arena (in the header) draws the seats of both rooms, so the room's own grid steps aside
            PkFighting(
              controller: _pk,
              builder: (context, fighting) => SeatRoom(
                hostId: widget.stream.host.id,
                skinUrl: _skinUrl,
                error: _error,
                seatCount: _seatCount,
                lockedSeats: _lockedSeats,
                occupants: _seatOccupants,
                mutedSeats: _mutedSeats,
                speakingSeats: _speakingSeats,
                diamonds: _diamonds.all,
                emotes: _emotes,
                cpSeats: _cpSeats,
                onToggleCpSeats: _cpBusy ? null : _toggleCpSeats,
                onSeatTap: _seatMenu,
                header: _pk == null
                    ? null
                    : PkBattleTop(
                        controller: _pk!,
                        me: widget.stream.host,
                        skinned: _skinUrl != null,
                        mine: PkSeatsData(
                          hostId: widget.stream.host.id,
                          seatCount: _seatCount,
                          occupants: _seatOccupants,
                          lockedSeats: _lockedSeats,
                          mutedSeats: _mutedSeats,
                          speakingSeats: _speakingSeats,
                          emotes: _emotes,
                          onSeatTap: _seatMenu,
                          controls: PkHostControls(
                            onAddSeat: _seatCount >= kPkMaxSeats ? null : () => _changePkSeats(more: true),
                            onRemoveSeat: _seatCount <= kPkMinSeats ? null : () => _changePkSeats(more: false),
                          ),
                        ),
                      ),
                showSeats: !fighting,
                onAddSeat: _seatCount >= maxAudioSeatsFor(cpSeats: _cpSeats) ? null : () => _changeSeatCount(kSeatStep),
                onRemoveSeat: _seatCount <= kMinAudioSeats ? null : () => _changeSeatCount(-kSeatStep),
              ),
            )
          else if (_lk != null && _pkStage && _pk != null)
            _liveKitPkStage(_lk!)
          else if (_lk != null)
            _liveKitPreview(_lk!)
          else if (_engine != null && _pkStage)
            _pkVideoStage()
          else if (_engine != null)
            AgoraVideoView(
              controller: VideoViewController(
                rtcEngine: _engine!,
                canvas: const VideoCanvas(uid: 0),
              ),
            )
          else
            ColoredBox(
              color: Colors.black,
              child: Center(
                child: _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      )
                    : CircularProgressIndicator(
                        color: AppColors.primaryBright,
                      ),
              ),
            ),

          // subtle top + bottom scrims for legibility
          const _Scrim(),

          // gift animation, for everyone in the room
          Positioned.fill(child: RoomEffectLayer(controller: _effects)),

          // the hearts viewers tap float up on the host's screen too
          Positioned(right: 6, bottom: 200, width: 60, height: 320, child: RoomHeartsLayer(hearts: _heartsCtl)),

          // PK battle: invite / result dialogs and the 3-2-1
          if (_pk != null) Positioned.fill(child: PkBattleEvents(controller: _pk!)),

          // The keyboard moves nothing here: only the chat and the input bar are painted higher
          // (KeyboardStable / KeyboardLift); the rail and the seat strip stay behind the keyboard.
          KeyboardStable(
            child: SafeArea(
              bottom: false,
              child: Stack(
                children: [
                  // ── top bar
                  Positioned(
                    left: 12,
                    right: 12,
                    top: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListenableBuilder(listenable: _link, builder: (context, _) => ConnectionBanner(reconnecting: _reconnecting, failure: _connectionFailure, notice: _link.notice)),
                        Row(
                          children: [
                            _hostChip(),
                            const Spacer(),
                            _circle(
                              '$_viewers',
                              onTap: () =>
                                  showViewerListSheet(context, widget.stream.id, onUserTap: _openUser),
                            ),
                            const SizedBox(width: 8),
                            _circle(
                              null,
                              icon: Icons.close_rounded,
                              iconColor: AppColors.danger,
                              onTap: _end,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            ValueListenableBuilder<Duration>(
                              valueListenable: _elapsed,
                              builder: (_, elapsed, _) =>
                                  _miniPill(Icons.schedule_rounded, _fmt(elapsed)),
                            ),
                            const SizedBox(width: 8),
                            _miniPill(
                              Icons.diamond_rounded,
                              compactCount(diamonds),
                              tint: AppColors.diamond,
                            ),
                            const SizedBox(width: 8),
                            // everybody's hearts added together, live (the viewers' taps)
                            ListenableBuilder(
                              listenable: _heartsCtl,
                              builder: (context, _) => _miniPill(Icons.favorite_rounded, compactCount(_heartsCtl.count), tint: AppColors.live),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ── Lucky Box (left, under the time / diamonds pills) — a real
                  //    video live only; counts down to the host's reward
                  if (!widget.audioOnly && isRealId(widget.stream.id) && !_pkStage)
                    Positioned(
                      left: 12,
                      top: 100,
                      child: LuckyBoxBadge(streamId: widget.stream.id),
                    ),

                  // ── beauty (top-right, below the top bar) — video only
                  if (!widget.audioOnly)
                    Positioned(
                      right: 12,
                      top: 58,
                      child: GestureDetector(
                        onTap: _openBeautyPanel,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                (_beautyOn || _arFilter != null)
                                    ? Icons.auto_awesome_rounded
                                    : Icons.auto_awesome_outlined,
                                size: 14,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              const Text(
                                'Beauty',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // ── bottom stack: warning + chat + right rail + bar. It fills the screen's height (see KeyboardLiftedBottom): a short box pinned to the bottom left the
                  // lifted input bar outside it, and the Send button took no tap while the keyboard was up
                  KeyboardLiftedBottom(
                    chat: _chat.isNotEmpty ? KeyboardLift(child: _chatList()) : const SizedBox.shrink(),
                    rail: _rightRail(),
                    bar: KeyboardLift(child: _bottomBar()),
                  ),
                  // a video live's guest seats, one above the other down the right-hand edge (out of the host's
                  // face); they step aside while the host types, and while a video PK battle is on
                  if (!widget.audioOnly && !_pkStage)
                    Positioned(
                      right: 0,
                      top: 110,
                      child: KeyboardHide(
                        child: SeatColumn(
                          seatCount: _seatCount,
                          occupants: _seatOccupants,
                          lockedSeats: _lockedSeats,
                          mutedSeats: _mutedSeats,
                          speakingSeats: _speakingSeats,
                          hostId: widget.stream.host.id,
                          emotes: _emotes,
                          onSeatTap: _seatMenu,
                          maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Smaller, Instagram/TikTok-Live-style minimal host badge — was a larger
  // chip showing the HOST's own id; now shows the ROOM's id instead (a
  // stream is its own thing, distinct from whoever's hosting it), reusing
  // the same shortDisplayId hash already used for user ids elsewhere, just
  // fed the stream's id instead of a profile's.
  Widget _hostChip() {
    return Container(
      padding: const EdgeInsets.fromLTRB(3, 3, 10, 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // in a video live the host's emote plays over their picture circle here (in an audio room it plays on their seat)
          EmoteOnAvatar(
            controller: widget.audioOnly ? null : _emotes,
            userId: widget.stream.host.id,
            size: 24,
            child: SpeakingWaves(
              active: _hostSpeaking,
              diameter: 24,
              color: kHostWaveColor,
              child: AppAvatar(
                name: widget.stream.host.name,
                imageUrl: widget.stream.host.avatarUrl,
                frameUrl: widget.stream.host.frameUrl,
                size: 24,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScrollingName(
                widget.stream.host.name,
                maxWidth: 110,
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                  color: Colors.white,
                ),
              ),
              Text(
                _roomIdLabel,
                style: const TextStyle(fontSize: 8.5, color: Colors.white70),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniPill(IconData icon, String label, {Color tint = Colors.white}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: tint),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.w600,
              fontSize: 11,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _circle(
    String? label, {
    IconData? icon,
    Color iconColor = Colors.white,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          shape: BoxShape.circle,
        ),
        child: icon != null
            ? Icon(icon, size: 18, color: iconColor)
            : Text(
                label ?? '',
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }

  Widget _iconCircle(IconData icon, VoidCallback onTap, {double size = 40}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.5),
      ),
    );
  }

  Widget _chatList() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 190),
      padding: const EdgeInsets.only(left: 14, right: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_room.notice != null) PinnedNoticeBanner(_room.notice!),
          Flexible(
            child: ListView.builder(
              reverse: true,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _chat.length,
              itemBuilder: (context, i) {
                final line = _chat[_chat.length - 1 - i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: isRealId(line.user.id) ? () => _openUser(line.user) : null,
                      child: LiveChatLineBubble(
                        key: ObjectKey(line),
                        line: line,
                        backgroundAlpha: 0.36,
                        pinnedAlpha: 0.5,
                        myName: widget.stream.host.name,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _rightRail() {
    return Padding(
      padding: const EdgeInsets.only(right: 12, bottom: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _iconCircle(
            _micMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
            _toggleMic,
          ),
          // Co-host requests — video only. Audio rooms already have real
          // self-serve seating (claim_seat), so a separate "ask to co-host"
          // queue doesn't apply there.
          if (!widget.audioOnly) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _openRequests,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 64,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Column(
                      children: [
                        Icon(
                          Icons.person_add_alt_1_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        SizedBox(height: 3),
                        Text(
                          'REQUESTS',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.w700,
                            fontSize: 8,
                            letterSpacing: 0.3,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_pendingSeatRequests.isNotEmpty)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: AppColors.danger,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${_pendingSeatRequests.length}',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bottomBar() {
    return Padding(
      padding: EdgeInsets.only(bottom: 8 + MediaQuery.viewPaddingOf(context).bottom, top: 8),
      child: LiveChatComposer(
        controller: _input,
        focusNode: _chatFocus,
        onSend: _sendChat,
        hint: 'Say something',
        myId: supabase.auth.currentUser?.id,
        people: _mentionPeople,
        leading: [
          _iconCircle(Icons.more_horiz_rounded, _openTools, size: 34),
          _iconCircle(Icons.emoji_emotions_outlined, _openQuickEmoji, size: 34),
          _iconCircle(Icons.card_giftcard_rounded, _pickGift, size: 34),
        ],
      ),
    );
  }

  /// Who "@" can tag: whoever is on a seat and people who chatted recently.
  List<AppUser> _mentionPeople() {
    final byId = <String, AppUser>{};
    for (final u in _seatOccupants.values) {
      byId[u.id] = u;
    }
    for (final line in _chat.reversed.take(40)) {
      if (!line.system && !line.gift) byId.putIfAbsent(line.user.id, () => line.user);
    }
    return byId.values.toList();
  }

  int? _seatOf(String userId) {
    for (final e in _seatOccupants.entries) {
      if (e.value.id == userId) return e.key;
    }
    return null;
  }

  /// A tap on someone's name (chat, viewer list): profile, report, and the host's moderation tools.
  Future<void> _openUser(AppUser user) async {
    final seat = _seatOf(user.id);
    await showUserActionsSheet(
      context,
      user: user,
      streamId: widget.stream.id,
      moderation: _mod,
      allowAdmins: true,
      seat: seat,
      seatMuted: seat != null && _mutedSeats.contains(seat),
    );
  }
}

// ─────────────────────────────────────────────────────── helper widgets

class _Scrim extends StatelessWidget {
  const _Scrim();
  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.35),
              Colors.transparent,
              Colors.transparent,
              Colors.black.withValues(alpha: 0.45),
            ],
            stops: const [0, 0.18, 0.68, 1],
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../config/supabase_client.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/send_failure.dart';
import '../../core/utils/fire_and_forget.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/share_links.dart';
import '../../core/utils/share_sheet.dart';
import '../../core/utils/viewer_list_sheet.dart';
import '../../core/widgets/app_avatar.dart';
import '../../core/widgets/app_thumb.dart';
import '../../core/network/room_link.dart';
import '../../core/widgets/connection_banner.dart';
import '../../services/agora_link.dart';
import '../../core/widgets/keyboard_lift.dart';
import '../../core/widgets/pills.dart';
import '../../config/feature_flags.dart';
import '../../data/mock_data.dart';
import '../../data/live_hearts_repository.dart';
import '../../data/notice_feed.dart';
import '../../data/live_emojis_repository.dart';
import '../../data/level_banner_images.dart';
import '../../data/models.dart';
import '../../data/pk_battles_repository.dart';
import '../../data/profile_cache.dart';
import '../../data/store_repository.dart';
import '../../data/stream_end_watcher.dart';
import '../../state/room_moderation.dart';
import '../../router/app_nav.dart';
import '../messages/messages_screen.dart';
import '../../services/agora_errors.dart';
import '../../services/crash_reporting.dart';
import '../../services/agora_service.dart';
import '../../services/livekit_session.dart';
import '../../services/pk_channel_switcher.dart';
import '../../state/active_live_session_controller.dart';
import '../../state/auth_controller.dart';
import '../../state/blocks_controller.dart';
import '../../state/live_warning_store.dart';
import '../../state/pk_battle_controller.dart';
import '../../state/session_controller.dart';
import '../../state/wallet_controller.dart';
import '../../theme/app_colors.dart';
import 'seat_move.dart';
import 'widgets/arrival_lines.dart';
import 'widgets/live_scrim.dart';
import 'widgets/entry_catch_up.dart';
import 'widgets/emote_overlay.dart';
import 'widgets/room_effect.dart';
import 'widgets/room_hearts.dart';
import 'live_access_exit.dart';
import 'widgets/chat_composer.dart';
import 'widgets/gift_sheet.dart';
import 'widgets/live_emoji_sheet.dart';
import 'widgets/ghost_watch_bar.dart';
import 'widgets/live_chat_bubble.dart';
import 'widgets/room_chat_state.dart';
import 'widgets/live_minimized_bubble.dart';
import 'widgets/pk_battle_widgets.dart';
import 'widgets/pk_video_uids.dart';
import 'widgets/pk_visit_opponent.dart';
import 'widgets/seat_room.dart';
import 'widgets/seat_snapshot.dart';
import 'widgets/seat_speaking.dart';
import 'widgets/speaking_waves.dart';
import 'widgets/room_effect_tool.dart';
import 'widgets/tool_grid.dart';
import 'widgets/user_actions_sheet.dart';
import 'widgets/wave_colors.dart';
import '../../core/i18n/text.dart';

class WatchLiveScreen extends StatefulWidget {
  const WatchLiveScreen({super.key, required this.stream});
  final LiveStream stream;

  @override
  State<WatchLiveScreen> createState() => _WatchLiveScreenState();
}

class _WatchLiveScreenState extends State<WatchLiveScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final bool _isReal = isRealId(widget.stream.id);
  void Function()? _stopEndWatch;
  bool _hostEndedHandled = false;
  bool _accessDeniedHandled = false;
  // who may moderate this live, whose chat is off, and the signals that tell this phone it was kicked / banned
  late final RoomModeration _mod = RoomModeration(
    streamId: widget.stream.id,
    hostId: widget.stream.host.id,
    myId: supabase.auth.currentUser?.id,
    listen: _isReal,
    onRemoved: (reason) => _leaveDenied(
      reason == RemovalReason.banned
          ? 'The host banned you from this live.'
          : 'The host removed you from this live.',
    ),
  );
  final FocusNode _chatFocus = FocusNode();
  final List<LiveChatLine> _chat = [];
  final _msgController = TextEditingController();
  final _room = RoomChatState();
  late final RoomHearts _heartsCtl = RoomHearts(
    streamId: widget.stream.id,
    api: _isReal ? const SupabaseLiveHeartsApi() : null,
    meId: supabase.auth.currentUser?.id,
  );
  late final _effects = RoomEffectController(levelImageFor: LevelBannerImages.instance.charmImage, prewarmNotices: true, noticeFeed: NoticeFeed.instance.stream);
  final _emotes = EmoteController();
  final _link = RoomLink(); // what the person is told about the internet (weak connection, no internet)

  RtcEngine? _engine;

  /// The connection when this live is on MS cloud (`widget.stream.rtcProvider`); null for an Agora live. Exactly one of [_engine] and [_lk] is ever set.
  LiveKitSession? _lk;
  bool get _onLiveKit => widget.stream.onLiveKit;
  int? _remoteUid;

  // Video PK (while the server switch is on): follows this live's battle, moves this phone to the battle's shared channel and
  // back, and shows the two hosts side by side while it counts down and runs. Null = no PK here.
  PkBattleController? _pk;
  PkChannelSwitcher? _pkSwitcher;
  bool _pkStage = false;

  void _startPk() {
    if (!FeatureFlags.pkVideoEnabled || widget.stream.mode != LiveMode.video) return;
    _pkSwitcher = _onLiveKit
        // MS cloud: the same move, between rooms (the battle's `pk-{id}` and this live's own)
        ? PkChannelSwitcher.room(
            ready: () => _lk?.connected ?? false,
            switchTo: (room, {required asBroadcaster, required publishCamera}) => _lk!.switchRoom(room, asBroadcaster: asBroadcaster),
            ownChannel: widget.stream.id,
            // in a video battle the guests only listen; back in the live's own room a guest on a seat speaks again
            broadcaster: (inBattle) => !inBattle && _mySeat != null,
            stagger: true, // a room of hundreds must not ask for a token in the same second
          )
        : PkChannelSwitcher(
            engine: () => _engine,
            ownChannel: widget.stream.id,
            // in a video battle the guests only listen; back in the live's own channel a guest on a seat speaks again
            broadcaster: (inBattle) => !inBattle && _mySeat != null,
            stagger: true, // a room of hundreds must not ask for a token in the same second
          );
    final pk = _pk = PkBattleController(
      api: PkBattlesRepository(),
      streamId: widget.stream.id,
      myHostId: supabase.auth.currentUser?.id ?? '',
      onChannel: (channel) => unawaited(_pkSwitcher!.sync(channel)),
    )..addListener(_pkStageChanged);
    unawaited(pk.start());
  }

  /// The split screen is on from the countdown until the battle is over.
  void _pkStageChanged() {
    final phase = _pk?.phase;
    final on = phase == PkPhase.countdown || phase == PkPhase.live;
    if (on == _pkStage || !mounted) return;
    setState(() {
      _pkStage = on;
      if (!on) {
        _opponentUidTimer?.cancel();
        _opponentHostUid = null;
      }
      if (on && !_onLiveKit) {
        unawaited(_readOpponentUid());
        // both halves are small: take the hosts' small streams (what the hosts send for the battle)
        final engine = _engine;
        if (engine != null) {
          for (final uid in _joinedUids) {
            unawaited(AgoraService.instance.setRemoteBattleQuality(engine, uid, low: true));
          }
        }
      }
    });
  }

  /// Video PK on MS cloud: this live's host on the left and the other host on the right, both from the shared room by their account ids. Rebuilt whenever the battle
  /// changes (the opponent's profile arrives after the battle starts) and, through [onVideoChanged], whenever a picture appears or goes. Until a host's picture is
  /// there, its half shows the waiting spinner.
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
              left: mine == null ? const PkVideoWaiting() : lk.video(mine),
              right: theirs == null ? const PkVideoWaiting() : lk.video(theirs),
              // tap the other host's frame: leave this room and go to theirs
              onTapTheirs: () => unawaited(visitOpponentRoom(context, pk)),
            ),
          ),
        );
      },
    );
  }

  /// The two hosts' videos in the shared channel: this live's host (its uid comes with the live's row) on the left, the other
  /// joined host on the right. Until a host has joined, its half shows a spinner.
  Widget _pkVideoStage(RtcEngine engine) {
    final pk = _pk!;
    final channel = pk.battle?.agoraChannel;
    // both hosts' uids are known from the database (this live's, and the other live's read below); see pkVideoUids
    final uids = pkVideoUids(mine: _hostAgoraUid, theirs: _opponentHostUid, joined: _joinedUids);
    final leftUid = uids.left;
    final rightUid = uids.right;
    Widget view(int? uid) => uid == null || channel == null
        ? const PkVideoWaiting()
        : AgoraVideoView(
            key: ValueKey('pk-remote-video-$uid'),
            controller: VideoViewController.remote(
              rtcEngine: engine,
              canvas: VideoCanvas(uid: uid),
              connection: RtcConnection(channelId: channel),
            ),
          );
    // the stage sits on the PK gradient (set in the panel), not on plain black
    return PkVideoBackdrop(
      child: Padding(
        padding: pkVideoStagePadding(context),
        child: PkVideoStage(
          controller: pk,
          me: widget.stream.host,
          left: view(leftUid),
          right: view(rightUid),
          // tap the other host's frame: leave this room and go to theirs
          onTapTheirs: () => unawaited(visitOpponentRoom(context, pk)),
        ),
      ),
    );
  }
  // Multiple broadcasters can now be in this channel (host + seat-holders),
  // so onUserJoined alone can't tell them apart — track everyone who's
  // currently joined and pick the host's uid out of that set once known.
  final Set<int> _joinedUids = {};
  int? _hostAgoraUid;

  /// The OTHER host's Agora uid in a battle (`live_streams.host_agora_uid` of the other live), so each video is put on the right
  /// host's side even while this host's own new uid is still on its way.
  int? _opponentHostUid;
  Timer? _opponentUidTimer;

  /// Reads it now and again later: quickly (3 s) until both hosts are recognised, then rarely (20 s: only a host who re-joins changes it).
  Future<void> _readOpponentUid() async {
    final id = _pk?.opponentStreamId;
    if (id != null) {
      try {
        final row = await supabase.from('live_streams').select('host_agora_uid').eq('id', id).maybeSingle();
        final uid = row?['host_agora_uid'] as int?;
        if (mounted && uid != _opponentHostUid) setState(() => _opponentHostUid = uid);
      } catch (_) {
        // the next read tries again
      }
    }
    _opponentUidTimer?.cancel();
    if (!mounted || !_pkStage) return;
    final both = _hostAgoraUid != null &&
        _opponentHostUid != null &&
        _joinedUids.contains(_hostAgoraUid) &&
        _joinedUids.contains(_opponentHostUid);
    _opponentUidTimer = Timer(Duration(seconds: both ? 20 : 3), () => unawaited(_readOpponentUid()));
  }
  RealtimeChannel? _chatChannel;
  String? _joinError;
  bool _reconnecting = false;
  String? _connectionFailure;
  Timer? _waitTimer;
  bool _waitingTooLong = false;

  // Real, synced seat state — viewers can sit in a video stream too now,
  // mic-only (no camera track). Unlike the audio room, an empty seat here
  // needs the host's approval (request_pk_seat/approve_pk_seat_request,
  // same flow PK battles use) rather than self-serve claim_seat.
  final Map<int, AppUser> _seatOccupants = {};
  Set<int> _lockedSeats = {};
  final Set<int> _mutedSeats = {};
  // who is talking right now (Agora volume reports mapped back to seats)
  final _speaking = SeatSpeaking();
  Set<int> _speakingSeats = {};
  // in a video live the host is on screen, not in a seat: their voice lights their avatar
  bool _hostSpeaking = false;
  late int _seatCount = widget.stream.seatCount;
  RealtimeChannel? _seatsChannel;
  RealtimeChannel? _seatStreamChannel;
  bool _seatBusy = false;

  /// True from the moment I tap my own seat to step down until my phone has cleared it: that seat's DELETE is my own doing, not the host removing me (see seat_move.dart).
  bool _leavingSeat = false;
  int? _mySeat;

  /// A seat in my name that was already there when I walked in: a leftover of an earlier visit (the
  /// app closed without letting go). It is released, never adopted; a seat the host approves LATER
  /// arrives through the realtime insert (or the next seat re-read) and is a real one.
  int? _leftoverSeat;

  /// Bumped whenever a seat changes hands, so a profile lookup that finishes late cannot paint the
  /// previous occupant over the current one.
  final Map<int, int> _seatGen = {};
  bool _myMuted = false;
  Timer? _heartbeat;
  int? _myAgoraUid;

  /// Tells the room which Agora uid is mine once I hold a seat, so my seat lights
  /// up on every screen while I talk.
  void _syncMySeatUid() {
    final uid = _myAgoraUid;
    if (uid == null || _mySeat == null) return;
    supabase
        .rpc('set_seat_agora_uid', params: {'p_stream_id': widget.stream.id, 'p_uid': uid})
        .catchError((e) => debugPrint('set_seat_agora_uid failed: $e'));
  }

  // widget.stream.viewers is a one-time snapshot from whenever this stream
  // object was fetched (e.g. the live feed) — it never changes on its own,
  // so the "N watching" display looked frozen for the whole session. This
  // mirrors the host's own broadcast screen, which already tracks it live.
  late int _viewerCount = widget.stream.viewers;

  late final ActiveLiveSessionController _session;

  @override
  void initState() {
    super.initState();
    CrashReporting.key('screen', 'video_live_viewer');
    CrashReporting.log('opened video live (watching) ${widget.stream.id}');
    WidgetsBinding.instance.addObserver(this);
    _session = context.read<ActiveLiveSessionController>()..backHandler = _showCloseDialog;
    unawaited(_heartsCtl.start());
    _hostAgoraUid = widget.stream.hostAgoraUid;
    if (_isReal) {
      // Keeps the screen from sleeping mid-stream — a screen timeout was
      // dropping the Agora connection and the viewer's own heartbeat/seat
      // timers (Android suspends both once the display turns off), which
      // looked like random disconnects with no error at all.
      WakelockPlus.enable().catchError((_) {});
      // gifts changed in the panel since the app opened (artwork, speed, sound, new ones) are picked up now
      unawaited(context.read<WalletController>().refreshCatalog());
      _joinReal();
      _loadRealChat();
      _logViewerJoin();
      // PK battles move people between Agora channels: an MS cloud live has none yet
      _startPk(); // on MS cloud too (PkChannelSwitcher.room)
      _subscribeSeats();
      _stopEndWatch = watchStreamEnd(widget.stream.id, _onHostEnded);
      _mod.addListener(() {
        if (mounted) setState(() {});
      });
      unawaited(_mod.start());
      _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
        // These used to be pure fire-and-forget with no error handling at
        // all — a silently-failed heartbeat_seat looks identical to a real
        // disconnect from the finalize_stale_presence cron's point of view,
        // and on some OEM Android skins (ColorOS/RealmeUI in particular)
        // background network calls can get throttled independently of the
        // screen wakelock. At minimum this now surfaces the failure.
        supabase
            .rpc('heartbeat_viewer', params: {'p_stream_id': widget.stream.id})
            .catchError((e) => debugPrint('heartbeat_viewer failed: $e'));
        if (_mySeat != null) {
          supabase
              .rpc('heartbeat_seat', params: {'p_stream_id': widget.stream.id})
              .catchError((e) => debugPrint('heartbeat_seat failed: $e'));
        }
      });
    } else {
      _chat.addAll(Mock.liveChat());
    }
  }

  /// Live seat occupancy, locks, count, and mute state — identical shape to
  /// watch_audio_room_screen.dart's subscription, just for a video stream.
  Timer? _seatSyncTimer;
  int _missingMySeat = 0;

  /// Re-read the seats on a timer (see SeatSnapshot for why Realtime alone isn't enough).
  void _startSeatSync() {
    _seatSyncTimer?.cancel();
    _seatSyncTimer = Timer.periodic(
      kViewerSeatSyncEvery,
      (_) => unawaited(_reconcileSeats()),
    );
  }

  /// Counts seats that changed hands (a Realtime insert or delete): lets a seat read that was already in flight
  /// notice it is out of date (see _reconcileSeats).
  int _seatChanges = 0;
  int _bumpSeat(int seat) {
    _seatChanges++;
    return _seatGen[seat] = (_seatGen[seat] ?? 0) + 1;
  }

  /// Let go of a seat that is in my name but that I did not just get approved for. Safe to repeat.
  void _dropLeftoverSeat() {
    fireAndForget(supabase.rpc('release_seat', params: {'p_stream_id': widget.stream.id}));
  }

  /// The host approved my request: I hold [seat] now, so start publishing my microphone.
  Future<void> _becomeSeated(int seat) async {
    if (!mounted || _mySeat == seat) return;
    _leftoverSeat = null;
    setState(() => _mySeat = seat);
    _syncMySeatUid();
    try {
      await _switchRtcRole(asBroadcaster: true);
    } catch (e) {
      debugPrint('switchRole(broadcaster) failed: $e');
    }
    // The seat row already carries a fresh heartbeat, but the periodic timer may not tick for up to
    // 30 s: one now keeps it well inside the server's sweep window.
    supabase
        .rpc('heartbeat_seat', params: {'p_stream_id': widget.stream.id})
        .catchError((e) => debugPrint('heartbeat_seat failed: $e'));
  }

  Future<void> _reconcileSeats({bool retry = true}) async {
    if (!_isReal || !mounted) return;
    final changesBefore = _seatChanges;
    final snap = await fetchSeatSnapshot(widget.stream.id);
    if (snap == null || !mounted) return;
    // A seat changed hands while this read was on its way, so it may already be out of date: applying it would
    // make that seat flicker out and back in. Skip it and look again shortly (the periodic read is the net).
    if (_seatChanges != changesBefore) {
      if (retry) Timer(const Duration(milliseconds: 1200), () => unawaited(_reconcileSeats(retry: false)));
      return;
    }
    var mine = snap.seatOf(supabase.auth.currentUser?.id);
    final occupants = Map<int, AppUser>.of(snap.occupants);
    // a seat in my name that was there when I arrived is a leftover; once the database no longer
    // shows it, a seat in my name is a new, approved one
    int? approved;
    if (mine != null && _mySeat == null) {
      if (mine == _leftoverSeat) {
        occupants.remove(mine);
        _speaking.unbindSeat(mine);
        _dropLeftoverSeat();
        mine = null;
      } else {
        approved = mine; // the realtime insert was missed: take the seat now
      }
    } else if (mine == null) {
      _leftoverSeat = null;
    }
    // my own seat is gone (the host removed me, or it was freed): act only if the next
    // look agrees, so a claim that was still landing isn't mistaken for it
    var lostMine = false;
    if (_mySeat != null && mine == null) {
      _missingMySeat++;
      lostMine = _missingMySeat >= 2;
    } else {
      _missingMySeat = 0;
    }
    final keepMine = _mySeat != null && mine == null && !lostMine;
    setState(() {
      final keep = keepMine ? _seatOccupants[_mySeat!] : null;
      for (final seat in _seatOccupants.keys) {
        if (!occupants.containsKey(seat)) {
          _speaking.unbindSeat(seat);
          _bumpSeat(seat);
        }
      }
      _seatOccupants
        ..clear()
        ..addAll(occupants);
      if (keep != null) _seatOccupants[_mySeat!] = keep;
      _mutedSeats
        ..clear()
        ..addAll(snap.muted);
      for (final e in snap.agoraUids.entries) {
        if (occupants.containsKey(e.key)) _speaking.bindSeat(e.key, e.value);
      }
      if (snap.locked != null) _lockedSeats = snap.locked!;
      if (snap.seatCount != null) _seatCount = snap.seatCount!;
      if (snap.hostAgoraUid != null) {
        _hostAgoraUid = snap.hostAgoraUid;
        _recomputeRemoteUid();
      }
      if (mine != null && _mySeat != null) _mySeat = mine;
      if (lostMine) {
        _mySeat = null;
        _myMuted = false;
        _missingMySeat = 0;
      }
    });
    if (approved != null) unawaited(_becomeSeated(approved));
    if (lostMine) {
      final engine = _engine;
      if (engine != null) {
        unawaited(AgoraService.instance.switchRole(
          engine,
          channelName: widget.stream.id,
          asBroadcaster: false,
        ));
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You are no longer on a seat')),
      );
    }
  }

  Future<void> _subscribeSeats() async {
    final rows = await supabase
        .from('live_stream_seats')
        .select(
          'seat_number, is_muted, agora_uid, profiles!live_stream_seats_occupant_id_fkey(*)',
        )
        .eq('live_stream_id', widget.stream.id);
    final streamRow = await supabase
        .from('live_streams')
        .select('locked_seats, seat_count, host_agora_uid, pinned_notice, chat_cleared_at')
        .eq('id', widget.stream.id)
        .maybeSingle();
    if (mounted) {
      final myId = supabase.auth.currentUser?.id;
      setState(() {
        for (final r in rows as List) {
          final profileRow = r['profiles'] as Map<String, dynamic>?;
          if (profileRow != null) {
            final seat = r['seat_number'] as int;
            // A seat in my name when I walk in is a leftover of an earlier visit (the app closed
            // without letting go). Adopting it showed my old face on the seat while this phone was
            // only an audience member; it is released instead. (_mySeat is set when the host
            // approves a request: see _becomeSeated.)
            if (profileRow['id'] == myId) {
              _leftoverSeat = seat;
              continue;
            }
            ProfileCache.instance.put(profileRow);
            _speaking.bindSeat(seat, r['agora_uid'] as int?);
            _seatOccupants[seat] = AppUser.fromRow(profileRow);
            if (r['is_muted'] as bool? ?? false) _mutedSeats.add(seat);
          }
        }
        final locked = streamRow?['locked_seats'] as List?;
        if (locked != null) _lockedSeats = locked.cast<int>().toSet();
        final count = streamRow?['seat_count'] as int?;
        if (count != null) _seatCount = count;
        _hostAgoraUid = streamRow?['host_agora_uid'] as int? ?? _hostAgoraUid;
        if (streamRow != null) _room.apply(streamRow, initial: true);
        _recomputeRemoteUid();
      });
      if (_leftoverSeat != null) _dropLeftoverSeat();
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
            final gen = _bumpSeat(seat);
            // My own pending request just got approved by the host — this is
            // the only place that seat assignment becomes known to me, since
            // approve_pk_seat_request runs on the HOST's device. Start
            // actually publishing mic audio now that I'm really seated.
            final isMe = occupantId == supabase.auth.currentUser?.id;
            if (isMe) unawaited(_becomeSeated(seat));
            final profileRow = await ProfileCache.instance.get(occupantId);
            // the seat changed hands (or emptied) while the profile was on its way
            if (!mounted || profileRow == null || _seatGen[seat] != gen) return;
            setState(() {
              _seatOccupants[seat] = AppUser.fromRow(profileRow);
              _mutedSeats.remove(seat);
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
              // Covers both the self-mute echo and the host forcing a mute —
              // either way, the DB row is the source of truth, so bring the
              // real mic state in line with it rather than only updating the
              // icon (a host-forced mute previously showed the muted icon
              // while the mic stayed live).
              if (seat == _mySeat && muted != _myMuted) {
                setState(() => _myMuted = muted);
                unawaited(_muteMyMic(muted));
              }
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
            }
            if (mounted && seat != null) {
              final wasMe = seatDeleteRemovesMe(mySeat: _mySeat, deletedSeat: seat, moving: false, leaving: _leavingSeat);
              setState(() {
                _seatOccupants.remove(seat);
                _mutedSeats.remove(seat);
                if (wasMe) {
                  _mySeat = null;
                  _myMuted = false;
                }
              });
              if (wasMe) {
                unawaited(_switchRtcRole(asBroadcaster: false));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('The host removed you from your seat'),
                  ),
                );
              }
            }
          },
        )
        .subscribe((status, [error]) {
          // a (re)connected channel replays nothing it missed — read the seats again
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(_reconcileSeats());
          }
        });
    _startSeatSync();
    _seatStreamChannel = supabase
        .channel('live-seatlocks-${widget.stream.id}')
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
            final locked = payload.newRecord['locked_seats'] as List?;
            final count = payload.newRecord['seat_count'] as int?;
            final hostUid = payload.newRecord['host_agora_uid'] as int?;
            final viewers = payload.newRecord['viewer_count'] as int?;
            if (!mounted) return;
            final cleared = _room.apply(payload.newRecord);
            setState(() {
              if (cleared) _chat.clear();
              if (locked != null) _lockedSeats = locked.cast<int>().toSet();
              if (count != null) _seatCount = count;
              if (hostUid != null) _hostAgoraUid = hostUid;
              if (viewers != null) _viewerCount = viewers;
              _recomputeRemoteUid();
            });
          },
        )
        .subscribe();
  }

  /// Picks which joined broadcaster's video the viewer should actually see.
  /// Prefers the known host uid; if it isn't known yet, falls back to
  /// whoever joined first so a fresh viewer isn't stuck on a blank screen
  /// waiting on a Realtime round-trip that may not have landed yet.
  void _recomputeRemoteUid() {
    // on MS cloud the host's uid is worked out from their account id, so it is known at once
    final hostUid = _onLiveKit ? liveKitUidOf(widget.stream.host.id) : _hostAgoraUid;
    _speaking.hostUid = hostUid;
    if (hostUid != null) {
      _remoteUid = _joinedUids.contains(hostUid) ? hostUid : null;
    } else {
      _remoteUid = _joinedUids.isNotEmpty ? _joinedUids.first : null;
    }
  }

  bool get _ghost => isGhostViewer(context);

  Future<void> _seatTap(int seat) async {
    if (_ghost || !_isReal || _seatBusy) return;
    final myId = supabase.auth.currentUser?.id;
    if (myId == null) return;
    final occupant = _seatOccupants[seat];
    final messenger = ScaffoldMessenger.of(context);

    if (occupant?.id == myId) {
      setState(() => _seatBusy = true);
      _leavingSeat = true; // my own step-down: the seat's delete that follows is not "the host removed you"
      try {
        await supabase.rpc(
          'release_seat',
          params: {'p_stream_id': widget.stream.id},
        );
        await _switchRtcRole(asBroadcaster: false);
        if (mounted) {
          setState(() {
            _seatOccupants.remove(seat);
            _mySeat = null;
            _myMuted = false;
          });
        }
      } catch (e) {
        if (mounted) {
          messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
        }
      } finally {
        _leavingSeat = false;
        if (mounted) setState(() => _seatBusy = false);
      }
      return;
    }
    if (occupant != null) {
      await _openUser(occupant); // profile and report
      return;
    }
    if (_lockedSeats.contains(seat)) {
      messenger.showSnackBar(SnackBar(content: Text('Seat $seat is locked')));
      return;
    }

    setState(() => _seatBusy = true);
    try {
      // Video seats are host-approval-gated (same request_pk_seat/
      // approve_pk_seat_request flow PK battles use) — actually publishing
      // mic audio happens once the approval lands via the seat INSERT
      // Realtime callback above, not here.
      await supabase.rpc(
        'request_pk_seat',
        params: {'p_stream_id': widget.stream.id},
      );
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Request sent — waiting for the host')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _seatBusy = false);
    }
  }

  Future<void> _toggleMyMute() async {
    final next = !_myMuted;
    setState(() => _myMuted = next);
    try {
      await _muteMyMic(next);
      await supabase.rpc(
        'set_seat_mute',
        params: {'p_stream_id': widget.stream.id, 'p_muted': next},
      );
    } catch (e) {
      if (mounted) {
        setState(() => _myMuted = !next);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  /// Logs presence in `live_stream_viewers`, which a trigger uses to keep
  /// `live_streams.viewer_count` accurate — Agora's own onUserJoined isn't
  /// reliable for this: its Live Broadcasting profile doesn't report
  /// audience-role joins to other participants (by design, for scale), so
  /// the host was never actually finding out a viewer had shown up.
  Future<void> _logViewerJoin() async {
    try {
      await supabase.rpc(
        'join_live_stream',
        params: {'p_stream_id': widget.stream.id},
      );
      // my own vehicle / entry effect plays now, from what I have equipped (see playMyEntry)
      if (mounted && !_ghost) {
        unawaited(playMyEntry(_effects, meId: supabase.auth.currentUser?.id, me: context.read<AuthController>().user));
      }
    } catch (e) {
      // Banned from live, or removed by the host: this must stop the join (the
      // server has already refused it). Anything else is best-effort — a missed
      // count beats a broken screen.
      if (isLiveAccessError(e)) _leaveDenied(friendlyError(e));
    }
  }

  /// Out of the room, with the reason, because the server won't let this user in.
  void _leaveDenied(String message) {
    if (_accessDeniedHandled || !mounted) return;
    _accessDeniedHandled = true;
    leaveLiveBecauseDenied(context, message);
  }


  // ---- what the connection reports, whichever server it comes from (Agora's handler and the MS cloud adapter both call these)

  void _onVolume(List<AudioVolumeInfo> speakers) {
    if (_onLiveKit) _bindLiveKitSeats();
    final next = _speaking.seatsFor(
      speakers,
      occupants: _seatOccupants,
      hostId: widget.stream.host.id,
      mySeat: _mySeat,
      meMuted: _myMuted,
    );
    final hostNow = _speaking.hostTalking(
      speakers,
      iAmHost: false,
      meMuted: _myMuted,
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

  void _onRemoteJoined(int remoteUid) {
    _waitTimer?.cancel();
    _joinedUids.add(remoteUid);
    if (mounted) {
      setState(() {
        _waitingTooLong = false;
        _recomputeRemoteUid();
      });
    }
  }

  void _onRemoteOffline(int remoteUid) {
    _joinedUids.remove(remoteUid);
    if (mounted) setState(_recomputeRemoteUid);
  }

  /// On MS cloud everybody's uid is worked out from their account id, so a seat's voice is known without waiting for the seat row to carry it.
  void _bindLiveKitSeats() {
    for (final e in _seatOccupants.entries) {
      _speaking.bindSeat(e.key, liveKitUidOf(e.value.id));
    }
    _speaking.hostUid = liveKitUidOf(widget.stream.host.id);
  }

  /// The live on MS cloud: join as a viewer (a seat later makes this phone a speaker through [_switchRtcRole]).
  Future<void> _joinLiveKit() async {
    try {
      _hostAgoraUid = liveKitUidOf(widget.stream.host.id);
      _speaking.hostUid = _hostAgoraUid;
      final session = await LiveKitSession.start(
        roomName: widget.stream.id,
        asBroadcaster: false,
        audioOnly: false,
        hostIdentity: widget.stream.host.id,
        events: LiveKitEvents(
          onJoined: (uid) {
            _myAgoraUid = uid;
            _syncMySeatUid();
          },
          // which room this phone is in now (the live's own, or a PK battle's): the switcher must know
          onJoinedRoom: (room) => _pkSwitcher?.markJoined(room),
          onVolume: _onVolume,
          onUserJoined: _onRemoteJoined,
          onUserOffline: _onRemoteOffline,
          // the host's picture appeared, went away or changed
          onVideoChanged: () {
            if (mounted) setState(() {});
          },
          onMyLink: (q) {
            if (mounted) _link.mine(q);
          },
          onHostLink: (q) {
            if (mounted) _link.host(q);
          },
          onReconnecting: (r) {
            if (mounted) setState(() => _reconnecting = r);
          },
          onFailed: (message) {
            if (!mounted) return;
            setState(() {
              _connectionFailure = message;
              _joinError = message;
            });
          },
        ),
      );
      if (!mounted) {
        unawaited(session.release());
        return;
      }
      setState(() => _lk = session);
      // the first connect reported its room before this screen held the session: a battle that was already on could not switch yet, so say it again now
      _pkSwitcher?.markJoined(session.currentRoom);
      // joined fine, but nothing from the host after a while: say so instead of an endless spinner
      _waitTimer = Timer(const Duration(seconds: 8), () {
        if (mounted && _remoteUid == null) {
          setState(() => _waitingTooLong = true);
        }
      });
    } catch (e) {
      if (isLiveAccessError(e)) {
        _leaveDenied(friendlyError(e));
      } else if (mounted) {
        setState(() => _joinError = friendlyError(e));
      }
    }
  }

  /// Seat claimed (true) or given up (false): the phone starts or stops publishing its microphone, on whichever server the live is.
  Future<void> _switchRtcRole({required bool asBroadcaster}) async {
    final lk = _lk;
    if (lk != null) return lk.switchRole(asBroadcaster: asBroadcaster);
    final engine = _engine;
    if (engine == null) return;
    return AgoraService.instance.switchRole(engine, channelName: widget.stream.id, asBroadcaster: asBroadcaster);
  }

  /// Mute / unmute this phone's own microphone stream.
  Future<void> _muteMyMic(bool muted) async {
    final lk = _lk;
    if (lk != null) return lk.setMicEnabled(!muted);
    await _engine?.muteLocalAudioStream(muted);
  }

  Future<void> _joinReal() async {
    if (_onLiveKit) return _joinLiveKit();
    try {
      final engine = await AgoraService.instance.ensureEngine();
      final token = await AgoraService.instance.fetchToken(
        channelName: widget.stream.id,
        asBroadcaster: false,
      );
      engine.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (connection, elapsed) {
            _pkSwitcher?.markJoined(connection.channelId ?? '');
            _myAgoraUid = connection.localUid;
            _syncMySeatUid();
          },
          onAudioVolumeIndication: (connection, speakers, speakerNumber, totalVolume) => _onVolume(speakers),
          onUserJoined: (connection, remoteUid, elapsed) {
            _onRemoteJoined(remoteUid);
            if (_pkStage) unawaited(AgoraService.instance.setRemoteBattleQuality(engine, remoteUid, low: true));
          },
          onUserOffline: (connection, remoteUid, reason) => _onRemoteOffline(remoteUid),
          onError: (err, msg) {
            if (mounted) setState(() => _joinError = agoraErrorMessage(err, msg));
          },
          onNetworkQuality: (connection, remoteUid, txQuality, rxQuality) {
            if (!mounted) return;
            final q = linkOfAgora(txQuality, rxQuality);
            if (remoteUid == 0) {
              _link.mine(q); // this phone
            } else if (remoteUid == _remoteUid) {
              _link.host(q); // the host, as the server sees them
            }
          },
          onConnectionStateChanged: (connection, state, reason) {
            CrashReporting.log('connection: $state / $reason');
            if (!mounted) return;
            final failed = state == ConnectionStateType.connectionStateFailed;
            setState(() {
              _reconnecting =
                  state == ConnectionStateType.connectionStateReconnecting;
              _connectionFailure = failed ? agoraFailureMessage(reason) : null;
              // a viewer who never got in sees the reason, not a spinner
              if (failed) _joinError = _connectionFailure;
            });
          },
        ),
      );
      AgoraService.instance.registerAutoTokenRenewal(
        engine,
        channelName: widget.stream.id,
        asBroadcaster: false,
      );
      await engine.enableAudioVolumeIndication(
        interval: 300,
        smooth: 3,
        reportVad: true,
      );
      await engine.joinChannel(
        token: token.token,
        channelId: token.channelName,
        uid: token.uid,
        options: const ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: ClientRoleType.clientRoleAudience,
          // Left unset (null) these default to "on" per Agora's docs, but
          // that default has been unreliable across native platform-channel
          // serialization in some SDK builds — audience joins the channel
          // fine but never actually receives the host's tracks. Explicit
          // beats implicit here.
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
          publishCameraTrack: false,
          publishMicrophoneTrack: false,
        ),
      );
      if (mounted) setState(() => _engine = engine);
      // Joined the channel fine, but if no remote user shows up in a
      // reasonable window, that's a real signal worth surfacing distinctly
      // from "still connecting" — most likely the host has ended, or (if
      // this keeps happening) a join/subscribe bug worth another look.
      _waitTimer = Timer(const Duration(seconds: 8), () {
        if (mounted && _remoteUid == null)
          setState(() => _waitingTooLong = true);
      });
    } catch (e) {
      if (isLiveAccessError(e)) {
        _leaveDenied(friendlyError(e));
      } else if (mounted) {
        setState(() => _joinError = friendlyError(e));
      }
    }
  }

  Future<void> _loadRealChat() async {
    // A new arrival sees only what is said from now on: no earlier chat. The room listens FIRST and
    // then, once the channel is really subscribed, reads the last few seconds only to catch this user's
    // own join row (its entry effect can land before the channel is up, and Realtime never replays).
    // No lines are shown from that read.
    final meId = context.read<AuthController>().user?.id;
    // the first lines of my own chat: my "joined" notice and the house-rules warning under it (the panel can switch it off or change it)
    _chat.addAll(arrivalLines(me: context.read<AuthController>().user, warning: LiveWarningStore.instance.video));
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
          callback: (payload) async {
            final senderId = payload.newRecord['sender_id'] as String;
            final profileRow = await ProfileCache.instance.get(senderId);
            final sender = profileRow != null
                ? AppUser.fromRow(profileRow)
                : AppUser(id: senderId, name: 'Someone', username: '@user');
            if (!mounted) return;
            // A gift or an entry from someone: play it on screen, not just as
            // a line.
            final wallet = context.read<WalletController>();
            unawaited(
              _effects.handleRow(
                payload.newRecord,
                meId: context.read<AuthController>().user?.id,
                senderName: sender.name,
                sender: sender,
                giftById: wallet.giftById,
                loadItems: StoreRepository().itemsByIds,
              ),
            );
            // my own "joined" line is already the first line of my chat (arrivalLines): the shared one is not shown to its author
            if (senderId == meId &&
                payload.newRecord['kind'] == 'system' &&
                '${payload.newRecord['body']}'.startsWith('joined') &&
                LiveWarningStore.instance.video.enabled) {
              return;
            }
            // someone the user blocked: no chat line
            if (BlocksController.instance.isBlocked(senderId)) return;
            // an emote from the host or someone on a seat plays over their picture circle, and ALSO stays a chat line ("Name 😀", like a gift)
            _emotes.handleRow(
              payload.newRecord,
              hasCircle: (id) => id == widget.stream.host.id || _seatOccupants.values.any((u) => u.id == id),
            );
            setState(
              () => _chat.add(
                _chatLineFromRow(payload.newRecord, {sender.id: sender}),
              ),
            );
          },
        )
        .subscribe((status, [error]) {
          // the live data link (chat): a drop that lasts is told to the person as an internet problem (RoomLink)
          if (mounted) _link.server(up: status == RealtimeSubscribeStatus.subscribed);
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(catchUpOwnEntry(widget.stream.id, _effects, meId: meId, me: context.read<AuthController>().user));
          }
        });
  }

  LiveChatLine _chatLineFromRow(
    Map<String, dynamic> row,
    Map<String, AppUser> profiles,
  ) {
    final sender =
        profiles[row['sender_id']] ??
        AppUser(
          id: row['sender_id'] as String,
          name: 'Someone',
          username: '@user',
        );
    return LiveChatLine(
      sender,
      chatTextOf(row['body'] as String),
      gift: row['kind'] == 'gift',
      system: row['kind'] == 'system',
      pinned: row['pinned'] as bool? ?? false,
      stickerUrl: row['kind'] == 'sticker' ? row['sticker_url'] as String? : null,
    );
  }

  /// See the same note in watch_audio_room_screen.dart — dispose() alone
  /// only covers a clean in-app exit; backgrounding/kill skips it, leaving
  /// a seat stuck occupied until the stale-presence cron sweep.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // back from the background: the PK battle may have moved on while this phone heard nothing
    if (state == AppLifecycleState.resumed) unawaited(_pk?.refresh(resync: true));
    if (state == AppLifecycleState.resumed) unawaited(_reconcileSeats());
    if (_isReal &&
        _mySeat != null &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached)) {
      final seat = _mySeat!;
      fireAndForget(supabase.rpc('release_seat', params: {'p_stream_id': widget.stream.id}));
      // Stop publishing too (see the same note in watch_audio_room_screen.dart).
      unawaited(_switchRtcRole(asBroadcaster: false));
      _speaking.unbindSeat(seat);
      _bumpSeat(seat);
      if (mounted) {
        setState(() {
          _seatOccupants.remove(seat);
          _mutedSeats.remove(seat);
          _mySeat = null;
          _myMuted = false;
        });
      } else {
        _mySeat = null;
      }
    }
  }


  /// The host ended the live (or it was ended as stale): take this viewer out
  /// of the room instead of leaving them on a dead stream.
  void _onHostEnded() {
    if (_hostEndedHandled || !mounted) return;
    _hostEndedHandled = true;
    final messenger = ScaffoldMessenger.of(context);
    final liveSession = context.read<ActiveLiveSessionController>();
    messenger.showSnackBar(
      SnackBar(content: Text('${widget.stream.host.name} ended the live')),
    );
    liveSession.end();
  }

  @override
  void dispose() {
    CrashReporting.log('left video live (watching)');
    CrashReporting.key('screen', 'none');
    WidgetsBinding.instance.removeObserver(this);
    if (_session.backHandler == _showCloseDialog) _session.backHandler = null;
    _stopEndWatch?.call();
    _opponentUidTimer?.cancel();
    _mod.dispose();
    _chatFocus.dispose();
    _waitTimer?.cancel();
    _heartbeat?.cancel();
    _msgController.dispose();
    _effects.dispose();
    _emotes.dispose();
    _link.dispose();
    _chatChannel?.unsubscribe();
    _seatSyncTimer?.cancel();
    _seatsChannel?.unsubscribe();
    _seatStreamChannel?.unsubscribe();
    _pk?.removeListener(_pkStageChanged);
    _pk?.dispose();
    if (_isReal) {
      WakelockPlus.disable().catchError((_) {});
      AgoraService.instance.release();
      _lk?.release();
      fireAndForget(supabase.rpc(
          'leave_live_stream',
          params: {'p_stream_id': widget.stream.id},
        ));
      fireAndForget(supabase.rpc('release_seat', params: {'p_stream_id': widget.stream.id}));
    }
    _heartsCtl.dispose();
    super.dispose();
  }

  /// A tap on the heart: a heart floats at once and the number moves at once; the taps go to the server in a batch and everybody in the room sees the hearts and the sum (RoomHearts).
  void _like() {
    if (_ghost) return;
    _heartsCtl.tap();
    context.read<SessionController>().ensureLiked(widget.stream.id); // the person's own like (who liked) stays, once; tapping again never un-likes
  }

  /// Sends the composer's text; [reaction] (an emoji picked in the emoji sheet) is sent as a marked chat row instead and leaves what the person was typing alone.
  Future<void> _send({String? reaction}) async {
    final text = reaction != null ? reactionBody(reaction) : _msgController.text.trim();
    if (text.trim().isEmpty) return;
    if (reaction == null) _msgController.clear();
    if (_isReal) {
      final uid = context.read<AuthController>().user?.id;
      if (uid == null) return;
      try {
        await supabase.from('live_chat_messages').insert({
          'live_stream_id': widget.stream.id,
          'sender_id': uid,
          'body': text,
        });
      } catch (e) {
        if (!mounted) return;
        // a message the internet did not let through is given back to the person (their box was cleared when they tapped send) and can be tapped again
        VoidCallback? retry;
        if (reaction != null) {
          retry = () => _send(reaction: reaction);
        } else if (isNetworkError(e) && _msgController.text.isEmpty) {
          _msgController.text = text;
          retry = _send;
        }
        showSendFailure(context, e, onRetry: retry);
      }
      return;
    }
    final me = context.read<AuthController>().user ?? Mock.me;
    setState(() => _chat.add(LiveChatLine(me, chatTextOf(text))));
  }

  /// Everyone worth gifting: the host plus anyone currently seated, deduped
  /// by id (the host may also occupy a seat). Feeds the gift sheet's own
  /// avatar row, so picking who it goes to happens in that same sheet
  /// rather than a separate step.
  List<AppUser> _giftRecipients() {
    final byId = <String, AppUser>{widget.stream.host.id: widget.stream.host};
    for (final u in _seatOccupants.values) {
      byId[u.id] = u;
    }
    return byId.values.toList();
  }

  Future<void> _openGifts() async {
    final giftChoice = await showGiftSheet(
      context,
      hostName: widget.stream.host.name,
      recipients: pkGiftSheetRecipients(_giftRecipients(), _pk),
    );
    if (giftChoice == null || !mounted) return;
    final gift = giftChoice.gift;
    final me = context.read<AuthController>().user ?? Mock.me;
    final pk = _pk;
    final pkSide = pk == null
        ? null
        : pkGiftSideFor(
            pk,
            recipientId: giftChoice.recipient?.id,
            myHostId: widget.stream.host.id,
            sendToAll: giftChoice.sendToAll,
          );
    if (pk != null && pkSide != null) {
      // a gift to either host of a battle counts for that host's side (the other host is a recipient in the sheet)
      final side = await sendPkGift(context, pk, gift, giftChoice.quantity, to: pkSide);
      if (side != null && mounted) {
        _effects.enqueue(RoomEffect.gift(gift: gift, senderName: 'You', senderId: me.id, count: giftChoice.quantity, playSound: senderHearsOwnGift(micOpen: _mySeat != null)));
      }
      return;
    }
    final recipients = giftChoice.sendToAll
        ? _giftRecipients()
        : [if (giftChoice.recipient != null) giftChoice.recipient!];
    if (recipients.isEmpty) return;
    int? toAllCount;
    try {
      if (giftChoice.sendToAll && _isReal) {
        // one server action for everyone (host + seated, never me) and for the whole quantity: charged up front, one chat line
        // ("sent 10x Rose to 5 people")
        toAllCount = await context.read<WalletController>().sendGiftToAll(
          gift,
          liveStreamId: widget.stream.id,
          quantity: giftChoice.quantity,
          fallbackRecipients: recipients,
        );
      } else {
        // one server action per person, for the whole quantity (demo streams have no real people: the wallet refuses them with a message)
        for (final recipient in recipients) {
          await context.read<WalletController>().sendGift(
            gift,
            recipient,
            liveStreamId: _isReal ? widget.stream.id : null,
            quantity: giftChoice.quantity,
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      return;
    }
    if (!mounted) return;
    final label = giftChoice.sendToAll
        ? 'sent ${giftChoice.quantity}x ${gift.name} to ${toAllCount ?? recipients.length} people'
        : giftChoice.quantity > 1
        ? 'sent ${giftChoice.quantity}x ${gift.name}'
        : 'sent ${gift.name}';
    // The sender plays their own gift straight away; everyone else gets it from
    // the chat row send_gift writes (see RoomEffectController.onChatRow).
    _effects.enqueue(
      RoomEffect.gift(
        gift: gift,
        senderName: 'You',
        senderId: me.id,
        count: giftChoice.quantity,
        toAll: giftChoice.sendToAll,
        recipientCount: giftChoice.sendToAll ? (toAllCount ?? recipients.length) : null,
        playSound: senderHearsOwnGift(micOpen: _mySeat != null), // the sender hears their own gift unless a microphone is open (a seat)
      ),
    );
    // Demo streams have no Realtime chat feed, so echo the line locally.
    if (!_isReal) {
      setState(() => _chat.add(LiveChatLine(me, label, gift: true)));
    }
  }

  // Same 4-column icon-tile grid as the host's own Tools sheet
  // (tool_grid.dart) — was a plain ListTile list before, which looked
  // nothing like the host's screen despite covering the same actions.
  Future<void> _moreActions() async {
    await showToolGridSheet(
      context,
      title: 'More',
      tools: [
        ToolSpec(
          Icons.card_giftcard_rounded,
          'Gift',
          AppColors.gold,
          _openGifts,
        ),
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
        ToolSpec(
          Icons.notifications_none_rounded,
          'Notifications',
          const Color(0xFF818CF8),
          () => AppNav.notifications(context),
        ),
        if (FeatureFlags.directMessagesVisible) ToolSpec(Icons.inbox_rounded, 'Inbox', const Color(0xFF34D399), () {
          AppNav.open(context, const MessagesScreen());
        }),
        // mutes the sound of gift effects on THIS phone (matters most on a seat, where the microphone could send it back into the live)
        roomEffectToolSpec(context),
        ToolSpec(
          Icons.ios_share_rounded,
          'Share',
          AppColors.diamond,
          () => showShareSheet(
            context,
            title: '${widget.stream.host.name} is live on SABALIVE — join now!',
            url: liveShareUrl(widget.stream.id),
          ),
        ),
      ],
    );
  }

  // This widget is mounted by the app-root overlay in app.dart, not pushed
  // as a Navigator route. Back button handling is didPopRoute() above, not
  // PopScope/BackButtonListener — see live_broadcast_screen.dart's own
  // didPopRoute() doc comment for why.
  @override
  Widget build(BuildContext context) {
    final minimized = context.watch<ActiveLiveSessionController>().isMinimized;
    return minimized ? _buildMinimized() : _buildFull(context);
  }

  Widget _buildMinimized() {
    // See the same note in live_broadcast_screen.dart's own _buildMinimized
    // — no Material wrapper here, it silently swallows every tap on the
    // rest of the app underneath once given full-screen constraints.
    return Stack(
      children: [
        LiveMinimizedBubble(
          host: widget.stream.host,
          onTap: () => context.read<ActiveLiveSessionController>().restore(),
          onClose: _showCloseDialog,
        ),
      ],
    );
  }

  /// Leave / Minimize / Follow — shown from both the close (X) button and
  /// the system back gesture. "Follow & Leave" is a one-tap "before you go"
  /// shortcut; it only actually calls toggleFollow if not already
  /// following, then leaves either way. "Minimize" is hidden while already
  /// minimized (tapping the bubble's own X) — offering to minimize what's
  /// already minimized was confusing, so that state just shows Leave (and
  /// Follow & Leave).
  Future<void> _showCloseDialog() async {
    final session = context.read<SessionController>();
    final liveSession = context.read<ActiveLiveSessionController>();
    final following = session.isFollowing(widget.stream.host.id);
    final minimized = liveSession.isMinimized;
    final choice = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.bgElevated,
        title: Text(minimized ? 'Leave live?' : 'Leaving already?'),
        actions: [
          if (!minimized)
            TextButton(
              onPressed: () => Navigator.pop(context, 'minimize'),
              child: const Text('Minimize'),
            ),
          if (!following && !_ghost)
            TextButton(
              onPressed: () => Navigator.pop(context, 'follow'),
              child: const Text('Follow & Leave'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'leave'),
            child: const Text(
              'Leave',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'minimize':
        liveSession.minimize();
      case 'follow':
        session.toggleFollow(widget.stream.host.id);
        liveSession.end();
      case 'leave':
        liveSession.end();
    }
  }

  Widget _buildFull(BuildContext context) {
    final session = context.watch<SessionController>();
    final following = session.isFollowing(widget.stream.host.id);

    return Scaffold(
      backgroundColor: Colors.black,
      // The video stage keeps its size when the keyboard opens (resizing a live video
      // surface on every keyboard frame is slow and can crash some phones).
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_isReal)
            _realVideo()
          else
            AppThumb(
              seed: '${widget.stream.id}watch',
              borderRadius: 0,
              overlayOpacity: 0.1,
            ),
          // paint only: it must not catch the tap on the other host's frame in a PK battle (LiveScrim)
          const LiveScrim(),
          // Nothing here is laid out again for the keyboard: the video, top bar and seat strip stay
          // put (the strip and the side rail simply sit behind the keyboard), and only the chat and
          // the input bar are painted higher (KeyboardStable / KeyboardLift).
          KeyboardStable(
            // the system bar is counted twice under the input bar (SafeArea and the spacer), so it rests that much higher
            restInset: 2 * MediaQuery.viewPaddingOf(context).bottom,
            child: Stack(
              fit: StackFit.expand,
              children: [
              SafeArea(
              child: Column(
                children: [
                  _topBar(context, following, session),
                  const Spacer(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // while someone types, only the input box stays over the video
                      Expanded(child: KeyboardHide(child: KeyboardLift(child: _chatColumn()))),
                      KeyboardHide(child: _sideRail()),
                    ],
                  ),
                  const SizedBox(height: 10),
                  KeyboardLift(child: _inputBar()),
                  SizedBox(height: MediaQuery.viewPaddingOf(context).bottom + 6),
                ],
              ),
            ),
              // the guest seats, one above the other down the right-hand edge (out of the host's face);
              // they step aside while someone types
              if (_isReal && !_pkStage)
                Positioned(
                  right: 0,
                  top: MediaQuery.viewPaddingOf(context).top + 110,
                  child: KeyboardHide(
                    child: SeatColumn(
                      seatCount: _seatCount,
                      occupants: _seatOccupants,
                      lockedSeats: _lockedSeats,
                      mutedSeats: _mutedSeats,
                      speakingSeats: _speakingSeats,
                      hostId: widget.stream.host.id,
                      emotes: _emotes,
                      onSeatTap: _seatTap,
                      maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // (no Lucky Box here: it is the host's reward, so only the host's own screen shows it)
          // floating hearts
          Positioned(
            right: 6,
            bottom: 140,
            width: 60,
            height: 320,
            child: RoomHeartsLayer(hearts: _heartsCtl),
          ),
          // gift animation, for everyone in the room
          Positioned.fill(child: RoomEffectLayer(controller: _effects)),

          // PK battle: the 3-2-1 and the result, the same layer the hosts and the audio room's viewers have
          if (_pk != null) Positioned.fill(child: PkBattleEvents(controller: _pk!, watchedHostName: widget.stream.host.name)),
        ],
      ),
    );
  }

  Widget _realVideo() {
    final engine = _engine;
    final lk = _lk;
    if (lk != null) {
      // video PK: both hosts' pictures side by side, from the battle's shared room
      if (_pkStage && _pk != null) return _liveKitPkStage(lk);
      // MS cloud: the host's own picture, or the waiting / error text while there is none
      final track = lk.hostVideo;
      return track == null ? _waitingForVideo() : lk.video(track);
    }
    if (_pkStage && engine != null) return _pkVideoStage(engine);
    if (engine == null || _remoteUid == null) return _waitingForVideo();
    return AgoraVideoView(
      controller: VideoViewController.remote(
        rtcEngine: engine,
        canvas: VideoCanvas(uid: _remoteUid),
        connection: RtcConnection(channelId: widget.stream.id),
      ),
    );
  }

  /// What the live's picture area shows until the host's picture arrives: the reason it cannot, the "still nothing" text, or a spinner.
  Widget _waitingForVideo() {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: _joinError != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _joinError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              )
            : _waitingTooLong
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  "Still nothing from the host — they may have ended, "
                  "or there's a connection issue.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              )
            : CircularProgressIndicator(color: AppColors.primaryBright),
      ),
    );
  }

  Widget _topBar(
    BuildContext context,
    bool following,
    SessionController session,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListenableBuilder(listenable: _link, builder: (context, _) => ConnectionBanner(reconnecting: _reconnecting, failure: _connectionFailure, notice: _link.notice)),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: isRealId(widget.stream.host.id)
                          ? () =>
                                AppNav.userProfile(context, widget.stream.host)
                          : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // the host's emote plays over their picture circle here (they are the camera, not a seat)
                          EmoteOnAvatar(
                            controller: _emotes,
                            userId: widget.stream.host.id,
                            size: 32,
                            child: SpeakingWaves(
                              active: _hostSpeaking,
                              diameter: 32,
                              color: kHostWaveColor,
                              child: AppAvatar(
                                name: widget.stream.host.name,
                                imageUrl: widget.stream.host.avatarUrl,
                                frameUrl: widget.stream.host.frameUrl,
                                size: 32,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ScrollingName(
                                widget.stream.host.name,
                                style: const TextStyle(
                                  fontFamily: 'Poppins',
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                  color: Colors.white,
                                ),
                              ),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => showViewerListSheet(
                                  context,
                                  widget.stream.id,
                                  onUserTap: _openUser,
                                ),
                                child: Text(
                                  '${compactCount(_viewerCount)} watching · '
                                  '${_seatOccupants.length} on seat',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    color: Colors.white70,
                                    decoration: TextDecoration.underline,
                                    decorationColor: Colors.white38,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          ),
                        ],
                      ),
                    ),
                    ),
                    const SizedBox(width: 8),
                    if (!_ghost)
                    GestureDetector(
                      onTap: () => session.toggleFollow(widget.stream.host.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          gradient: following
                              ? null
                              : AppColors.primaryGradient,
                          color: following ? Colors.white24 : null,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          following ? 'Following' : 'Follow',
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.w600,
                            fontSize: 10.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
                ),
              ),
              const SizedBox(width: 8),
              const LiveBadge(),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _showCloseDialog,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chatColumn() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 220),
      padding: const EdgeInsets.only(left: 14, right: 6),
      // shrinkWrap — see the same note in watch_audio_room_screen.dart: an
      // un-shrinkwrapped Scrollable claims its whole box for hit-testing
      // regardless of content, which can swallow taps meant for whatever
      // sits underneath it.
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
                child: GestureDetector(
                  onTap: isRealId(line.user.id) ? () => _openUser(line.user) : null,
                  child: LiveChatLineBubble(key: ObjectKey(line), line: line, myName: _myName),
                ),
              );
            },
            ),
          ),
        ],
      ),
    );
  }

  Widget _sideRail() {
    if (_ghost) return const SizedBox.shrink();
    Widget item(
      IconData icon,
      String label,
      VoidCallback onTap, {
      Color? color,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.32),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color ?? Colors.white, size: 22),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: const TextStyle(fontSize: 10, color: Colors.white),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListenableBuilder(
            listenable: _heartsCtl,
            builder: (context, _) => item(
              Icons.favorite_rounded,
              compactCount(_heartsCtl.count),
              _like,
              color: AppColors.live,
            ),
          ),
          if (_mySeat != null)
            item(
              _myMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
              _myMuted ? 'Unmute' : 'Mute',
              _toggleMyMute,
              color: _myMuted ? AppColors.danger : Colors.white,
            ),
        ],
      ),
    );
  }

  // Same structure/order as live_broadcast_screen.dart's own _bottomBar():
  // More, Emoji, Gift, input pill, then a separate circular Send button —
  // was previously More/Gift/Emoji with the send icon inline in the pill,
  // which drifted from the host screen after that one got its own updates.
  Widget _inputBar() {
    if (_ghost) return const GhostWatchBar();
    return LiveChatComposer(
      controller: _msgController,
      focusNode: _chatFocus,
      onSend: _send,
      chatOff: _mod.chatOff,
      myId: supabase.auth.currentUser?.id,
      people: _mentionPeople,
      leading: [
        _barIcon(Icons.more_horiz_rounded, _moreActions),
        _barIcon(Icons.emoji_emotions_outlined, _openQuickEmoji),
        _barIcon(Icons.card_giftcard_rounded, _openGifts),
      ],
    );
  }

  String? get _myName => context.read<AuthController>().user?.name;

  /// Who "@" can tag: the host, whoever is on a seat, and people who chatted recently.
  List<AppUser> _mentionPeople() {
    final byId = <String, AppUser>{widget.stream.host.id: widget.stream.host};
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

  /// A tap on someone's name: their profile and report (anyone); a viewer is never offered the host's tools.
  Future<void> _openUser(AppUser user) async {
    if (_ghost) {
      AppNav.userProfile(context, user);
      return;
    }
    final seat = _seatOf(user.id);
    await showUserActionsSheet(
      context,
      user: user,
      streamId: widget.stream.id,
      moderation: _mod,
      seat: seat,
      seatMuted: seat != null && _mutedSeats.contains(seat),
    );
  }

  Widget _barIcon(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }

  /// Emoji / GIF picker — its contents are managed from the admin panel. A
  /// plain emoji goes out as a normal chat message; a GIF as its own message.
  Future<void> _openQuickEmoji() async {
    final picked = await showLiveEmojiSheet(context);
    if (picked == null || !mounted) return;
    if (picked.isGif) {
      if (!_isReal) return; // demo streams have no chat to send into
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
    await _send(reaction: emoji);
  }
}

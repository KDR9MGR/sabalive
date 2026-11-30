import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/background.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/tiles.dart';
import 'live_chrome.dart';
import 'live_widgets.dart';
import '../../core/widgets/share_sheet.dart';

enum _Seat { empty, occupied, requested, you }

/// Audio party room with speaker seats and seat-request flow (mock).
class AudioRoomScreen extends StatefulWidget {
  const AudioRoomScreen({super.key});

  @override
  State<AudioRoomScreen> createState() => _AudioRoomScreenState();
}

class _AudioRoomScreenState extends State<AudioRoomScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  final _seats = <_Seat>[
    _Seat.occupied,
    _Seat.occupied,
    _Seat.occupied,
    _Seat.empty,
    _Seat.empty,
    _Seat.empty,
    _Seat.empty,
    _Seat.empty,
  ];
  static const _seatNames = ['Ali Khan', 'Cute Rose', 'Star Boy'];
  final _lines = List<MockChatLine>.of(mockLiveChat.take(5));
  bool _muted = false;
  final _mutedSeats = <int>{};
  bool _speaker = true;
  bool _isHost = false;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _isHost = ModalRoute.of(context)?.settings.arguments == 'HOST';
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  Future<void> _tapSeat(int i) async {
    final s = _seats[i];
    if (s == _Seat.empty) {
      setState(() => _seats[i] = _Seat.requested);
      showMock(context, 'Seat requested — waiting for host approval…');
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      if (!mounted || _seats[i] != _Seat.requested) return;
      setState(() => _seats[i] = _Seat.you);
      showMock(context, 'Host approved. You are on seat ${i + 1}.');
    } else if (s == _Seat.requested) {
      setState(() => _seats[i] = _Seat.empty);
    } else if (s == _Seat.you) {
      final leave = await confirmDialog(
        context,
        title: 'Leave seat?',
        message: 'You will go back to the audience.',
        confirmLabel: 'Leave Seat',
      );
      if (leave && mounted) setState(() => _seats[i] = _Seat.empty);
    } else if (_isHost) {
      showNeonSheet<void>(
        context,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MenuRow(
                icon: Icons.mic_off,
                title: 'Mute speaker',
                onTap: () {
                  Navigator.pop(ctx);
                  setState(
                    () => _mutedSeats.contains(i)
                        ? _mutedSeats.remove(i)
                        : _mutedSeats.add(i),
                  );
                },
              ),
              MenuRow(
                icon: Icons.person_remove,
                title: 'Move to audience',
                iconColor: AppColors.live,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _seats[i] = _Seat.empty);
                },
              ),
            ],
          ),
        ),
      );
    } else if (s == _Seat.occupied) {
      Navigator.pushNamed(
        context,
        AppRoutes.userProfile,
        arguments: _seatNames[i % _seatNames.length],
      );
    }
  }

  Future<void> _invite() async {
    final p = await showFriendPicker(
      context,
      title: 'Invite to room',
      actionLabel: 'Invite',
    );
    if (!mounted) return;
    if (p != null && p.isNotEmpty) {
      showMock(context, 'Invited ${p.length} friend(s).');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.royalBlack,
      body: AppBackground(
        intensity: 1.3,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                child: Row(
                  children: [
                    HeaderBack(onTap: () => Navigator.maybePop(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.gold),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'Music & Chill',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              'Room ID: 87236   •   256 Online',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const FollowButton(),
                    const SizedBox(width: 8),
                    RoundAction(
                      icon: Icons.share,
                      size: 36,
                      onTap: () =>
                          showShareSheet(context, title: 'Share this room'),
                    ),
                    const SizedBox(width: 6),
                    RoundAction(
                      icon: Icons.more_horiz,
                      size: 36,
                      onTap: () => showRoomMore(
                        context,
                        isHost: _isHost,
                        audioRoom: true,
                      ),
                    ),
                  ],
                ),
              ),
              // Host
              const SizedBox(height: 6),
              SizedBox(
                height: 168,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _wave,
                      builder: (_, _) => CustomPaint(
                        size: const Size(double.infinity, 110),
                        painter: _WavePainter(_wave.value),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MockAvatar(
                          name: _isHost ? 'You' : 'Angel Queen',
                          size: 88,
                          ringWidth: 3,
                          crown: true,
                          badge: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              gradient: AppColors.emeraldGradient,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.gold),
                            ),
                            child: const Text(
                              'HOST',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _isHost ? 'You' : 'Angel Queen',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Seats
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 4,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 4,
                  childAspectRatio: 0.82,
                  children: [for (var i = 0; i < _seats.length; i++) _seat(i)],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                  child: ChatList(lines: _lines),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                child: Column(
                  children: [
                    ChatInput(
                      onSend: (t) => setState(
                        () => _lines.add(MockChatLine('You', t, level: 30)),
                      ),
                      trailing: [
                        RoundAction(
                          icon: Icons.card_giftcard,
                          onTap: () => showGiftSheet(
                            context,
                            onSent: (g) {
                              setState(
                                () => _lines.add(
                                  MockChatLine(
                                    'You',
                                    'Sent ${g.name} x1',
                                    level: 30,
                                  ),
                                ),
                              );
                              showMock(context, '${g.name} sent! (mock)');
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        RoundAction(
                          icon: _muted ? Icons.mic_off : Icons.mic,
                          label: _muted ? 'Unmute' : 'Mute',
                          active: !_muted,
                          onTap: () => setState(() => _muted = !_muted),
                        ),
                        RoundAction(
                          icon: _speaker ? Icons.volume_up : Icons.volume_off,
                          label: 'Speaker',
                          active: _speaker,
                          onTap: () => setState(() => _speaker = !_speaker),
                        ),
                        RoundAction(
                          icon: Icons.person_add_alt_1,
                          label: 'Invite',
                          onTap: _invite,
                        ),
                        RoundAction(
                          icon: Icons.emoji_events,
                          label: 'Ranking',
                          onTap: () =>
                              Navigator.pushNamed(context, AppRoutes.rankings),
                        ),
                        RoundAction(
                          icon: Icons.exit_to_app,
                          label: 'Leave',
                          color: AppColors.live,
                          onTap: () => Navigator.maybePop(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seat(int i) {
    final s = _seats[i];
    final name = s == _Seat.occupied
        ? _seatNames[i % _seatNames.length]
        : s == _Seat.you
        ? 'You'
        : null;
    return GestureDetector(
      onTap: () => _tapSeat(i),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              if (name != null)
                MockAvatar(
                  name: name,
                  size: 54,
                  ringColor: s == _Seat.you
                      ? AppColors.emeraldBright
                      : AppColors.gold,
                )
              else
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.5),
                    border: Border.all(
                      color: s == _Seat.requested
                          ? AppColors.emeraldBright
                          : AppColors.gold.withValues(alpha: 0.6),
                      width: 1.6,
                    ),
                  ),
                  child: s == _Seat.requested
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: AppColors.emeraldBright,
                          ),
                        )
                      : const Icon(
                          Icons.mic_none,
                          color: AppColors.gold,
                          size: 24,
                        ),
                ),
              if (s == _Seat.occupied || s == _Seat.you)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color:
                          ((s == _Seat.you && _muted) ||
                              _mutedSeats.contains(i))
                          ? AppColors.live
                          : AppColors.emerald,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black),
                    ),
                    child: Icon(
                      ((s == _Seat.you && _muted) || _mutedSeats.contains(i))
                          ? Icons.mic_off
                          : Icons.mic,
                      size: 10,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            switch (s) {
              _Seat.empty => 'Join Now',
              _Seat.requested => 'Requested',
              _ => name ?? '',
            },
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: s == _Seat.empty ? AppColors.gold : Colors.white,
            ),
          ),
          Text(
            '${i + 1}',
            style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Small back button reused by full-bleed room screens.
class HeaderBack extends StatelessWidget {
  const HeaderBack({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return RoundAction(
      icon: Icons.arrow_back_ios_new_rounded,
      size: 38,
      onTap: onTap,
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = AppColors.emeraldBright.withValues(alpha: 0.85);
    final cx = size.width / 2;
    const bars = 40;
    final gap = size.width / bars;
    for (var i = 0; i < bars; i++) {
      final x = i * gap + gap / 2;
      final dist = ((x - cx).abs() / cx).clamp(0.0, 1.0);
      final amp = (1 - dist) * 0.85 + 0.12;
      final h =
          (math.sin(t * math.pi * 2 + i * 0.55).abs() * amp) *
              size.height *
              0.55 +
          5;
      canvas.drawLine(
        Offset(x, size.height / 2 - h / 2),
        Offset(x, size.height / 2 + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => old.t != t;
}

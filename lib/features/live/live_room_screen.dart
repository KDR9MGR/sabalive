import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import 'live_chrome.dart';
import 'live_widgets.dart';
import 'live_extras_screens.dart';

/// Video live room. Pass `'HOST'` as the route argument for host mode,
/// otherwise the argument is the host name being watched.
class LiveRoomScreen extends StatefulWidget {
  const LiveRoomScreen({super.key});

  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  final _lines = List<MockChatLine>.of(mockLiveChat);
  final _scroll = ScrollController();
  final _hearts = FloatingHeartsController();
  Timer? _timer;
  int _seconds = 45 * 60 + 32;
  NetState _net = NetState.good;
  bool _muted = false;
  bool _effects = false;

  bool _isHost = false;
  String _host = 'Angel Queen';
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final a = ModalRoute.of(context)?.settings.arguments;
    if (a == 'HOST') {
      _isHost = true;
      _host = 'You';
      _seconds = 0;
    } else if (a is String) {
      _host = a;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _net == NetState.good) setState(() => _seconds++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  String get _clock {
    final h = (_seconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((_seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (_seconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  void _add(MockChatLine l) {
    setState(() => _lines.add(l));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 60,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _end() async {
    final ok = await confirmDialog(
      context,
      title: 'End live stream?',
      message: 'Your viewers will be disconnected and the live will stop.',
      confirmLabel: 'End Live',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await showLiveSummary(context, _clock);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _net == NetState.failed;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MockPhoto(seed: _host, radius: 0, shade: false, iconAlpha: 0.14),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xAA000000),
                  Colors.transparent,
                  Color(0xCC000000),
                ],
                stops: [0, 0.35, 1],
              ),
            ),
          ),
          if (_effects)
            const Align(
              alignment: Alignment(0, -0.2),
              child: Icon(
                Icons.auto_awesome,
                size: 72,
                color: AppColors.goldLight,
              ),
            ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: HostChip(
                            name: _host,
                            isHost: _isHost,
                            onTap: _isHost
                                ? null
                                : () => Navigator.pushNamed(
                                    context,
                                    AppRoutes.userProfile,
                                    arguments: _host,
                                  ),
                          ),
                        ),
                      ),
                      RoundAction(
                        icon: Icons.more_horiz,
                        size: 34,
                        onTap: () => showRoomMore(context, isHost: _isHost),
                      ),
                      const SizedBox(width: 6),
                      RoundAction(
                        icon: Icons.close,
                        size: 34,
                        onTap: _isHost
                            ? _end
                            : () => Navigator.maybePop(context),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    children: [
                      const LiveBadge(),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.circle,
                              size: 8,
                              color: AppColors.live,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _clock,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => _isHost
                            ? Navigator.pushNamed(
                                context,
                                AppRoutes.liveModeration,
                              )
                            : showAudienceSheet(context),
                        child: const ViewerBadge(
                          count: '52.8K',
                          icon: Icons.groups,
                        ),
                      ),
                      const SizedBox(width: 6),
                      NetIndicator(
                        state: _net,
                        onTap: () => setState(() => _net = nextNet(_net)),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () =>
                            Navigator.pushNamed(context, AppRoutes.rankings),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.7),
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.emoji_events,
                                size: 14,
                                color: AppColors.gold,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Top 1',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                NetBanner(
                  state: _net,
                  onRetry: () => setState(() => _net = NetState.reconnecting),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 0, 8),
                          child: SizedBox(
                            width: MediaQuery.sizeOf(context).width * 0.68,
                            height: 210,
                            child: ChatList(lines: _lines, controller: _scroll),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 10,
                        top: 4,
                        child: Column(
                          children: [
                            _side(
                              'PK Battle',
                              Icons.flash_on,
                              AppColors.purple,
                              () => Navigator.pushNamed(context, AppRoutes.pk),
                            ),
                            const SizedBox(height: 10),
                            _side(
                              'Lucky Box',
                              Icons.inventory_2,
                              AppColors.gold,
                              () => Navigator.pushNamed(
                                context,
                                AppRoutes.luckyBox,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _side(
                              'Ranking',
                              Icons.leaderboard,
                              AppColors.emeraldBright,
                              () => Navigator.pushNamed(
                                context,
                                AppRoutes.rankings,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _side(
                              'Top Gifters',
                              Icons.workspace_premium,
                              AppColors.pink,
                              () => showAudienceSheet(context, initial: 1),
                            ),
                          ],
                        ),
                      ),
                      Positioned.fill(
                        child: FloatingHearts(controller: _hearts),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  child: Column(
                    children: [
                      if (_isHost) _hostBar(),
                      if (_isHost) const SizedBox(height: 8),
                      Opacity(
                        opacity: blocked ? 0.4 : 1,
                        child: IgnorePointer(
                          ignoring: blocked,
                          child: ViewerBar(
                            onSend: (t) =>
                                _add(MockChatLine('You', t, level: 30)),
                            onGift: () => showGiftSheet(
                              context,
                              onSent: (g) {
                                _add(
                                  MockChatLine(
                                    'You',
                                    'Sent ${g.name} x1',
                                    level: 30,
                                  ),
                                );
                                showMock(context, '${g.name} sent! (mock)');
                              },
                            ),
                            onHeart: _hearts.burst,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hostBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        RoundAction(
          icon: _muted ? Icons.mic_off : Icons.mic,
          label: _muted ? 'Unmute' : 'Mute',
          active: !_muted,
          onTap: () => setState(() => _muted = !_muted),
        ),
        RoundAction(
          icon: Icons.cameraswitch,
          label: 'Flip',
          onTap: () => showMock(context, 'Camera flipped (mock).'),
        ),
        RoundAction(
          icon: Icons.auto_awesome,
          label: 'Effects',
          active: _effects,
          onTap: () {
            setState(() => _effects = true);
            showEffectsSheet(context);
          },
        ),
        RoundAction(
          icon: Icons.groups,
          label: 'Guests',
          onTap: () => Navigator.pushNamed(
            context,
            AppRoutes.multiGuest,
            arguments: 'HOST',
          ),
        ),
        RoundAction(
          icon: Icons.call_end,
          label: 'End',
          color: AppColors.live,
          onTap: _end,
        ),
      ],
    );
  }

  Widget _side(String label, IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.6),
              border: Border.all(color: color, width: 1.6),
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 10),
              ],
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

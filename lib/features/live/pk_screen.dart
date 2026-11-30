import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';
import 'live_widgets.dart';
import 'live_extras_screens.dart';
import '../../core/widgets/share_sheet.dart';

/// PK battle: two hosts, timer, score bar, supporters, mission.
/// Scores are static placeholders — real scoring must be server-side.
class PkScreen extends StatefulWidget {
  const PkScreen({super.key});

  @override
  State<PkScreen> createState() => _PkScreenState();
}

class _PkScreenState extends State<PkScreen> {
  static const _leftScore = 680520;
  static const _rightScore = 512980;
  static const _start = 4 * 60 + 32;

  int _left = _start;
  Timer? _timer;
  bool _ended = false;
  int _tab = 2;
  final _lines = <MockChatLine>[
    const MockChatLine('Star Boy', 'Sent Super Car x1', level: 78),
    const MockChatLine('Cute Rose', 'Amazing PK!', level: 72),
    const MockChatLine('Ali Khan', 'Support Angel Queen', level: 65),
    const MockChatLine('Zara Malik', 'Go Go Go...', level: 60),
    const MockChatLine('Dream Girl', 'Lovely Battle', level: 68),
  ];

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left = (_left - 1).clamp(0, _start));
      if (_left == 0 && !_ended) {
        t.cancel();
        _ended = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _showResult());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _restart() {
    setState(() {
      _left = _start;
      _ended = false;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left = (_left - 1).clamp(0, _start));
      if (_left == 0 && !_ended) {
        t.cancel();
        _ended = true;
        _showResult();
      }
    });
  }

  void _showResult() {
    if (!mounted) return;
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.emoji_events, color: AppColors.gold, size: 60),
            const GoldText('Angel Queen wins!', size: 24),
            const SizedBox(height: 4),
            Text(
              '${formatNum(_leftScore)}  vs  ${formatNum(_rightScore)}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 6),
            const Text(
              'Result rules (winner / tie) are pending client confirmation.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            GreenButton(
              label: 'Watch Again',
              icon: Icons.replay,
              onPressed: () {
                Navigator.pop(ctx);
                _restart();
              },
            ),
          ],
        ),
      ),
    );
  }

  String get _clock {
    final m = (_left ~/ 60).toString().padLeft(2, '0');
    final s = (_left % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  /// Opens the PK Center on the matching tab (the Battle tab stays here).
  void _info(int i) {
    if (i == 2) {
      setState(() => _tab = 2);
      return;
    }
    const map = {0: 0, 1: 1, 3: 2, 4: 3};
    Navigator.pushNamed(context, AppRoutes.pkCenter, arguments: map[i]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.royalBlack,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF051A0B), Color(0xFF020602)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
                child: Row(
                  children: [
                    const BrandMark(size: 30),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.gold),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.flash_on, color: AppColors.gold, size: 16),
                          SizedBox(width: 4),
                          Text(
                            'PK Battle',
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                          SizedBox(width: 4),
                          Icon(Icons.flash_on, color: AppColors.gold, size: 16),
                        ],
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => showAudienceSheet(context),
                      child: const ViewerBadge(
                        count: '52.8K',
                        icon: Icons.groups,
                      ),
                    ),
                    const SizedBox(width: 6),
                    RoundAction(
                      icon: Icons.share,
                      size: 34,
                      onTap: () =>
                          showShareSheet(context, title: 'Share this PK'),
                    ),
                    const SizedBox(width: 6),
                    RoundAction(
                      icon: Icons.close,
                      size: 34,
                      onTap: () => Navigator.maybePop(context),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _hostCard(mockHosts[0], AppColors.pink),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.shield,
                          color: AppColors.gold,
                          size: 30,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _hostCard(mockHosts[1], AppColors.blue),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 250,
                      child: Stack(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _side(mockHosts[0].name, '28.6K', const [
                                  (Icons.local_florist, AppColors.pink, 'x66'),
                                  (
                                    Icons.directions_car,
                                    AppColors.emeraldBright,
                                    'x5',
                                  ),
                                ]),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: _side(mockHosts[1].name, '24.2K', const [
                                  (
                                    Icons.workspace_premium,
                                    AppColors.gold,
                                    'x99',
                                  ),
                                  (Icons.castle, Color(0xFFD9A8FF), 'x3'),
                                ]),
                              ),
                            ],
                          ),
                          const Center(
                            child: Text(
                              'VS',
                              style: TextStyle(
                                fontSize: 54,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                color: AppColors.gold,
                                shadows: [
                                  Shadow(color: Colors.black, blurRadius: 12),
                                  Shadow(
                                    color: AppColors.orange,
                                    blurRadius: 24,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Score bar
                    Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          height: 28,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: _leftScore,
                                  child: Container(
                                    alignment: Alignment.centerLeft,
                                    padding: const EdgeInsets.only(left: 10),
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Color(0xFFFF2D87),
                                          Color(0xFFFF6A9E),
                                        ],
                                      ),
                                    ),
                                    child: Text(
                                      formatNum(_leftScore),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: _rightScore,
                                  child: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 10),
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Color(0xFF3B7BFF),
                                          Color(0xFF1A3FD6),
                                        ],
                                      ),
                                    ),
                                    child: Text(
                                      formatNum(_rightScore),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 22,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _left < 30
                                    ? AppColors.live
                                    : AppColors.gold,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.timer_outlined,
                                  size: 14,
                                  color: _left < 30
                                      ? AppColors.live
                                      : Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _clock,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: _supporters(
                            const ['186.5K', '102.3K', '58.7K'],
                            ['Ali', 'Zoya', 'Raza'],
                          ),
                        ),
                        const Icon(
                          Icons.workspace_premium,
                          color: AppColors.gold,
                          size: 38,
                        ),
                        Expanded(
                          child: _supporters(
                            const ['145.2K', '87.4K', '36.9K'],
                            ['Sara', 'Hamza', 'Nora'],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    NeonTabs(
                      labels: const [
                        'PK Rules',
                        'PK Records',
                        'PK Battle',
                        'PK Ranking',
                        'PK Rewards',
                      ],
                      icons: const [
                        Icons.menu_book,
                        Icons.bar_chart,
                        Icons.sports_mma,
                        Icons.emoji_events,
                        Icons.card_giftcard,
                      ],
                      selected: _tab,
                      onChanged: _info,
                      padding: EdgeInsets.zero,
                      height: 34,
                      fontSize: 12.5,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: SizedBox(
                            height: 170,
                            child: ChatList(lines: _lines),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 5,
                          child: GestureDetector(
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.pkCenter,
                              arguments: 3,
                            ),
                            child: _mission(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: ChatInput(
                  onSend: (t) => setState(
                    () => _lines.add(MockChatLine('You', t, level: 30)),
                  ),
                  trailing: [
                    RoundAction(
                      icon: Icons.card_giftcard,
                      color: AppColors.gold,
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
                    RoundAction(
                      icon: Icons.close,
                      color: AppColors.live,
                      onTap: () => Navigator.pushNamed(
                        context,
                        AppRoutes.liveRoom,
                        arguments: 'Angel Queen',
                      ),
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

  Widget _hostCard(MockUser h, Color accent) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.9), width: 1.3),
      ),
      child: Row(
        children: [
          MockAvatar(name: h.name, size: 32, ringWidth: 1.4),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Wrap(
                  spacing: 3,
                  runSpacing: 2,
                  children: [
                    LevelChip(h.level),
                    VipChip(label: 'VIP ${h.vip}'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 3),
          const FollowButton(iconOnly: true),
        ],
      ),
    );
  }

  Widget _side(
    String name,
    String viewers,
    List<(IconData, Color, String)> gifts,
  ) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.6)),
      ),
      child: MockPhoto(
        seed: name,
        radius: 13,
        iconAlpha: 0.18,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const LiveBadge(small: true),
                  ViewerBadge(count: viewers),
                ],
              ),
              const Spacer(),
              for (final g in gifts)
                Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(g.$1, color: g.$2, size: 20),
                      const SizedBox(width: 6),
                      Text(
                        g.$3,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.gold),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.workspace_premium,
                      color: AppColors.gold,
                      size: 13,
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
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
    );
  }

  Widget _supporters(List<String> pts, List<String> names) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (var i = 0; i < 3; i++)
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  MockAvatar(name: names[i], size: 40, ringWidth: 1.5),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      '${i + 1} ${pts[i]}',
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _mission() {
    return NeonCard(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.gps_fixed, color: AppColors.gold, size: 18),
              SizedBox(width: 5),
              Text('PK Mission', style: TextStyle(fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 6),
          for (final m in const [
            ('Start a PK Battle', '1/1', true),
            ('Win PK Battle', '0/1', false),
            ('Receive Gifts', '5K/10K', false),
            ('PK Duration', '≥ 5 Min', false),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  Icon(
                    m.$3 ? Icons.check_box : Icons.check_box_outline_blank,
                    size: 16,
                    color: m.$3 ? AppColors.emeraldBright : AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      m.$1,
                      style: const TextStyle(fontSize: 10.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    m.$2,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 10),
          const Row(
            children: [
              CoinIcon(size: 16),
              SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Reward: 50,000 Coins',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.gold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

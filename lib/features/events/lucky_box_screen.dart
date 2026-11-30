import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

enum _Phase { waiting, open, claimed, closed }

/// Lucky Box with timed phases and a board.
///
/// The client note mentions a "3 minute" interval and a "5 minute" opening
/// period — whether these are one cycle or separate countdowns is Pending
/// Confirmation, as are prizes, odds, eligibility and claim limits. The
/// timings below are placeholders in one place (the constants).
class LuckyBoxScreen extends StatefulWidget {
  const LuckyBoxScreen({super.key});

  @override
  State<LuckyBoxScreen> createState() => _LuckyBoxScreenState();
}

class _LuckyBoxScreenState extends State<LuckyBoxScreen>
    with SingleTickerProviderStateMixin {
  static const _waitSeconds = 3 * 60; // placeholder: next box appears
  static const _openSeconds = 5 * 60; // placeholder: box stays open

  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  _Phase _phase = _Phase.waiting;
  int _left = _waitSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    setState(() {
      _left--;
      if (_left <= 0) _advance();
    });
  }

  void _advance() {
    switch (_phase) {
      case _Phase.waiting:
        _phase = _Phase.open;
        _left = _openSeconds;
      case _Phase.open:
        _phase = _Phase.closed;
        _left = 8;
      case _Phase.claimed:
      case _Phase.closed:
        _phase = _Phase.waiting;
        _left = _waitSeconds;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _glow.dispose();
    super.dispose();
  }

  String get _clock {
    final m = (_left ~/ 60).toString().padLeft(2, '0');
    final s = (_left % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final (String label, String sub, Color c) = switch (_phase) {
      _Phase.waiting => (
        'Next box in',
        'Stay in the room — a box drops soon',
        AppColors.gold,
      ),
      _Phase.open => ('Box is open!', 'Closes in', AppColors.emeraldBright),
      _Phase.claimed => ('Claimed', 'Next box soon', AppColors.cyan),
      _Phase.closed => (
        'Box closed',
        'Better luck next time',
        AppColors.textSecondary,
      ),
    };
    return AppScaffold(
      title: 'Lucky Box',
      titleIcon: Icons.inventory_2,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const MockNote(
            'Timing (3 min / 5 min), prize pool, odds, eligibility and claim limits are Pending Confirmation. Values here are placeholders.',
          ),
          MenuRow(
            icon: Icons.gavel,
            title: 'Rules & fairness',
            subtitle: 'Timing, prizes, odds and limits',
            onTap: () => Navigator.pushNamed(context, AppRoutes.luckyBoxRules),
          ),
          NeonCard(
            radius: 22,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
            gradient: const LinearGradient(
              colors: [Color(0xFF3A1670), Color(0xFF0F3A1C)],
            ),
            borderColor: c,
            child: Column(
              children: [
                AnimatedBuilder(
                  animation: _glow,
                  builder: (_, _) => Container(
                    width: 130,
                    height: 130,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withValues(alpha: 0.4),
                      border: Border.all(color: c, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: c.withValues(alpha: 0.25 + 0.4 * _glow.value),
                          blurRadius: 20 + 30 * _glow.value,
                        ),
                      ],
                    ),
                    child: Icon(
                      _phase == _Phase.open ? Icons.redeem : Icons.inventory_2,
                      size: 68,
                      color: c,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    color: c,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                if (_phase != _Phase.claimed) ...[
                  const SizedBox(height: 6),
                  Text(
                    _clock,
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (_phase == _Phase.open)
                  GoldButton(
                    label: 'Claim Now',
                    icon: Icons.redeem,
                    height: 52,
                    onPressed: () {
                      setState(() {
                        _phase = _Phase.claimed;
                        _left = 20;
                      });
                      showMock(
                        context,
                        'Claimed (mock). Real claims are validated server-side.',
                      );
                    },
                  )
                else if (_phase == _Phase.claimed)
                  const StatusChip('Claimed')
                else
                  Opacity(
                    opacity: 0.5,
                    child: GoldButton(
                      label: 'Claim Now',
                      icon: Icons.lock_outline,
                      height: 52,
                      onPressed: null,
                    ),
                  ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => setState(() {
                    _phase = _Phase.waiting;
                    _left = 2;
                  }),
                  child: const Text(
                    'Preview: skip the countdown',
                    style: TextStyle(color: AppColors.gold, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'Lucky Box Board',
            padding: EdgeInsets.fromLTRB(2, 16, 2, 8),
          ),
          Row(
            children: const [
              Expanded(
                child: StatTile(
                  value: '—',
                  label: 'Prize Pool',
                  icon: Icons.savings,
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  value: '—',
                  label: 'Claim Limit',
                  icon: Icons.how_to_vote,
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  value: '—',
                  label: 'My Claims',
                  icon: Icons.person,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < 4; i++)
            NeonCard(
              margin: const EdgeInsets.only(bottom: 8),
              radius: 14,
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  MockAvatar(
                    name: ['Zara Khan', 'Ali Khan', 'Cute Rose', 'Star Boy'][i],
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ['Zara Khan', 'Ali Khan', 'Cute Rose', 'Star Boy'][i],
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Recent winner',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Row(
                    children: [
                      CoinIcon(size: 16),
                      SizedBox(width: 4),
                      Text(
                        '—',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: AppColors.gold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

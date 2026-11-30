import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

/// Charm level, wealth level and user level. Formulas, thresholds and
/// display rules are Pending Confirmation — values here are placeholders.
class LevelsScreen extends StatefulWidget {
  const LevelsScreen({super.key});

  @override
  State<LevelsScreen> createState() => _LevelsScreenState();
}

class _LevelsScreenState extends State<LevelsScreen> {
  int _tab = 0;

  static const _data = [
    (
      'Charm Level',
      'Earned from gifts received',
      Icons.favorite,
      AppColors.pink,
      42,
      0.64,
      '1,280,000 / 2,000,000 points',
    ),
    (
      'Wealth Level',
      'Earned from coins spent',
      Icons.diamond,
      AppColors.gold,
      38,
      0.41,
      '820,000 / 2,000,000 points',
    ),
    (
      'User Level',
      'Earned from daily activity (XP)',
      Icons.stars,
      AppColors.emeraldBright,
      12,
      0.49,
      '2,450 / 5,000 XP',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final d = _data[_tab];
    return AppScaffold(
      title: 'Levels & Experience',
      titleIcon: Icons.stacked_line_chart,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonTabs(
            labels: const ['Charm', 'Wealth', 'User'],
            expand: true,
            padding: EdgeInsets.zero,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 12),
          const MockNote(
            'Formula, points source, thresholds, display locations and whether levels can decrease are Pending Confirmation.',
          ),
          NeonCard(
            borderColor: d.$4,
            radius: 20,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: d.$4.withValues(alpha: 0.12),
                    border: Border.all(color: d.$4, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: d.$4.withValues(alpha: 0.4),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(d.$3, color: d.$4, size: 28),
                      Text(
                        'Lv.${d.$5}',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: d.$4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  d.$1,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  d.$2,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 14),
                NeonProgress(value: d.$6, color: d.$4, height: 12),
                const SizedBox(height: 6),
                Text(
                  d.$7,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Next: Lv.${d.$5 + 1}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: d.$4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          MenuRow(
            icon: Icons.card_giftcard,
            title: 'Level rewards',
            subtitle: 'Claim level-up rewards',
            onTap: () => Navigator.pushNamed(context, AppRoutes.levelRewards),
          ),
          const SectionTitle(
            'Level Benefits',
            padding: EdgeInsets.fromLTRB(2, 6, 2, 8),
          ),
          for (final b in const [
            (Icons.verified, 'Higher-level badge on profile'),
            (Icons.celebration, 'Special entry effects in rooms'),
            (Icons.card_giftcard, 'Level-up reward claims (once per level)'),
            (Icons.lock_open, 'Unlock features at milestones'),
          ])
            MenuRow(icon: b.$1, title: b.$2),
          const SectionTitle(
            'Level Thresholds',
            padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
          ),
          NeonCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: Column(
              children: [
                _row('Level', 'Required points', header: true),
                for (final r in const [
                  ('Lv.1', '0'),
                  ('Lv.10', '10,000'),
                  ('Lv.20', '120,000'),
                  ('Lv.30', '600,000'),
                  ('Lv.40', '1,800,000'),
                  ('Lv.50', '5,000,000'),
                ])
                  _row(r.$1, r.$2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String a, String b, {bool header = false}) {
    return Container(
      color: header ? AppColors.emerald.withValues(alpha: 0.3) : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              a,
              style: TextStyle(
                fontWeight: header ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ),
          Text(
            b,
            style: TextStyle(
              fontWeight: header ? FontWeight.w900 : FontWeight.w600,
              color: header ? Colors.white : AppColors.gold,
            ),
          ),
        ],
      ),
    );
  }
}

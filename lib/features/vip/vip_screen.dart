import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

/// VIP membership: plans, benefits and local active/expired state.
/// Prices and benefits are placeholders until commercial rules are approved.
class VipScreen extends StatefulWidget {
  const VipScreen({super.key});

  @override
  State<VipScreen> createState() => _VipScreenState();
}

class _VipScreenState extends State<VipScreen> {
  static const _plans = [
    ('1 Month', r'$9.99', ''),
    ('3 Months', r'$24.99', 'Save 17%'),
    ('6 Months', r'$44.99', 'Save 25%'),
    ('12 Months', r'$79.99', 'Best value'),
  ];
  static const _benefits = [
    (Icons.verified, 'Exclusive Badge'),
    (Icons.card_giftcard, 'More Gifts'),
    (Icons.trending_up, 'Higher Rewards'),
    (Icons.support_agent, 'Priority Support'),
    (Icons.block, 'Ad-free'),
    (Icons.event_seat, 'Special Events'),
    (Icons.meeting_room, 'VIP Room Access'),
    (Icons.shield, 'Enhanced Security'),
  ];
  int _plan = 1;
  bool _active = false;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'VIP Membership',
      titleIcon: Icons.workspace_premium,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            radius: 20,
            padding: const EdgeInsets.all(16),
            gradient: const LinearGradient(
              colors: [Color(0xFF3A1670), Color(0xFF0F3A1C)],
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.workspace_premium,
                  color: AppColors.gold,
                  size: 64,
                ),
                const GoldText('VIP Membership', size: 26, italic: true),
                const SizedBox(height: 4),
                const Text(
                  'Unlock more privileges. Enjoy more benefits!',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                StatusChip(
                  _active ? 'Active' : 'Not a member',
                  color: _active
                      ? AppColors.emeraldBright
                      : AppColors.textSecondary,
                ),
              ],
            ),
          ),
          const MockNote(
            'Plans, prices and benefits are placeholders until commercial rules are approved.',
          ),
          SectionTitle(
            'VIP Benefits',
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
            actionLabel: 'Compare levels',
            onAction: () => Navigator.pushNamed(context, AppRoutes.vipLevels),
          ),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.95,
            children: [
              for (final b in _benefits)
                IconTile(
                  icon: b.$1,
                  label: b.$2,
                  compact: true,
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.vipLevels),
                ),
            ],
          ),
          const SectionTitle(
            'VIP Plans',
            padding: EdgeInsets.fromLTRB(2, 16, 2, 8),
          ),
          Row(
            children: [
              for (var i = 0; i < _plans.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _plan = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          gradient: i == _plan
                              ? const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFF145A24),
                                    Color(0xFF06200D),
                                  ],
                                )
                              : AppColors.cardGradient,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: i == _plan
                                ? AppColors.emeraldBright
                                : AppColors.gold.withValues(alpha: 0.6),
                            width: i == _plan ? 2 : 1.1,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              _plans[i].$1,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Icon(
                              Icons.workspace_premium,
                              color: AppColors.gold,
                              size: 24,
                            ),
                            const SizedBox(height: 4),
                            GoldText(_plans[i].$2, size: 15),
                            const SizedBox(height: 3),
                            Text(
                              _plans[i].$3,
                              style: const TextStyle(
                                fontSize: 9.5,
                                color: AppColors.emeraldBright,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          _active
              ? NeonCard(
                  borderColor: AppColors.emerald,
                  child: Column(
                    children: [
                      const Text(
                        'VIP is active',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_plans[_plan].$1} plan • renews automatically',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 10),
                      MiniButton(
                        label: 'Cancel membership',
                        filled: false,
                        color: AppColors.live,
                        height: 34,
                        onPressed: () async {
                          final ok = await confirmDialog(
                            context,
                            title: 'Cancel VIP?',
                            message:
                                'You will keep benefits until the end of the paid period.',
                            confirmLabel: 'Cancel VIP',
                            destructive: true,
                          );
                          if (ok && mounted) setState(() => _active = false);
                        },
                      ),
                    ],
                  ),
                )
              : GoldButton(
                  label: 'Join VIP Now',
                  icon: Icons.workspace_premium,
                  height: 54,
                  onPressed: () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Join VIP?',
                      message:
                          '${_plans[_plan].$1} for ${_plans[_plan].$2}. Payment is a mock in this build.',
                      confirmLabel: 'Confirm',
                    );
                    if (ok && context.mounted) {
                      setState(() => _active = true);
                      showMock(context, 'VIP activated (mock).');
                    }
                  },
                ),
        ],
      ),
    );
  }
}

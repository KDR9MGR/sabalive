import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

/// Host centre: status, live entry, schedule and performance summary.
class HostCenterScreen extends StatefulWidget {
  const HostCenterScreen({super.key});

  @override
  State<HostCenterScreen> createState() => _HostCenterScreenState();
}

class _HostCenterScreenState extends State<HostCenterScreen> {
  int _range = 0;

  @override
  Widget build(BuildContext context) {
    final bars = [
      [0.4, 0.6, 0.5, 0.8, 0.65, 0.9, 0.7],
      [0.5, 0.45, 0.7, 0.6, 0.85, 0.75, 0.95],
      [0.3, 0.5, 0.6, 0.55, 0.7, 0.8, 0.9],
    ][_range];
    return AppScaffold(
      title: 'Host Center',
      titleIcon: Icons.mic_external_on,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            radius: 20,
            padding: const EdgeInsets.all(14),
            gradient: const LinearGradient(
              colors: [Color(0xFF3A1670), Color(0xFF0F3A1C)],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const MockAvatar(
                      name: 'Angel Queen',
                      size: 60,
                      ringWidth: 3,
                      crown: true,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Angel Queen',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(height: 4),
                          Row(
                            children: [
                              LevelChip(78),
                              SizedBox(width: 6),
                              StatusChip('Verified Host'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    Expanded(child: _Metric('12,580', 'Coins')),
                    Expanded(child: _Metric('860', 'Diamonds')),
                    Expanded(child: _Metric('Top 10', 'Host Rank')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: IconTile(
                  icon: Icons.videocam,
                  label: 'Start Live',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.goLive),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.event,
                  label: 'Schedule',
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.liveSchedule),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.card_giftcard,
                  label: 'Rewards',
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.dailyTasks),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.leaderboard,
                  label: 'Ranking',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.rankings),
                ),
              ),
            ],
          ),
          SectionTitle(
            'Host Performance',
            padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
            actionLabel: 'Details',
            onAction: () =>
                Navigator.pushNamed(context, AppRoutes.hostEarnings),
          ),
          Row(
            children: const [
              Expanded(
                child: StatTile(
                  value: '45 Min',
                  label: "Today's Live",
                  icon: Icons.timer_outlined,
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  value: '8,560',
                  label: 'Gifts Received',
                  icon: Icons.card_giftcard,
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  value: '1,245',
                  label: 'New Fans',
                  icon: Icons.favorite_border,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          NeonCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Gifts earned',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    for (var i = 0; i < 3; i++)
                      GestureDetector(
                        onTap: () => setState(() => _range = i),
                        child: Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            gradient: i == _range
                                ? AppColors.emeraldGradient
                                : null,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: i == _range
                                  ? AppColors.gold
                                  : AppColors.textMuted,
                            ),
                          ),
                          child: Text(
                            ['7D', '30D', '90D'][i],
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 110,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < bars.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: FractionallySizedBox(
                                      heightFactor: bars[i],
                                      child: Container(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          gradient: AppColors.emeraldGradient,
                                          border: Border.all(
                                            color: AppColors.gold.withValues(
                                              alpha: 0.7,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i],
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'Host Benefits',
            padding: EdgeInsets.fromLTRB(2, 16, 2, 8),
          ),
          for (final b in const [
            (Icons.monetization_on, 'Earn coins & diamonds from gifts'),
            (Icons.card_giftcard, 'Exclusive host rewards'),
            (Icons.event, 'Special host events'),
            (Icons.workspace_premium, 'VIP host benefits'),
          ])
            MenuRow(icon: b.$1, title: b.$2),
          const MockNote(
            'Host salary, targets, contracts and payouts need separately defined business rules.',
          ),
          MenuRow(
            icon: Icons.paid,
            title: 'Earnings, live records & targets',
            subtitle: 'Daily earnings and past lives',
            onTap: () => Navigator.pushNamed(context, AppRoutes.hostEarnings),
          ),
          MenuRow(
            icon: Icons.event,
            title: 'Live schedule',
            subtitle: 'Plan and remind followers',
            onTap: () => Navigator.pushNamed(context, AppRoutes.liveSchedule),
          ),
          MenuRow(
            icon: Icons.verified_user,
            title: 'Host verification (KYC)',
            subtitle: 'Submit documents and track review status',
            onTap: () => Navigator.pushNamed(context, AppRoutes.hostKyc),
          ),
          const SizedBox(height: 4),
          GoldButton(
            label: 'Go Live Now',
            icon: Icons.sensors,
            height: 54,
            onPressed: () => Navigator.pushNamed(context, AppRoutes.goLive),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.value, this.label);

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GoldText(value, size: 18),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

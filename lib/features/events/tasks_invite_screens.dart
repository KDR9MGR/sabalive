import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/routes.dart';
import '../../core/widgets/share_sheet.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

class _Task {
  _Task(this.title, this.reward, this.done, this.goal, {this.route, this.args});

  final String title;
  final String reward;
  final String? route;
  final Object? args;
  int done;
  final int goal;
  bool claimed = false;
}

/// Daily check-in and task list (rewards are validated server-side later).
class DailyTasksScreen extends StatefulWidget {
  const DailyTasksScreen({super.key});

  @override
  State<DailyTasksScreen> createState() => _DailyTasksScreenState();
}

class _DailyTasksScreenState extends State<DailyTasksScreen> {
  int _checked = 3; // days already checked in (0..7)
  bool _todayDone = false;
  final _tasks = [
    _Task('Daily check-in', '+1,000 coins', 1, 1),
    _Task(
      'Watch a live for 40 min',
      '+500 coins',
      22,
      40,
      route: AppRoutes.liveRoom,
      args: 'Angel Queen',
    ),
    _Task(
      'Send a gift in a room',
      '+300 coins',
      0,
      1,
      route: AppRoutes.giftStore,
    ),
    _Task('Invite 3 friends', '+3,000 coins', 1, 3, route: AppRoutes.invite),
    _Task('Share the app', '+200 coins', 1, 1),
  ];

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Daily Tasks',
      titleIcon: Icons.task_alt,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '7-Day Check-in',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(left: i == 0 ? 0 : 5),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              gradient: i < _checked
                                  ? AppColors.emeraldGradient
                                  : null,
                              color: i < _checked
                                  ? null
                                  : Colors.black.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: i == _checked && !_todayDone
                                    ? AppColors.gold
                                    : AppColors.gold.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  'D${i + 1}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Icon(
                                  i < _checked
                                      ? Icons.check_circle
                                      : Icons.redeem,
                                  size: 16,
                                  color: i < _checked
                                      ? Colors.white
                                      : AppColors.gold,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                GoldButton(
                  label: _todayDone ? 'Checked in today' : 'Check-in',
                  icon: _todayDone ? Icons.check : Icons.event_available,
                  height: 44,
                  fontSize: 15,
                  onPressed: _todayDone
                      ? null
                      : () => setState(() {
                          _checked = (_checked + 1).clamp(0, 7);
                          _todayDone = true;
                          showMock(context, 'Checked in (mock).');
                        }),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'Daily Tasks',
            padding: EdgeInsets.fromLTRB(2, 16, 2, 8),
          ),
          for (final t in _tasks)
            NeonCard(
              margin: const EdgeInsets.only(bottom: 8),
              radius: 14,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.reward,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.gold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        NeonProgress(value: t.done / t.goal, height: 7),
                        const SizedBox(height: 2),
                        Text(
                          '${t.done}/${t.goal}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (t.claimed)
                    const StatusChip('Claimed')
                  else if (t.done >= t.goal)
                    MiniButton(
                      label: 'Claim',
                      color: AppColors.emerald,
                      onPressed: () {
                        setState(() => t.claimed = true);
                        showMock(context, 'Reward claimed (mock).');
                      },
                    )
                  else
                    MiniButton(
                      label: 'Go',
                      filled: false,
                      color: AppColors.gold,
                      onPressed: () async {
                        if (t.route != null) {
                          await Navigator.pushNamed(
                            context,
                            t.route!,
                            arguments: t.args,
                          );
                        } else {
                          await showShareSheet(context, title: t.title);
                        }
                        if (!context.mounted) return;
                        setState(
                          () => t.done = (t.done + (t.goal ~/ 2).clamp(1, 99))
                              .clamp(0, t.goal),
                        );
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Invite & earn: referral code, share and friends list.
class InviteScreen extends StatelessWidget {
  const InviteScreen({super.key});

  static const _code = 'CLEFGO1234';

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Invite & Earn',
      titleIcon: Icons.group_add,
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
                  Icons.card_giftcard,
                  color: AppColors.gold,
                  size: 56,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Your referral code',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(const ClipboardData(text: _code));
                    showMock(context, 'Code copied.');
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.gold, width: 1.4),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GoldText(_code, size: 24, letterSpacing: 2),
                        SizedBox(width: 10),
                        Icon(Icons.copy, color: AppColors.gold, size: 20),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                GoldButton(
                  label: 'Invite Now',
                  icon: Icons.share,
                  onPressed: () =>
                      showShareSheet(context, title: 'Invite friends'),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'How it works',
            padding: EdgeInsets.fromLTRB(2, 16, 2, 8),
          ),
          for (final s in const [
            (Icons.link, 'Share your link', 'Send your code to friends'),
            (
              Icons.person_add,
              'Friend registers',
              'They sign up with your code',
            ),
            (
              Icons.monetization_on,
              'Get rewards',
              'Earn coins when they are active',
            ),
          ])
            MenuRow(icon: s.$1, title: s.$2, subtitle: s.$3),
          SectionTitle(
            'My Referrals',
            padding: const EdgeInsets.fromLTRB(2, 12, 2, 4),
            actionLabel: 'See all',
            onAction: () => Navigator.pushNamed(context, AppRoutes.referrals),
          ),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  value: '36',
                  label: 'Invited',
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.referrals),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  value: '28',
                  label: 'Successful',
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.referrals),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  value: '86,000',
                  label: 'Coins earned',
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.transactions),
                ),
              ),
            ],
          ),
          MenuRow(
            icon: Icons.people,
            title: 'Friends you invited',
            subtitle: 'Status and rewards for each friend',
            onTap: () => Navigator.pushNamed(context, AppRoutes.referrals),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/share_sheet.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';

/// Event detail. Route argument: the event title. Rules, prizes and rankings
/// shown here are placeholders.
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key});

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  int _tab = 0;
  bool _joined = false;

  @override
  Widget build(BuildContext context) {
    final title = routeArgs<String>(context) ?? 'Event of the Month';
    return AppScaffold(
      title: 'Event',
      titleIcon: Icons.emoji_events,
      actions: [
        HeaderIcon(
          icon: Icons.share,
          onTap: () => showShareSheet(context, title: 'Share event'),
        ),
      ],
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
                const Icon(Icons.emoji_events, color: AppColors.gold, size: 64),
                GoldText(
                  title,
                  size: 22,
                  align: TextAlign.center,
                  italic: true,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Compete, win and earn rewards',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    Expanded(
                      child: StatTile(value: '2d 4h', label: 'Time left'),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: StatTile(value: '1,284', label: 'Joined'),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: StatTile(value: '—', label: 'Prize pool'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _joined
              ? NeonCard(
                  borderColor: AppColors.emerald,
                  child: const Center(
                    child: Text(
                      "You've joined — good luck!",
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                )
              : GoldButton(
                  label: 'Join Event',
                  icon: Icons.how_to_reg,
                  onPressed: () {
                    setState(() => _joined = true);
                    showMock(context, 'Joined $title.');
                  },
                ),
          const SizedBox(height: 10),
          NeonTabs(
            labels: const ['Overview', 'Leaderboard', 'Rewards', 'Rules'],
            selected: _tab,
            padding: EdgeInsets.zero,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          const SizedBox(height: 10),
          const MockNote(
            'Event rules, prize pool and ranking calculation are Pending Confirmation.',
          ),
          ...switch (_tab) {
            0 => [
              for (final s in const [
                (Icons.event, 'Duration', '25 – 30 Nov 2026'),
                (Icons.groups, 'Who can join', 'All registered users'),
                (Icons.flag, 'Goal', 'Earn the most event points'),
                (
                  Icons.leaderboard,
                  'Ranking',
                  'Daily and overall leaderboards',
                ),
              ])
                MenuRow(icon: s.$1, title: s.$2, subtitle: s.$3),
              MenuRow(
                icon: Icons.videocam,
                title: 'Go live to earn points',
                onTap: () => Navigator.pushNamed(context, AppRoutes.goLive),
              ),
            ],
            1 => [
              for (var i = 0; i < 6; i++)
                NeonCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  radius: 14,
                  padding: const EdgeInsets.all(10),
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.userProfile,
                    arguments: mockHosts[i].name,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: AppColors.gold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      MockAvatar(name: mockHosts[i].name, size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          mockHosts[i].name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        '${(60 - i * 7)}K pts',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: AppColors.gold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            2 => [
              for (final r in const [
                ('1st place', '500,000 coins + exclusive frame'),
                ('2nd place', '250,000 coins'),
                ('3rd place', '100,000 coins'),
                ('Top 10', 'Event badge'),
              ])
                MenuRow(icon: Icons.card_giftcard, title: r.$1, subtitle: r.$2),
            ],
            _ => [
              for (final r in const [
                'Event points come from eligible activity only.',
                'Fraudulent activity leads to disqualification.',
                'Rewards are paid after final verification.',
                'The organiser may change rules with notice.',
              ])
                MenuRow(icon: Icons.gavel, title: r),
            ],
          },
        ],
      ),
    );
  }
}

/// Lucky Box rules: every value is Pending Confirmation (see requirements).
class LuckyBoxRulesScreen extends StatelessWidget {
  const LuckyBoxRulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const rows = [
      (
        'Appearance interval',
        'A box appears every 3 minutes (to be confirmed)',
      ),
      ('Open duration', 'A box stays open for 5 minutes (to be confirmed)'),
      ('Eligibility', 'Who can claim, minimum level / follow status'),
      ('Prize pool & odds', 'Amounts, probabilities and sources'),
      ('Claim limits', 'Claims per user per day / per box'),
      ('Anti-abuse', 'Rules that prevent multiple accounts and bots'),
      (
        'Board contents',
        'Available boxes, countdown, winners, prizes or leaderboard',
      ),
    ];
    return AppScaffold(
      title: 'Lucky Box Rules',
      titleIcon: Icons.gavel,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const MockNote(
            'No timing, probability, monetary value or reward rule is assumed. Each item below needs written confirmation before development.',
          ),
          for (final r in rows)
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
                          r.$1,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          r.$2,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const StatusChip('Pending'),
                ],
              ),
            ),
          const SizedBox(height: 6),
          MenuRow(
            icon: Icons.history,
            title: 'My claim history',
            onTap: () => showNeonSheet<void>(
              context,
              builder: (ctx) => const SizedBox(
                height: 260,
                child: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'No claims yet',
                  message: 'Boxes you claim will be listed here.',
                  compact: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ref {
  const _Ref(this.name, this.status, this.reward);

  final String name;
  final String status; // Pending | Active | Rewarded
  final int reward;
}

/// Referral list: friends invited with their status and rewards.
class ReferralsScreen extends StatefulWidget {
  const ReferralsScreen({super.key});

  @override
  State<ReferralsScreen> createState() => _ReferralsScreenState();
}

class _ReferralsScreenState extends State<ReferralsScreen> {
  int _tab = 0;

  static const _all = [
    _Ref('Zoya Khan', 'Rewarded', 5000),
    _Ref('Ali Khan', 'Rewarded', 5000),
    _Ref('Hamza Larik', 'Active', 0),
    _Ref('Mehak Shah', 'Pending', 0),
    _Ref('Aryan Singh', 'Pending', 0),
  ];

  @override
  Widget build(BuildContext context) {
    final list = _all
        .where(
          (r) =>
              _tab == 0 ||
              r.status == const ['', 'Pending', 'Active', 'Rewarded'][_tab],
        )
        .toList();
    return AppScaffold(
      title: 'My Referrals',
      titleIcon: Icons.group_add,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['All', 'Pending', 'Active', 'Rewarded'],
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: Icons.people_outline,
                    title: 'Nobody here yet',
                    message: 'Invite friends to earn rewards.',
                    actionLabel: 'Invite friends',
                    onAction: () =>
                        showShareSheet(context, title: 'Invite friends'),
                  )
                : ListView(
                    padding: kBodyPadding,
                    children: [
                      for (final r in list)
                        NeonCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          radius: 14,
                          padding: const EdgeInsets.all(10),
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRoutes.userProfile,
                            arguments: r.name,
                          ),
                          child: Row(
                            children: [
                              MockAvatar(name: r.name, size: 44),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      r.reward > 0
                                          ? '+${formatNum(r.reward)} coins earned'
                                          : 'No reward yet',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              StatusChip(
                                r.status == 'Rewarded'
                                    ? 'Success'
                                    : r.status == 'Active'
                                    ? 'Processing'
                                    : 'Pending',
                                color: r.status == 'Rewarded'
                                    ? AppColors.emeraldBright
                                    : r.status == 'Active'
                                    ? AppColors.cyan
                                    : AppColors.gold,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: GoldButton(
              label: 'Invite more friends',
              icon: Icons.share,
              onPressed: () => showShareSheet(context, title: 'Invite friends'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Announcement / notification detail. Route argument: a [MockNotification].
class AnnouncementScreen extends StatelessWidget {
  const AnnouncementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final n =
        routeArgs<MockNotification>(context) ??
        const MockNotification(
          'System',
          'System Notice',
          'New update is available. Enjoy new features!',
          '10 min ago',
        );
    final (IconData icon, Color color) = switch (n.type) {
      'Gifts' => (Icons.card_giftcard, AppColors.gold),
      'Follows' => (Icons.person_add, AppColors.cyan),
      'Likes' => (Icons.favorite, AppColors.pink),
      _ => (Icons.campaign, AppColors.emeraldBright),
    };
    return AppScaffold(
      title: 'Details',
      titleIcon: Icons.notifications,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.14),
                border: Border.all(color: color, width: 2.5),
              ),
              child: Icon(icon, color: color, size: 42),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              n.title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
          ),
          Center(
            child: Text(
              n.time,
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ),
          const SizedBox(height: 14),
          NeonCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              '${n.body}\n\nThis is a placeholder for the full announcement text that the team would publish from the admin panel.',
              style: const TextStyle(
                height: 1.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          switch (n.type) {
            'Gifts' => GreenButton(
              label: 'View transactions',
              onPressed: () => Navigator.pushReplacementNamed(
                context,
                AppRoutes.transactions,
              ),
            ),
            'Follows' || 'Likes' => GreenButton(
              label: 'View profile',
              onPressed: () => Navigator.pushReplacementNamed(
                context,
                AppRoutes.userProfile,
                arguments: 'Zara Khan',
              ),
            ),
            _ => GreenButton(
              label: 'Open events',
              onPressed: () =>
                  Navigator.pushReplacementNamed(context, AppRoutes.events),
            ),
          },
        ],
      ),
    );
  }
}

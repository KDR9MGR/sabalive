import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';

/// PK Center: Rules / Records / Ranking / Rewards.
/// Route argument: initial tab index (0–3). Scoring, timer and winner / tie
/// rules are Pending Confirmation, so values here are placeholders.
class PkCenterScreen extends StatefulWidget {
  const PkCenterScreen({super.key});

  @override
  State<PkCenterScreen> createState() => _PkCenterScreenState();
}

class _PkCenterScreenState extends State<PkCenterScreen> {
  int _tab = 0;
  int _recordFilter = 0;
  int _period = 0;
  bool _init = false;
  final _claimed = <int>{};

  static const _records = [
    ('Dream Girl', 'Win', '680,520 : 512,980', '20 Nov, 9:41 PM'),
    ('Star Boy', 'Loss', '312,000 : 344,500', '19 Nov, 10:12 PM'),
    ('Cute Rose', 'Win', '205,300 : 118,200', '18 Nov, 8:05 PM'),
    ('Zara Khan', 'Tie', '150,000 : 150,000', '17 Nov, 9:30 PM'),
    ('Ali Khan', 'Win', '420,900 : 391,000', '15 Nov, 11:02 PM'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final a = routeArgs<int>(context);
    if (a != null && a >= 0 && a < 4) _tab = a;
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'PK Center',
      titleIcon: Icons.flash_on,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Rules', 'Records', 'Ranking', 'Rewards'],
            icons: const [
              Icons.menu_book,
              Icons.bar_chart,
              Icons.emoji_events,
              Icons.card_giftcard,
            ],
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13,
          ),
          Expanded(
            child: switch (_tab) {
              0 => _rules(),
              1 => _recordsTab(),
              2 => _ranking(),
              _ => _rewards(),
            },
          ),
        ],
      ),
    );
  }

  Widget _rules() {
    const rules = [
      (
        Icons.sports_mma,
        'How a PK works',
        'Two hosts go head to head for a set time. Viewers support a side with gifts and reactions.',
      ),
      (
        Icons.timer,
        'Timer',
        'Timer length: to be confirmed (shown as 05:00 in the mock).',
      ),
      (
        Icons.calculate,
        'Scoring',
        'Scores come from eligible gift points calculated on the server — never from client-side values. Exact formula pending confirmation.',
      ),
      (
        Icons.emoji_events,
        'Winner & tie',
        'The higher score wins. Tie handling and penalty rules are pending confirmation.',
      ),
      (
        Icons.groups,
        'Modes',
        'Video PK and audio PK are separate modes; participant count per mode is pending confirmation.',
      ),
    ];
    return ListView(
      padding: kBodyPadding,
      children: [
        const SizedBox(height: 8),
        const MockNote(
          'Scoring, timer and winner / tie rules are Pending Confirmation.',
        ),
        for (final r in rules) MenuRow(icon: r.$1, title: r.$2, subtitle: r.$3),
        const SizedBox(height: 6),
        GreenButton(
          label: 'Watch a PK Battle',
          icon: Icons.flash_on,
          onPressed: () => Navigator.pushNamed(context, AppRoutes.pk),
        ),
      ],
    );
  }

  Widget _recordsTab() {
    final list = _records
        .where(
          (r) =>
              _recordFilter == 0 ||
              r.$2 == ['', 'Win', 'Loss', 'Tie'][_recordFilter],
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
          child: Row(
            children: const [
              Expanded(
                child: StatTile(value: '12', label: 'PK played'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(value: '7', label: 'Wins'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(value: '58%', label: 'Win rate'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        NeonTabs(
          labels: const ['All', 'Wins', 'Losses', 'Ties'],
          selected: _recordFilter,
          onChanged: (i) => setState(() => _recordFilter = i),
          height: 32,
          fontSize: 12.5,
        ),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(
                  icon: Icons.history,
                  title: 'No battles yet',
                  compact: true,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  children: [
                    for (final r in list)
                      NeonCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        radius: 14,
                        padding: const EdgeInsets.all(10),
                        onTap: () => _recordDetail(r),
                        child: Row(
                          children: [
                            MockAvatar(name: r.$1, size: 44),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'vs ${r.$1}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    r.$3,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  Text(
                                    r.$4,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusChip(
                              r.$2 == 'Win'
                                  ? 'Success'
                                  : r.$2 == 'Loss'
                                  ? 'Failed'
                                  : 'Pending',
                              color: r.$2 == 'Win'
                                  ? AppColors.emeraldBright
                                  : r.$2 == 'Loss'
                                  ? AppColors.live
                                  : AppColors.gold,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  void _recordDetail((String, String, String, String) r) {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'PK vs ${r.$1}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            KvRow('Result', r.$2),
            KvRow('Score', r.$3),
            KvRow('Date', r.$4),
            KvRow('Duration', '05:00'),
            KvRow('Top supporter', 'Ali Khan'),
            const SizedBox(height: 12),
            GreenButton(label: 'Close', onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    );
  }

  Widget _ranking() {
    return Column(
      children: [
        NeonTabs(
          labels: const ['Weekly', 'Monthly', 'All-time'],
          selected: _period,
          expand: true,
          onChanged: (i) => setState(() => _period = i),
          height: 32,
          fontSize: 12.5,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
            children: [
              for (var i = 0; i < mockHosts.length; i++)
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
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: i < 3
                              ? AppColors.goldButtonGradient
                              : AppColors.emeraldGradient,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: i < 3 ? Colors.black : Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      MockAvatar(name: mockHosts[i].name, size: 42),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          mockHosts[i].name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${(30 - i * 3) * (_period + 1)} wins',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: AppColors.gold,
                            ),
                          ),
                          Text(
                            '${70 - i * 4}% rate',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _rewards() {
    const tiers = [
      ('Join your first PK', '+1,000 coins'),
      ('Win 3 PK battles', '+5,000 coins'),
      ('3-win streak', '+8,000 coins'),
      ('Receive 10K gift points in PK', '+12,000 coins'),
      ('Complete 10 PK battles', '+20,000 coins'),
    ];
    return ListView(
      padding: kBodyPadding,
      children: [
        const SizedBox(height: 8),
        const MockNote(
          'Reward amounts are placeholders. Claims are validated server-side to prevent duplicates.',
        ),
        for (var i = 0; i < tiers.length; i++)
          NeonCard(
            margin: const EdgeInsets.only(bottom: 8),
            radius: 14,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(
                  Icons.card_giftcard,
                  color: AppColors.gold,
                  size: 30,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tiers[i].$1,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        tiers[i].$2,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.gold,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_claimed.contains(i))
                  const StatusChip('Claimed')
                else if (i < 2)
                  MiniButton(
                    label: 'Claim',
                    onPressed: () {
                      setState(() => _claimed.add(i));
                      showMock(context, 'Reward claimed.');
                    },
                  )
                else
                  const StatusChip('Locked', color: AppColors.textSecondary),
              ],
            ),
          ),
      ],
    );
  }
}

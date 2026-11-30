import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';

Widget _bars(List<double> v, {List<String>? labels, double height = 110}) {
  return SizedBox(
    height: height,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < v.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: v[i].clamp(0.05, 1.0),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            gradient: AppColors.emeraldGradient,
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    labels == null ? '${i + 1}' : labels[i],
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
  );
}

/// Host earnings: earnings by day, live records and targets.
/// Salary, targets and payouts need separately defined business rules.
class HostEarningsScreen extends StatefulWidget {
  const HostEarningsScreen({super.key});

  @override
  State<HostEarningsScreen> createState() => _HostEarningsScreenState();
}

class _HostEarningsScreenState extends State<HostEarningsScreen> {
  int _tab = 0;
  int _range = 0;

  static const _records = [
    ('Evening live', '20 Nov, 9:00 PM', '1h 12m', '4.2K', '8,560'),
    ('PK practice', '19 Nov, 8:30 PM', '45m', '2.8K', '5,120'),
    ('Music night', '17 Nov, 10:00 PM', '2h 05m', '6.1K', '12,980'),
    ('Chat with fans', '15 Nov, 7:15 PM', '38m', '1.4K', '2,200'),
  ];

  static const _targets = [
    ('200K coins', '20 h live', r'$20 bonus'),
    ('500K coins', '30 h live', r'$60 bonus'),
    ('1M coins', '40 h live', r'$150 bonus'),
    ('2M coins', '50 h live', r'$350 bonus'),
  ];

  @override
  Widget build(BuildContext context) {
    final bars = [
      [0.4, 0.6, 0.5, 0.8, 0.65, 0.9, 0.7],
      [0.5, 0.45, 0.7, 0.6, 0.85, 0.75, 0.95],
      [0.3, 0.5, 0.6, 0.55, 0.7, 0.8, 0.9],
    ][_range];
    return AppScaffold(
      title: 'Host Earnings',
      titleIcon: Icons.paid,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Earnings', 'Live records', 'Targets'],
            expand: true,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13,
          ),
          Expanded(
            child: ListView(
              padding: kBodyPadding,
              children: [
                const SizedBox(height: 8),
                ...switch (_tab) {
                  0 => [
                    NeonCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Total earnings',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          const GoldText(r'$6,240.00', size: 30),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              for (var i = 0; i < 3; i++)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: GestureDetector(
                                    onTap: () => setState(() => _range = i),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: i == _range
                                            ? AppColors.emeraldGradient
                                            : null,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: i == _range
                                              ? AppColors.gold
                                              : AppColors.textMuted,
                                        ),
                                      ),
                                      child: Text(
                                        ['7D', '30D', '90D'][i],
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _bars(
                            bars,
                            labels: const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
                          ),
                        ],
                      ),
                    ),
                    const SectionTitle(
                      'Daily breakdown',
                      padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
                    ),
                    for (var i = 0; i < 5; i++)
                      MenuRow(
                        icon: Icons.today,
                        title: '${20 - i} Nov 2026',
                        subtitle: '${(i + 2) * 640} gift coins',
                        trailing: Text(
                          '+\$${(95 - i * 8).toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: AppColors.emeraldBright,
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    GreenButton(
                      label: 'Download statement',
                      icon: Icons.download,
                      onPressed: () =>
                          showMock(context, 'Statement (PDF) saved.'),
                    ),
                    const SizedBox(height: 8),
                    GoldButton(
                      label: 'Withdraw earnings',
                      icon: Icons.atm,
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRoutes.withdraw),
                    ),
                  ],
                  1 => [
                    for (final r in _records)
                      NeonCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        radius: 14,
                        padding: const EdgeInsets.all(12),
                        onTap: () => showNeonSheet<void>(
                          context,
                          builder: (ctx) => Padding(
                            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  r.$1,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                KvRow('Started', r.$2),
                                KvRow('Duration', r.$3),
                                KvRow('Peak viewers', r.$4),
                                KvRow(
                                  'Gift coins',
                                  r.$5,
                                  valueColor: AppColors.gold,
                                ),
                                const SizedBox(height: 12),
                                GreenButton(
                                  label: 'Close',
                                  onPressed: () => Navigator.pop(ctx),
                                ),
                              ],
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.videocam,
                              color: AppColors.gold,
                              size: 30,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.$1,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${r.$2} • ${r.$3}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${r.$5} coins',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.gold,
                                  ),
                                ),
                                Text(
                                  '${r.$4} viewers',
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
                    const MockNote(
                      'Live recording, replay and live analytics need separate confirmation.',
                    ),
                  ],
                  _ => [
                    const MockNote(
                      'Host salary, targets, contracts and automated payout need separately defined business rules. Values are placeholders.',
                    ),
                    NeonCard(
                      padding: EdgeInsets.zero,
                      clip: true,
                      child: Column(
                        children: [
                          Container(
                            color: AppColors.emerald.withValues(alpha: 0.3),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: const Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Coins',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'Live time',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Bonus',
                                  style: TextStyle(fontWeight: FontWeight.w900),
                                ),
                              ],
                            ),
                          ),
                          for (final t in _targets)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: Text(t.$1)),
                                  Expanded(child: Text(t.$2)),
                                  Text(
                                    t.$3,
                                    style: const TextStyle(
                                      color: AppColors.gold,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    const NeonCard(
                      padding: EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'This month',
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                          SizedBox(height: 8),
                          NeonProgress(value: 0.62, height: 10),
                          SizedBox(height: 6),
                          Text(
                            '620K / 1M coins • 28 / 40 h',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                },
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Details of a host in the agency. Route argument: host name.
class AgencyHostDetailScreen extends StatefulWidget {
  const AgencyHostDetailScreen({super.key});

  @override
  State<AgencyHostDetailScreen> createState() => _AgencyHostDetailScreenState();
}

class _AgencyHostDetailScreenState extends State<AgencyHostDetailScreen> {
  bool _suspended = false;
  int _target = 1;

  @override
  Widget build(BuildContext context) {
    final name = routeArgs<String>(context) ?? 'Angel Queen';
    return AppScaffold(
      title: 'Host Details',
      titleIcon: Icons.person,
      body: ListView(
        padding: kBodyPadding,
        children: [
          Center(
            child: MockAvatar(name: name, size: 90, ringWidth: 3, crown: true),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              name,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: StatusChip(
              _suspended ? 'Suspended' : 'Active',
              color: _suspended ? AppColors.orange : AppColors.emeraldBright,
            ),
          ),
          const SizedBox(height: 14),
          const Row(
            children: [
              Expanded(
                child: StatTile(value: '86 h', label: 'Live (30d)'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(value: '1.2M', label: 'Gift coins'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(value: '12K', label: 'Followers'),
              ),
            ],
          ),
          const SectionTitle(
            'Monthly target',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          ChoiceChips(
            options: const ['200K', '500K', '1M', '2M'],
            selected: _target,
            onChanged: (i) => setState(() => _target = i),
          ),
          const SizedBox(height: 6),
          const Text(
            'Target rules are pending confirmation.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
          const SectionTitle(
            'Recent activity',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          for (final a in const [
            ('Went live', '2 h ago'),
            ('Received Crown gift', '3 h ago'),
            ('Completed PK battle', 'Yesterday'),
          ])
            MenuRow(icon: Icons.history, title: a.$1, subtitle: a.$2),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: GreenButton(
                  label: 'Message',
                  icon: Icons.chat,
                  height: 44,
                  fontSize: 14,
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.chat,
                    arguments: name,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GoldButton(
                  label: 'Profile',
                  icon: Icons.person,
                  height: 44,
                  fontSize: 14,
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.userProfile,
                    arguments: name,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MiniButton(
            label: _suspended ? 'Reinstate host' : 'Suspend host',
            filled: false,
            color: AppColors.orange,
            height: 44,
            fontSize: 14,
            onPressed: () async {
              final ok = await confirmDialog(
                context,
                title: _suspended ? 'Reinstate $name?' : 'Suspend $name?',
                message: _suspended
                    ? 'They will be able to go live again.'
                    : 'They will not be able to go live until reinstated.',
                confirmLabel: _suspended ? 'Reinstate' : 'Suspend',
                destructive: !_suspended,
              );
              if (ok && context.mounted) {
                setState(() => _suspended = !_suspended);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Agency reports: performance chart and statements.
/// Commission, settlement and payout rules are Pending Confirmation.
class AgencyReportsScreen extends StatefulWidget {
  const AgencyReportsScreen({super.key});

  @override
  State<AgencyReportsScreen> createState() => _AgencyReportsScreenState();
}

class _AgencyReportsScreenState extends State<AgencyReportsScreen> {
  int _range = 1;

  @override
  Widget build(BuildContext context) {
    final data = [
      [0.3, 0.5, 0.45, 0.7, 0.6, 0.8, 0.75],
      [0.4, 0.55, 0.6, 0.5, 0.8, 0.9, 0.85],
      [0.5, 0.6, 0.7, 0.75, 0.8, 0.95, 1.0],
    ][_range];
    return AppScaffold(
      title: 'Agency Reports',
      titleIcon: Icons.insights,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const MockNote(
            'Commission rates, settlement calculations and payouts need written business rules.',
          ),
          NeonTabs(
            labels: const ['Weekly', 'Monthly', 'Quarterly'],
            expand: true,
            padding: EdgeInsets.zero,
            selected: _range,
            onChanged: (i) => setState(() => _range = i),
            height: 34,
            fontSize: 13,
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Expanded(
                child: StatTile(value: '2.5M', label: 'Total coins'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(value: '250', label: 'Active hosts'),
              ),
              SizedBox(width: 8),
              Expanded(
                child: StatTile(value: '+25%', label: 'Growth'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          NeonCard(
            padding: const EdgeInsets.all(14),
            child: _bars(
              data,
              labels: const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
            ),
          ),
          const SectionTitle(
            'Top hosts',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          for (var i = 0; i < 3; i++)
            MenuRow(
              icon: Icons.person,
              title: ['Angel Queen', 'Dream Girl', 'Star Boy'][i],
              subtitle: '${(8 - i * 2)}.${i}M coins',
              onTap: () => Navigator.pushNamed(
                context,
                AppRoutes.agencyHost,
                arguments: ['Angel Queen', 'Dream Girl', 'Star Boy'][i],
              ),
            ),
          const SectionTitle(
            'Statements',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          for (final s in const [
            ('Nov 2026', 'Pending'),
            ('Oct 2026', 'Success'),
            ('Sep 2026', 'Success'),
          ])
            MenuRow(
              icon: Icons.description,
              title: '${s.$1} statement',
              trailing: StatusChip(s.$2),
              onTap: () => showMock(context, '${s.$1} statement downloaded.'),
            ),
          const EmptyState(
            icon: Icons.payments_outlined,
            title: 'Payout history',
            message: 'Agency payouts appear here once the rules are confirmed.',
            compact: true,
          ),
        ],
      ),
    );
  }
}

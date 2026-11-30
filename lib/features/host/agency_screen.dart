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

class _H {
  _H(this.name, this.id, this.status);

  final String name;
  final String id;
  final String status;
}

/// Agency / manager centre: assigned hosts, add host, summary metrics.
/// Commission, settlement and payout rules are Pending Confirmation.
class AgencyScreen extends StatefulWidget {
  const AgencyScreen({super.key});

  @override
  State<AgencyScreen> createState() => _AgencyScreenState();
}

class _AgencyScreenState extends State<AgencyScreen> {
  final _hosts = [
    _H('Angel Queen', '102925', 'Live'),
    _H('Dream Girl', '103486', 'Active'),
    _H('Star Boy', '104211', 'Offline'),
    _H('Cute Rose', '105873', 'Active'),
  ];
  int _tab = 0;

  Color _c(String s) => switch (s) {
    'Live' => AppColors.live,
    'Active' => AppColors.emeraldBright,
    _ => AppColors.textMuted,
  };

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Agency Center',
      titleIcon: Icons.business_center,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Overview', 'Hosts', 'Benefits'],
            expand: true,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13.5,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              padding: kBodyPadding,
              children: switch (_tab) {
                0 => _overview(),
                1 => _hostList(),
                _ => _benefits(),
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _overview() {
    return [
      NeonCard(
        radius: 20,
        padding: const EdgeInsets.all(14),
        gradient: const LinearGradient(
          colors: [Color(0xFF3A1670), Color(0xFF0F3A1C)],
        ),
        child: Row(
          children: [
            const MockAvatar(name: 'Royal Agency', size: 58, ringWidth: 3),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Royal Agency',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  Text(
                    'ID: 10001',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  SizedBox(height: 4),
                  LevelChip(10, gold: true),
                ],
              ),
            ),
            const StatusChip('Active'),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: StatTile(
              value: '${_hosts.length}',
              label: 'Hosts',
              icon: Icons.groups,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: StatTile(
              value: '2.5K',
              label: 'Members',
              icon: Icons.person,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: StatTile(
              value: '125K',
              label: 'Coins',
              icon: Icons.monetization_on,
            ),
          ),
        ],
      ),
      SectionTitle(
        'Agency Performance',
        padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
        actionLabel: 'Reports',
        onAction: () => Navigator.pushNamed(context, AppRoutes.agencyReports),
      ),
      const Row(
        children: [
          Expanded(
            child: StatTile(value: '2.5M', label: 'Total Coins'),
          ),
          SizedBox(width: 8),
          Expanded(
            child: StatTile(value: '250', label: 'Total Hosts'),
          ),
          SizedBox(width: 8),
          Expanded(
            child: StatTile(value: '+25%', label: 'Growth'),
          ),
        ],
      ),
      const MockNote(
        'Commission rates, settlements and payouts need written business rules.',
      ),
      GoldButton(
        label: 'Manage Agency',
        icon: Icons.settings,
        onPressed: () => setState(() => _tab = 1),
      ),
    ];
  }

  List<Widget> _hostList() {
    return [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Assigned hosts',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
          GreenButton(
            label: 'Add Host',
            icon: Icons.person_add,
            expand: false,
            height: 38,
            fontSize: 13,
            onPressed: _addHost,
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (_hosts.isEmpty)
        const EmptyState(
          icon: Icons.group_off_outlined,
          title: 'No hosts assigned',
          message: 'Add a host by their Clefgolive ID.',
          compact: true,
        )
      else
        for (final h in _hosts)
          NeonCard(
            margin: const EdgeInsets.only(bottom: 8),
            radius: 14,
            padding: const EdgeInsets.all(10),
            onTap: () => Navigator.pushNamed(
              context,
              AppRoutes.agencyHost,
              arguments: h.name,
            ),
            child: Row(
              children: [
                MockAvatar(
                  name: h.name,
                  size: 46,
                  online: h.status != 'Offline',
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        h.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'ID: ${h.id}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(h.status, color: _c(h.status)),
                IconButton(
                  icon: const Icon(
                    Icons.person_remove_outlined,
                    color: AppColors.live,
                    size: 20,
                  ),
                  onPressed: () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Remove ${h.name}?',
                      message: 'They will no longer belong to this agency.',
                      confirmLabel: 'Remove',
                      destructive: true,
                    );
                    if (ok && mounted) setState(() => _hosts.remove(h));
                  },
                ),
              ],
            ),
          ),
    ];
  }

  List<Widget> _benefits() {
    return [
      for (final b in const [
        (
          Icons.percent,
          'High commission rate',
          'Rates are defined by agreement',
        ),
        (Icons.event, 'Exclusive events', 'Agency-only campaigns'),
        (Icons.card_giftcard, 'Extra coin rewards', 'Milestone based'),
        (Icons.support_agent, 'Priority support', 'Dedicated manager'),
        (Icons.trending_up, 'Grow your team', 'Recruit and manage hosts'),
      ])
        MenuRow(icon: b.$1, title: b.$2, subtitle: b.$3),
    ];
  }

  void _addHost() {
    final id = TextEditingController();
    String? err;
    showNeonSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GoldText('Add Host', size: 20),
              const SizedBox(height: 12),
              NeonTextField(
                hint: 'Host Clefgolive ID',
                icon: Icons.tag,
                controller: id,
                keyboardType: TextInputType.number,
                errorText: err,
              ),
              const SizedBox(height: 12),
              GreenButton(
                label: 'Send Invitation',
                onPressed: () {
                  final v = id.text.trim();
                  if (v.length < 5) {
                    set(() => err = 'Enter a valid 5–8 digit ID');
                    return;
                  }
                  Navigator.pop(ctx);
                  setState(() => _hosts.add(_H('New Host $v', v, 'Active')));
                  showMock(context, 'Host added (mock).');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

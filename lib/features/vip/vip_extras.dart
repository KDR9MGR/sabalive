import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

class _Tier {
  const _Tier(this.name, this.price, this.color, this.perks);

  final String name;
  final String price;
  final Color color;
  final List<String> perks;
}

/// VIP tiers, benefits comparison and membership history.
/// Tiers, prices and benefits are placeholders until commercial rules are
/// approved.
class VipLevelsScreen extends StatefulWidget {
  const VipLevelsScreen({super.key});

  @override
  State<VipLevelsScreen> createState() => _VipLevelsScreenState();
}

class _VipLevelsScreenState extends State<VipLevelsScreen> {
  int _tab = 0;
  int _current = 1;

  static const _tiers = [
    _Tier('Bronze', r'$4.99', Color(0xFFCD7F32), [
      'Bronze badge',
      'Chat highlight',
      'Basic gift discounts',
    ]),
    _Tier('Silver', r'$9.99', Color(0xFFC9D1D9), [
      'Silver badge',
      'Higher gift rewards',
      'Priority support',
    ]),
    _Tier('Gold', r'$19.99', AppColors.gold, [
      'Gold badge & frame',
      'Entry effects',
      'VIP room access',
    ]),
    _Tier('Diamond', r'$49.99', AppColors.cyan, [
      'Diamond badge & frame',
      'Exclusive gifts',
      'Personal manager',
    ]),
  ];

  static const _benefits = <(String, List<bool>)>[
    ('Profile badge', [true, true, true, true]),
    ('Chat highlight', [true, true, true, true]),
    ('Gift reward boost', [false, true, true, true]),
    ('Priority support', [false, true, true, true]),
    ('Entry effects', [false, false, true, true]),
    ('VIP room access', [false, false, true, true]),
    ('Exclusive gifts', [false, false, false, true]),
  ];

  static const _history = [
    ('Silver — 3 months', '20 Nov 2026', 'Active'),
    ('Bronze — 1 month', '10 Oct 2026', 'Success'),
    ('Gold — 1 month', '02 Sep 2026', 'Refunded'),
    ('Bronze — 1 month', '01 Aug 2026', 'Failed'),
  ];

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'VIP Levels',
      titleIcon: Icons.workspace_premium,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Levels', 'Benefits', 'History'],
            expand: true,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13.5,
          ),
          Expanded(
            child: ListView(
              padding: kBodyPadding,
              children: [
                const SizedBox(height: 8),
                const MockNote(
                  'Plans, prices and benefits are placeholders until commercial rules are approved.',
                ),
                ...switch (_tab) {
                  0 => [
                    for (var i = 0; i < _tiers.length; i++)
                      NeonCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        borderColor: _tiers[i].color,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.workspace_premium,
                                  color: _tiers[i].color,
                                  size: 34,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'VIP ${_tiers[i].name}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 18,
                                      color: _tiers[i].color,
                                    ),
                                  ),
                                ),
                                if (i == _current)
                                  const StatusChip(
                                    'Current',
                                    color: AppColors.emeraldBright,
                                  )
                                else
                                  GoldText('${_tiers[i].price}/mo', size: 15),
                              ],
                            ),
                            const SizedBox(height: 8),
                            for (final p in _tiers[i].perks)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle,
                                      size: 16,
                                      color: AppColors.emeraldBright,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(p),
                                  ],
                                ),
                              ),
                            if (i != _current) ...[
                              const SizedBox(height: 10),
                              i > _current
                                  ? GoldButton(
                                      label: 'Upgrade to ${_tiers[i].name}',
                                      height: 42,
                                      fontSize: 14,
                                      onPressed: () async {
                                        final ok = await confirmDialog(
                                          context,
                                          title:
                                              'Upgrade to VIP ${_tiers[i].name}?',
                                          message:
                                              '${_tiers[i].price} per month. Payment is a mock in this build.',
                                          confirmLabel: 'Upgrade',
                                        );
                                        if (ok && context.mounted) {
                                          setState(() => _current = i);
                                        }
                                      },
                                    )
                                  : MiniButton(
                                      label: 'Switch to ${_tiers[i].name}',
                                      filled: false,
                                      color: AppColors.gold,
                                      height: 38,
                                      onPressed: () =>
                                          setState(() => _current = i),
                                    ),
                            ],
                          ],
                        ),
                      ),
                  ],
                  1 => [
                    NeonCard(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Expanded(flex: 3, child: SizedBox()),
                              for (final t in _tiers)
                                Expanded(
                                  child: Center(
                                    child: Text(
                                      t.name,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        color: t.color,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const Divider(),
                          for (final b in _benefits)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      b.$1,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ),
                                  for (final v in b.$2)
                                    Expanded(
                                      child: Icon(
                                        v
                                            ? Icons.check_circle
                                            : Icons.remove_circle_outline,
                                        size: 18,
                                        color: v
                                            ? AppColors.emeraldBright
                                            : AppColors.textMuted,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  _ => [
                    for (final h in _history)
                      MenuRow(
                        icon: Icons.receipt,
                        title: h.$1,
                        subtitle: h.$2,
                        trailing: StatusChip(h.$3),
                      ),
                    const SizedBox(height: 8),
                    MenuRow(
                      icon: Icons.receipt_long,
                      title: 'All transactions',
                      onTap: () =>
                          Navigator.pushNamed(context, AppRoutes.transactions),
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

class _Reward {
  _Reward(this.level, this.reward, this.unlockedAt);

  final int level;
  final String reward;
  final int unlockedAt;
  bool claimed = false;
}

/// Level-up rewards. Claims happen once per reward; real claims are validated
/// server-side to prevent duplicates.
class LevelRewardsScreen extends StatefulWidget {
  const LevelRewardsScreen({super.key});

  @override
  State<LevelRewardsScreen> createState() => _LevelRewardsScreenState();
}

class _LevelRewardsScreenState extends State<LevelRewardsScreen> {
  int _tab = 0;
  final _levels = [10, 20, 30, 40, 50];
  late final List<List<_Reward>> _data = [
    for (var t = 0; t < 3; t++)
      [
        for (final l in _levels)
          _Reward(
            l,
            [
              '+2,000 coins',
              '+5,000 coins',
              'Profile frame',
              '+20,000 coins',
              'Exclusive gift',
            ][_levels.indexOf(l)],
            l,
          )..claimed = l == 10 && t == 0,
      ],
  ];

  @override
  Widget build(BuildContext context) {
    const current = [42, 38, 12];
    final cur = current[_tab];
    final list = _data[_tab];
    return AppScaffold(
      title: 'Level Rewards',
      titleIcon: Icons.card_giftcard,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Charm', 'Wealth', 'User'],
            expand: true,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          Expanded(
            child: ListView(
              padding: kBodyPadding,
              children: [
                const SizedBox(height: 8),
                const MockNote(
                  'Level thresholds and rewards are Pending Confirmation.',
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Your level: Lv.$cur',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                for (final r in list)
                  NeonCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    radius: 14,
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: cur >= r.level
                                  ? AppColors.gold
                                  : AppColors.textMuted,
                              width: 2,
                            ),
                          ),
                          child: Text(
                            '${r.level}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: cur >= r.level
                                  ? AppColors.gold
                                  : AppColors.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Reach Lv.${r.level}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                r.reward,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.gold,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (r.claimed)
                          const StatusChip('Claimed')
                        else if (cur >= r.level)
                          MiniButton(
                            label: 'Claim',
                            onPressed: () {
                              setState(() => r.claimed = true);
                              showMock(context, 'Reward claimed.');
                            },
                          )
                        else
                          Text(
                            '${r.level - cur} to go',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

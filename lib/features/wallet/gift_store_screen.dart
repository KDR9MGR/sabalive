import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';

/// Gift store (catalogue), gift bag and history.
class GiftStoreScreen extends StatefulWidget {
  const GiftStoreScreen({super.key});

  @override
  State<GiftStoreScreen> createState() => _GiftStoreScreenState();
}

class _GiftStoreScreenState extends State<GiftStoreScreen> {
  static const _cats = [
    'All Gifts',
    'Popular',
    'Luxury',
    'Lucky',
    'Vehicles',
    'Effects',
  ];
  int _view = 0;
  int _cat = 0;

  List<MockGift> get _gifts => _cat == 0
      ? mockGifts
      : mockGifts.where((g) => g.category == _cats[_cat]).toList();

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Gift Store',
      titleIcon: Icons.card_giftcard,
      actions: [
        GestureDetector(
          onTap: () => Navigator.pushNamed(context, AppRoutes.wallet),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.gold),
            ),
            child: Row(
              children: [
                const CoinIcon(size: 16),
                const SizedBox(width: 4),
                Text(
                  formatNum(kMockCoins),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.gold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Store', 'Gift Bag', 'History'],
            expand: true,
            selected: _view,
            onChanged: (i) => setState(() => _view = i),
            height: 36,
            fontSize: 13.5,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: switch (_view) {
              0 => _store(),
              1 => const EmptyState(
                icon: Icons.shopping_bag_outlined,
                title: 'Your gift bag is empty',
                message:
                    'Gifts you receive from events and rewards appear here.',
              ),
              _ => ListView(
                padding: kBodyPadding,
                children: [
                  for (final t in mockTransactions.where(
                    (t) => t.kind == 'Gifts',
                  ))
                    MenuRow(
                      icon: t.amount.startsWith('-')
                          ? Icons.call_made
                          : Icons.call_received,
                      iconColor: t.amount.startsWith('-')
                          ? AppColors.live
                          : AppColors.emeraldBright,
                      title: t.title,
                      subtitle: t.date,
                      trailing: Text(
                        t.amount,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }

  Widget _store() {
    final g = _gifts;
    return Column(
      children: [
        NeonTabs(
          labels: _cats,
          selected: _cat,
          onChanged: (i) => setState(() => _cat = i),
          height: 32,
          fontSize: 12.5,
        ),
        Expanded(
          child: ListView(
            padding: kBodyPadding,
            children: [
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.78,
                children: [
                  for (final x in g)
                    NeonCard(
                      onTap: () => _open(x),
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 2,
                      ),
                      radius: 14,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          GiftArt(gift: x, size: 42),
                          const SizedBox(height: 4),
                          Text(
                            x.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const CoinIcon(size: 12),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  formatNum(x.price),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.gold,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              NeonCard(
                gradient: const LinearGradient(
                  colors: [Color(0xFF3A1670), Color(0xFF12082A)],
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      color: AppColors.gold,
                      size: 34,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GoldText('Special Gift Effects', size: 16),
                          Text(
                            'Unique • Animated • Live room effects',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    MiniButton(
                      label: 'Explore',
                      onPressed: () => setState(() => _cat = 5),
                      color: AppColors.gold,
                      filled: false,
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

  void _open(MockGift g) {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GiftArt(gift: g, size: 96),
            Text(
              g.name,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CoinIcon(size: 18),
                const SizedBox(width: 5),
                Text(
                  formatNum(g.price),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: AppColors.gold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Category: ${g.category}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            GreenButton(
              label: 'Send in a live room',
              icon: Icons.sensors,
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(
                  context,
                  AppRoutes.liveRoom,
                  arguments: 'Angel Queen',
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

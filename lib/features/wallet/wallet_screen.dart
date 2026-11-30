import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

/// Wallet: balances, buy coins, payment result states and withdrawal form.
/// All payment/withdraw actions are mocks — balances must only change from
/// trusted server callbacks in the real app.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  int _pack = 0;
  bool _busy = false;

  Future<void> _pay() async {
    final pack = mockCoinPacks[_pack];
    final method = await showNeonSheet<String>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GoldText('Pay ${pack.price}', size: 20),
            Text(
              '${pack.coins} coins',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            for (final m in const [
              ('UPI', Icons.qr_code_2),
              ('PhonePe', Icons.phone_android),
              ('Google Pay', Icons.g_mobiledata),
              ('Paytm', Icons.account_balance_wallet),
              ('Card', Icons.credit_card),
              ('Net Banking', Icons.account_balance),
            ])
              MenuRow(
                icon: m.$2,
                title: m.$1,
                onTap: () => Navigator.pop(ctx, m.$1),
              ),
          ],
        ),
      ),
    );
    if (method == null || !mounted) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    setState(() => _busy = false);
    _showResult(pack, method);
  }

  void _showResult(MockCoinPack pack, String method) {
    var state = 'Pending';
    showNeonSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final (
            IconData icon,
            Color color,
            String title,
            String body,
          ) = switch (state) {
            'Success' => (
              Icons.check_circle,
              AppColors.emeraldBright,
              'Payment confirmed',
              '${pack.coins} coins were added to your wallet.',
            ),
            'Failed' => (
              Icons.cancel,
              AppColors.live,
              'Payment failed',
              'No money was taken. Please try again or use another method.',
            ),
            _ => (
              Icons.hourglass_top,
              AppColors.gold,
              'Payment pending',
              'Coins are credited only after the payment gateway confirms the payment on our server.',
            ),
          };
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Preview state',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                const SizedBox(height: 6),
                NeonTabs(
                  labels: const ['Pending', 'Success', 'Failed'],
                  selected: ['Pending', 'Success', 'Failed'].indexOf(state),
                  expand: true,
                  padding: EdgeInsets.zero,
                  height: 32,
                  fontSize: 12.5,
                  onChanged: (i) =>
                      set(() => state = ['Pending', 'Success', 'Failed'][i]),
                ),
                const SizedBox(height: 16),
                Icon(icon, color: color, size: 64),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${pack.price} via $method  •  Ref TX-90${pack.price.length}12',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 16),
                state == 'Failed'
                    ? GreenButton(
                        label: 'Try Again',
                        onPressed: () => Navigator.pop(ctx),
                      )
                    : GreenButton(
                        label: 'View Transactions',
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.pushNamed(context, AppRoutes.transactions);
                        },
                      ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Wallet & Coins',
      titleIcon: Icons.account_balance_wallet,
      actions: [
        HeaderIcon(
          icon: Icons.headset_mic_outlined,
          onTap: () => Navigator.pushNamed(context, AppRoutes.help),
        ),
      ],
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            radius: 18,
            padding: const EdgeInsets.all(14),
            gradient: const LinearGradient(
              colors: [Color(0xFF0F3A1C), Color(0xFF031008)],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.workspace_premium,
                      color: AppColors.gold,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    const GoldText('My Wallet', size: 18, italic: true),
                    const Spacer(),
                    const Text(
                      'Account ID: 102925',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _balance(
                        'Coins Balance',
                        formatNum(kMockCoins),
                        const CoinIcon(size: 30),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 44,
                      color: AppColors.gold.withValues(alpha: 0.4),
                    ),
                    Expanded(
                      child: _balance(
                        'Diamonds',
                        formatNum(kMockDiamonds),
                        const DiamondIcon(size: 30),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: const [
              Expanded(
                child: _MiniStat(
                  Icons.account_balance_wallet,
                  AppColors.purple,
                  'Total Earnings',
                  r'$6,240.00',
                ),
              ),
              SizedBox(width: 6),
              Expanded(
                child: _MiniStat(
                  Icons.event_available,
                  AppColors.emerald,
                  'Withdrawable',
                  r'$5,920.00',
                ),
              ),
              SizedBox(width: 6),
              Expanded(
                child: _MiniStat(
                  Icons.lock,
                  AppColors.goldMid,
                  'Pending',
                  r'$320.00',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 74,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _act(Icons.monetization_on, 'Buy Coins', () {
                  if (_busy) return;
                  _pay();
                }),
                _act(
                  Icons.card_giftcard,
                  'Get Rewards',
                  () => Navigator.pushNamed(context, AppRoutes.dailyTasks),
                ),
                _act(
                  Icons.confirmation_number_outlined,
                  'Redeem Code',
                  () => Navigator.pushNamed(context, AppRoutes.redeem),
                ),
                _act(
                  Icons.atm,
                  'Withdraw',
                  () => Navigator.pushNamed(context, AppRoutes.withdraw),
                ),
                _act(
                  Icons.swap_horiz,
                  'Transfer',
                  () => Navigator.pushNamed(context, AppRoutes.transfer),
                ),
                _act(
                  Icons.workspace_premium,
                  'VIP Center',
                  () => Navigator.pushNamed(context, AppRoutes.vip),
                ),
                _act(
                  Icons.history,
                  'History',
                  () => Navigator.pushNamed(context, AppRoutes.transactions),
                ),
              ],
            ),
          ),
          SectionTitle(
            'Buy Coins',
            icon: Icons.monetization_on,
            padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
            actionLabel: 'History',
            onAction: () =>
                Navigator.pushNamed(context, AppRoutes.transactions),
          ),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.15,
            children: [
              for (var i = 0; i < mockCoinPacks.length; i++) _pack_(i),
            ],
          ),
          const SizedBox(height: 12),
          GoldButton(
            label: 'Pay ${mockCoinPacks[_pack].price}',
            icon: Icons.lock_outline,
            loading: _busy,
            onPressed: _pay,
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              'Secure payment • coins credited after server confirmation',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ),
          const SectionTitle(
            'Withdraw & manage',
            icon: Icons.account_balance,
            padding: EdgeInsets.fromLTRB(2, 18, 2, 8),
          ),
          MenuRow(
            icon: Icons.atm,
            title: 'Withdraw earnings',
            subtitle: r'$5,920.00 available',
            onTap: () => Navigator.pushNamed(context, AppRoutes.withdraw),
          ),
          MenuRow(
            icon: Icons.swap_horiz,
            title: 'Transfer coins',
            subtitle: 'Send coins to another user',
            onTap: () => Navigator.pushNamed(context, AppRoutes.transfer),
          ),
          MenuRow(
            icon: Icons.confirmation_number_outlined,
            title: 'Redeem a code',
            onTap: () => Navigator.pushNamed(context, AppRoutes.redeem),
          ),
          MenuRow(
            icon: Icons.payment,
            title: 'Payment methods',
            subtitle: 'UPI, cards and bank accounts',
            onTap: () => Navigator.pushNamed(context, AppRoutes.paymentMethods),
          ),
        ],
      ),
    );
  }

  Widget _balance(String label, String value, Widget icon) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
            GoldText(value, size: 22),
          ],
        ),
        const SizedBox(width: 6),
        const Icon(Icons.add_circle_outline, color: AppColors.gold, size: 22),
      ],
    );
  }

  Widget _act(IconData icon, String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconTile(
        width: 78,
        compact: true,
        icon: icon,
        label: label,
        onTap: onTap,
      ),
    );
  }

  Widget _pack_(int i) {
    final p = mockCoinPacks[i];
    final on = i == _pack;
    return GestureDetector(
      onTap: () => setState(() => _pack = i),
      child: Container(
        decoration: BoxDecoration(
          gradient: on
              ? const LinearGradient(
                  colors: [Color(0xFF145A24), Color(0xFF06200D)],
                )
              : AppColors.cardGradient,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: on
                ? AppColors.emeraldBright
                : AppColors.gold.withValues(alpha: 0.6),
            width: on ? 2 : 1.1,
          ),
          boxShadow: on
              ? [
                  BoxShadow(
                    color: AppColors.emeraldGlow.withValues(alpha: 0.45),
                    blurRadius: 12,
                  ),
                ]
              : null,
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    p.price,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Icon(Icons.savings, color: AppColors.gold, size: 22),
                  const SizedBox(height: 3),
                  Text(
                    '${p.coins} Coins',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldLight,
                    ),
                  ),
                ],
              ),
            ),
            if (p.best)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.pink,
                    borderRadius: BorderRadius.only(
                      topRight: Radius.circular(13),
                      bottomLeft: Radius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Best Value',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.icon, this.color, this.label, this.value);

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return NeonCard(
      radius: 14,
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                    ),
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

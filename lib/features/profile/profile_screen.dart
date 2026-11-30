import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

/// Own profile: identity, stats, charm & wealth levels, shortcuts, menu.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final content = ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                const MockAvatar(
                  name: 'Angel Queen',
                  size: 86,
                  ringWidth: 3,
                  crown: true,
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: GestureDetector(
                    onTap: () =>
                        Navigator.pushNamed(context, AppRoutes.editProfile),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        gradient: AppColors.emeraldGradient,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.gold),
                      ),
                      child: const Icon(Icons.edit, size: 14),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Flexible(
                        child: Text(
                          'Angel Queen',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      SizedBox(width: 5),
                      Icon(Icons.verified, color: AppColors.blue, size: 18),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Text(
                        'ID: 102925',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(
                            const ClipboardData(text: '102925'),
                          );
                          showMock(context, 'ID copied.');
                        },
                        child: const Icon(
                          Icons.copy,
                          size: 15,
                          color: AppColors.gold,
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () =>
                            Navigator.pushNamed(context, AppRoutes.qrProfile),
                        child: const Icon(
                          Icons.qr_code_2,
                          size: 18,
                          color: AppColors.gold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Row(
                    children: [
                      LevelChip(78),
                      SizedBox(width: 6),
                      VipChip(label: 'VIP 5'),
                    ],
                  ),
                ],
              ),
            ),
            if (!embedded) const SizedBox.shrink(),
            HeaderIcon(
              icon: Icons.settings_outlined,
              onTap: () => Navigator.pushNamed(context, AppRoutes.settings),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Live Life, Make Friends & Share Happiness',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: StatTile(
                value: '2.68M',
                label: 'Followers',
                onTap: () => Navigator.pushNamed(context, AppRoutes.friends),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(
                value: '680',
                label: 'Following',
                onTap: () => Navigator.pushNamed(context, AppRoutes.friends),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(
                value: '56.2M',
                label: 'Total Coins',
                onTap: () => Navigator.pushNamed(context, AppRoutes.wallet),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(
                value: r'$6,240',
                label: 'Earnings',
                onTap: () =>
                    Navigator.pushNamed(context, AppRoutes.transactions),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _levelCard(
                context,
                'Charm Level',
                'Lv.42',
                0.64,
                AppColors.pink,
                Icons.favorite,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _levelCard(
                context,
                'Wealth Level',
                'Lv.38',
                0.41,
                AppColors.gold,
                Icons.diamond,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 78,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _quick(
                context,
                'My Wallet',
                Icons.account_balance_wallet,
                AppRoutes.wallet,
              ),
              _quick(
                context,
                'Buy Coins',
                Icons.monetization_on,
                AppRoutes.wallet,
              ),
              _quick(context, 'Withdraw', Icons.atm, AppRoutes.withdraw),
              _quick(
                context,
                'Rewards',
                Icons.card_giftcard,
                AppRoutes.dailyTasks,
              ),
              _quick(
                context,
                'My Level',
                Icons.stacked_line_chart,
                AppRoutes.levels,
              ),
              _quick(
                context,
                'VIP Center',
                Icons.workspace_premium,
                AppRoutes.vip,
              ),
              _quick(context, 'Badges', Icons.military_tech, AppRoutes.badges),
              _quick(context, 'QR Code', Icons.qr_code_2, AppRoutes.qrProfile),
            ],
          ),
        ),
        const SizedBox(height: 12),
        NeonCard(
          radius: 16,
          onTap: () => Navigator.pushNamed(context, AppRoutes.hostKyc),
          gradient: const LinearGradient(
            colors: [Color(0xFF3A1670), Color(0xFF12082A)],
          ),
          borderColor: AppColors.gold,
          child: Row(
            children: [
              const Icon(Icons.verified_user, color: AppColors.gold, size: 36),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Become a Verified Host',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'More exposure • Higher rewards • Official badge',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              MiniButton(
                label: 'Apply Now',
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.hostKyc),
                color: AppColors.gold,
                height: 30,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        MenuRow(
          icon: Icons.person_outline,
          title: 'My Profile',
          subtitle: 'Edit profile, photos & bio',
          onTap: () => Navigator.pushNamed(context, AppRoutes.editProfile),
        ),
        MenuRow(
          icon: Icons.mic_external_on,
          title: 'Host Center',
          subtitle: 'Go live, schedule & track earnings',
          onTap: () => Navigator.pushNamed(context, AppRoutes.hostCenter),
        ),
        MenuRow(
          icon: Icons.business_center_outlined,
          title: 'Agency / Team',
          subtitle: 'Hosts, sub-admins & agency tools',
          onTap: () => Navigator.pushNamed(context, AppRoutes.agency),
        ),
        MenuRow(
          icon: Icons.play_circle_outline,
          title: 'My Content',
          subtitle: 'Videos, photos & replays',
          onTap: () => Navigator.pushNamed(context, AppRoutes.myContent),
        ),
        MenuRow(
          icon: Icons.card_giftcard,
          title: 'My Gifts',
          subtitle: 'Received & sent gifts',
          onTap: () => Navigator.pushNamed(context, AppRoutes.giftStore),
        ),
        MenuRow(
          icon: Icons.receipt_long_outlined,
          title: 'Transaction History',
          subtitle: 'Coins, diamonds & withdrawals',
          onTap: () => Navigator.pushNamed(context, AppRoutes.transactions),
        ),
        MenuRow(
          icon: Icons.group_add_outlined,
          title: 'Invite & Earn',
          subtitle: 'Share your code, earn rewards',
          onTap: () => Navigator.pushNamed(context, AppRoutes.invite),
        ),
        MenuRow(
          icon: Icons.lock_outline,
          title: 'Security & Privacy',
          subtitle: 'Password, devices & privacy',
          onTap: () => Navigator.pushNamed(context, AppRoutes.security),
        ),
        MenuRow(
          icon: Icons.headset_mic_outlined,
          title: 'Help & Support',
          subtitle: 'FAQ, tickets & contact',
          onTap: () => Navigator.pushNamed(context, AppRoutes.help),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: () async {
            final ok = await confirmDialog(
              context,
              title: 'Log out?',
              message: 'You will need to sign in again to access your account.',
              confirmLabel: 'Log Out',
              destructive: true,
            );
            if (ok && context.mounted) {
              Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.login,
                (r) => false,
              );
            }
          },
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.live),
              color: AppColors.live.withValues(alpha: 0.08),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.logout, color: AppColors.live, size: 20),
                SizedBox(width: 8),
                Text(
                  'Log Out',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.live,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    if (embedded) {
      return Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: BrandLogo(size: 22, showTagline: false),
            ),
          ),
          Expanded(child: content),
        ],
      );
    }
    return AppScaffold(
      title: 'My Profile',
      titleIcon: Icons.person,
      body: content,
    );
  }

  Widget _quick(BuildContext c, String label, IconData icon, String route) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconTile(
        width: 76,
        compact: true,
        icon: icon,
        label: label,
        onTap: () => Navigator.pushNamed(c, route),
      ),
    );
  }

  Widget _levelCard(
    BuildContext c,
    String title,
    String lv,
    double p,
    Color color,
    IconData icon,
  ) {
    return NeonCard(
      onTap: () => Navigator.pushNamed(c, AppRoutes.levels),
      borderColor: color,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            lv,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          NeonProgress(value: p, color: color),
        ],
      ),
    );
  }
}

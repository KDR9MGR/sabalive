import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/avatar_picker.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_avatar.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/level_star.dart';
import '../../core/widgets/refresh_while_visible.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../router/app_nav.dart';
import '../../state/auth_controller.dart';
import '../../state/session_controller.dart';
import '../../state/wallet_controller.dart';
import '../../theme/app_colors.dart';
import 'blocked_users_screen.dart';
import '../vip/vip_decor.dart';
import 'widgets/profile_header.dart';
import 'widgets/profile_labels.dart';
import 'widgets/profile_vip_banner.dart';
import '../../core/i18n/language_picker.dart';
import '../../core/i18n/text.dart';
import '../../config/feature_flags.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _uploadingPhoto = false;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user ?? Mock.me;
    final wallet = context.watch<WalletController>();
    final onThisTab = context.select<SessionController, bool>((s) => s.tab == kProfileTab);

    // the levels shown here come from the profile read at sign-in: while this tab is open, look again (a level the panel changed, XP earned) so the stars are never stale
    return RefreshWhileVisible(
      active: onThisTab,
      onRefresh: () => context.read<AuthController>().refreshLevels(),
      child: _screen(context, user, wallet),
    );
  }

  Widget _screen(BuildContext context, AppUser user, WalletController wallet) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                child: Row(
                  children: [
                    Text('My Profile', style: Theme.of(context).textTheme.headlineSmall),
                    const Spacer(),
                    IconButton(
                      onPressed: () => AppNav.settings(context),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: VipCardBackdrop(
                  userId: user.id,
                  child: ProfileHeader(
                  photo: _photo(context, user),
                  name: Row(
                    children: [
                      Flexible(
                        child: VipName(user.id, user.name,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium),
                      ),
                      if (user.verified) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.verified_rounded,
                            color: AppColors.primaryBright, size: 16),
                      ],
                      // the flag of the country they chose (their own profile always shows it)
                      VipFlag(user, size: 17, ownProfile: true),
                    ],
                  ),
                  id: _copyableLine(context, 'ID: ${user.displayId}'),
                  pills: [
                    if (user.gender != null)
                      _pill(
                        icon: _genderIcon(user.gender!),
                        text: _genderLabel(user.gender!),
                        bg: AppColors.success.withValues(alpha: 0.18),
                        fg: AppColors.success,
                      ),
                    _pill(
                      icon: Icons.diamond_rounded,
                      text: compactCount(wallet.diamonds),
                      bg: AppColors.primary.withValues(alpha: 0.18),
                      fg: AppColors.primaryBright,
                    ),
                  ],
                  labels: ProfileLabelsRow(profileId: user.id, onBadgesTap: () => AppNav.badges(context, user.id)),
                  // Wealth (gold star) and Charm (shiny purple star); tapping opens the My Level screen.
                  levels: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => AppNav.myLevel(context),
                    child: LevelStars(
                      wealth: user.wealthLevel,
                      charm: user.charmLevel,
                      size: 26,
                    ),
                  ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _stat(context, 'Followers', compactCount(user.followers),
                        () => AppNav.followList(context, user.id, followers: true)),
                    _divider(),
                    _stat(context, 'Following', compactCount(user.following),
                        () => AppNav.followList(context, user.id, followers: false)),
                    _divider(),
                    _stat(context, 'Fans', compactCount(user.fans), () => AppNav.fansList(context, user.id)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (user.bio.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(user.bio,
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12.5, height: 1.5)),
                ),
              if (user.bio.isNotEmpty) const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: GradientButton(
                  label: 'Edit Profile',
                  height: 46,
                  onPressed: () => AppNav.editProfile(context),
                ),
              ),
              const SizedBox(height: 18),
              // the gold VIP strip (back since 2026-11-05): it opens the VIP list (since 2026-11-06; before that the Store's Lucky ID tab). It was "coming soon" on 2026-11-07, open from
              // 2026-11-08, "coming soon" in the +25 bundle (2026-11-12) and open again since 2026-11-14: FeatureFlags.vipComingSoon decides (and while it is true iOS does not show the strip at all)
              if (FeatureFlags.vipStripVisible) ...[
                ProfileVipBanner(onTap: () => FeatureFlags.vipComingSoon ? _soon(context, 'VIP') : AppNav.vip(context)),
                const SizedBox(height: 16),
              ],
              // the wallet strip (coins, diamonds, Wallet) is not on the core-only iPhone build
              if (FeatureFlags.walletEntriesVisible) ...[
                _walletStrip(context, wallet),
                const SizedBox(height: 20),
              ],
              _menuGrid(context, user),
              const SizedBox(height: 8),
              _signOut(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photo(BuildContext context, AppUser user) {
    // the avatar's footprint includes its frame, bigger when there is one so the picture stays near 78
    final footprint = AppAvatar.showsFrame(136, user.frameUrl) ? 136.0 : 92.0;
    final inset = (footprint - AppAvatar.pictureSize(footprint, user.frameUrl)) / 2;
    return GestureDetector(
      onTap: _uploadingPhoto
          ? null
          : () => pickAndUploadAvatar(context,
              onBusyChanged: (busy) {
                if (mounted) setState(() => _uploadingPhoto = busy);
              }),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AppAvatar(name: user.name, imageUrl: user.avatarUrl, frameUrl: user.frameUrl, size: footprint, ring: true),
          if (_uploadingPhoto)
            Positioned.fill(
              // over the picture only, not the frame around it
              child: Padding(
                padding: EdgeInsets.all(inset),
                child: Container(
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black54),
                  alignment: Alignment.center,
                  child: const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                ),
              ),
            ),
          Positioned(
            right: inset - 2,
            bottom: inset - 2,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.bg, width: 2),
              ),
              child: const Icon(Icons.camera_alt_rounded, size: 13, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  IconData _genderIcon(String g) => switch (g) {
        'female' => Icons.female_rounded,
        'male' => Icons.male_rounded,
        _ => Icons.transgender_rounded,
      };

  String _genderLabel(String g) => switch (g) {
        'female' => 'F',
        'male' => 'M',
        _ => 'O',
      };

  Widget _pill({
    required IconData icon,
    required String text,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 3),
          Text(text,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }

  Widget _copyableLine(BuildContext context, String text) {
    return GestureDetector(
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: text));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Copied "$text"'), duration: const Duration(seconds: 1)),
          );
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
          const SizedBox(width: 4),
          const Icon(Icons.copy_rounded, size: 13, color: AppColors.textMuted),
        ],
      ),
    );
  }

  Widget _stat(
          BuildContext context, String label, String value, VoidCallback? onTap) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 16)),
            Text(label,
                style:
                    const TextStyle(fontSize: 11, color: AppColors.textMuted)),
          ],
        ),
      );

  Widget _divider() =>
      Container(width: 1, height: 28, color: AppColors.stroke);

  Widget _walletStrip(BuildContext context, WalletController wallet) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.stroke),
      ),
      child: Row(
        children: [
          _walletCell(Icons.monetization_on_rounded, AppColors.coin, 'Coins',
              compactCount(wallet.coins)),
          Container(width: 1, height: 34, color: AppColors.stroke),
          _walletCell(Icons.diamond_rounded, AppColors.diamond, 'Diamonds',
              compactCount(wallet.diamonds)),
          Container(width: 1, height: 34, color: AppColors.stroke),
          Expanded(
            child: GestureDetector(
              onTap: () => AppNav.wallet(context),
              child: Column(
                children: [
                  Icon(Icons.account_balance_wallet_rounded,
                      color: AppColors.primaryBright, size: 20),
                  SizedBox(height: 4),
                  Text('Wallet',
                      style: TextStyle(
                          fontSize: 11, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _walletCell(IconData icon, Color color, String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w600,
                  fontSize: 13)),
          Text(label,
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
        ],
      ),
    );
  }

  void _soon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature is coming soon')),
    );
  }

  Widget _menuGrid(BuildContext context, AppUser user) {
    // The core-only iPhone build (FeatureFlags.iosCoreOnly, docs/IOS_CORE_ONLY.md) keeps only what a live needs: block list, feedback, notifications, language, privacy / help, settings.
    final full = !FeatureFlags.iosCoreOnly;
    final items = <(IconData, String, VoidCallback)>[
      if (full) (Icons.bar_chart_rounded, 'Creator Dashboard', () => AppNav.hostDashboard(context)),
      if (full) (Icons.account_balance_wallet_rounded, 'Wallet & Earnings', () => AppNav.wallet(context)),
      if (full) (Icons.storefront_rounded, 'Store', () => AppNav.store(context)),
      if (full) (Icons.military_tech_rounded, 'My Level', () => AppNav.myLevel(context)),
      if (full) (Icons.shopping_bag_outlined, 'My Bag', () => AppNav.bag(context)),
      if (full) (Icons.account_circle_outlined, 'Frames', () => AppNav.frames(context)),
      if (full) (Icons.apartment_rounded, 'Apply for Agency', () => AppNav.applyAgency(context)),
      if (full) (Icons.workspace_premium_rounded, 'Badges', () => AppNav.badges(context, user.id)),
      if (full) (Icons.person_add_alt_1_rounded, 'Invite a Friend', () => AppNav.referrals(context)),
      if (full) (Icons.visibility_outlined, 'Profile Visitors', () => AppNav.profileVisitors(context)),
      (
        Icons.block_rounded,
        'Blocked Users',
        () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const BlockedUsersScreen())),
      ),
      // entries that only say "coming soon" are hidden on iOS (the App Store refuses placeholder screens)
      if (FeatureFlags.comingSoonVisible && full) (Icons.auto_awesome_outlined, 'Room Effects', () => _soon(context, 'Room Effects')),
      (Icons.feedback_outlined, 'Feedback', () => AppNav.feedback(context)),
      (Icons.notifications_none_rounded, 'Notifications', () => AppNav.notifications(context)),
      (Icons.translate_rounded, 'Language', () => showLanguagePicker(context)),
      (Icons.shield_outlined, 'Privacy & Safety', () => AppNav.settings(context)),
      (Icons.help_outline_rounded, 'Help & Support', () => AppNav.settings(context)),
      if (FeatureFlags.comingSoonVisible && full) (Icons.groups_rounded, 'Family', () => _soon(context, 'Family')),
      (Icons.settings_outlined, 'Settings', () => AppNav.settings(context)),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      // A fixed row height just taller than a tile (icon + two label lines): the
      // cells used to be much taller than their content, which left a wide empty
      // band under the last row, above Sign Out.
      child: GridView(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisExtent: 94,
          mainAxisSpacing: 6,
        ),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final (icon, label, onTap) in items) _gridTile(icon, label, onTap),
        ],
      ),
    );
  }

  Widget _gridTile(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.stroke),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: AppColors.primaryBright, size: 23),
          ),
          const SizedBox(height: 6),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 10.5, color: AppColors.textSecondary, height: 1.2)),
        ],
      ),
    );
  }

  Widget _signOut(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: ListTile(
        onTap: () => context.read<AuthController>().signOut(),
        leading: const Icon(Icons.logout_rounded, color: AppColors.danger, size: 20),
        title: const Text('Sign Out',
            style: TextStyle(fontSize: 13.5, color: AppColors.danger)),
      ),
    );
  }
}

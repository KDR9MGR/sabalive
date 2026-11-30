import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/share_sheet.dart';
import '../../core/widgets/tiles.dart';

/// Settings & Privacy hub. Every row opens its own sub-screen (or a picker).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _sound = true;
  String _language = 'English';

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Settings & Privacy',
      titleIcon: Icons.settings,
      body: ListView(
        padding: kBodyPadding,
        children: [
          _head('Account'),
          MenuRow(
            icon: Icons.person_outline,
            title: 'Account Settings',
            subtitle: 'Profile, sign-in and linked accounts',
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.accountSettings),
          ),
          MenuRow(
            icon: Icons.shield_outlined,
            title: 'Security Center',
            subtitle: 'Password, devices & verification',
            onTap: () => Navigator.pushNamed(context, AppRoutes.security),
          ),
          MenuRow(
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy',
            subtitle: 'Who can see and contact you',
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.privacySettings),
          ),
          MenuRow(
            icon: Icons.block,
            title: 'Blocked Users',
            subtitle: 'Manage blocked accounts',
            onTap: () => Navigator.pushNamed(context, AppRoutes.blocked),
          ),
          _head('Notifications'),
          MenuRow(
            icon: Icons.notifications_active_outlined,
            title: 'Notification Settings',
            subtitle: 'Push, categories and quiet hours',
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.notificationSettings),
          ),
          _head('Preferences'),
          MenuRow(
            icon: Icons.translate,
            title: 'Language',
            subtitle: _language,
            onTap: () => _choose(
              'Language',
              const ['English', 'हिन्दी', 'العربية', 'বাংলা', 'اردو'],
              _language,
              (v) => setState(() => _language = v),
            ),
          ),
          SwitchRow(
            icon: Icons.volume_up_outlined,
            title: 'Sound & vibration',
            subtitle: 'In-app sounds and haptics',
            value: _sound,
            onChanged: (v) => setState(() => _sound = v),
          ),
          const MenuRow(
            icon: Icons.palette_outlined,
            title: 'Appearance',
            subtitle: 'Royal Black (Dark) theme',
            trailing: StatusChip('Dark', color: AppColors.gold),
          ),
          _head('Storage'),
          MenuRow(
            icon: Icons.cleaning_services_outlined,
            title: 'Clear cache',
            subtitle: 'Free up 42 MB',
            onTap: () async {
              final ok = await confirmDialog(
                context,
                title: 'Clear cache?',
                message:
                    'Temporary files will be removed. Your account is not affected.',
                confirmLabel: 'Clear',
              );
              if (ok && context.mounted) showMock(context, 'Cache cleared.');
            },
          ),
          _head('Support & About'),
          MenuRow(
            icon: Icons.headset_mic_outlined,
            title: 'Help & Support',
            subtitle: 'FAQ, tickets & contact',
            onTap: () => Navigator.pushNamed(context, AppRoutes.help),
          ),
          MenuRow(
            icon: Icons.feedback_outlined,
            title: 'Report & Feedback',
            subtitle: 'Tell us what to improve',
            onTap: () => Navigator.pushNamed(context, AppRoutes.report),
          ),
          MenuRow(
            icon: Icons.description_outlined,
            title: 'Terms & Privacy Policy',
            onTap: () => Navigator.pushNamed(context, AppRoutes.terms),
          ),
          MenuRow(
            icon: Icons.star_outline,
            title: 'Rate Clefgolive',
            onTap: () => showRateDialog(context),
          ),
          MenuRow(
            icon: Icons.share_outlined,
            title: 'Share the app',
            onTap: () => showShareSheet(
              context,
              title: 'Share Clefgolive',
              link: 'https://clefgolive.app',
            ),
          ),
          MenuRow(
            icon: Icons.info_outline,
            title: 'About Clefgolive',
            subtitle: 'Version 1.0.0 (mock build)',
            onTap: () => Navigator.pushNamed(context, AppRoutes.about),
          ),
          _head('Design review'),
          MenuRow(
            icon: Icons.grid_view,
            title: 'All screens',
            subtitle: 'Jump to any mock screen',
            onTap: () => Navigator.pushNamed(context, AppRoutes.directory),
          ),
          MenuRow(
            icon: Icons.layers_outlined,
            title: 'UI states',
            subtitle: 'Loading, empty, error & offline',
            onTap: () => Navigator.pushNamed(context, AppRoutes.states),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () async {
              final ok = await confirmDialog(
                context,
                title: 'Log out?',
                message: 'You will need to sign in again.',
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
          const SizedBox(height: 16),
          const Center(child: BrandLogo(size: 18, showMark: false)),
        ],
      ),
    );
  }

  Widget _head(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
    child: GoldText(t, size: 16),
  );

  void _choose(
    String title,
    List<String> opts,
    String current,
    ValueChanged<String> on,
  ) {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GoldText(title, size: 18),
            const SizedBox(height: 6),
            for (final o in opts)
              ListTile(
                title: Text(o),
                trailing: o == current
                    ? const Icon(
                        Icons.check_circle,
                        color: AppColors.emeraldBright,
                      )
                    : null,
                onTap: () {
                  on(o);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }
}

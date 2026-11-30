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

/// Security centre: verification, password, devices, delete account.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  final _devices = <(String, String, bool)>[
    ('This device — Android', 'Active now • Mumbai, IN', true),
    ('Chrome on Windows', 'Yesterday, 9:12 PM', false),
    ('Samsung Galaxy A52', '12 Nov 2026', false),
  ];

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Security Center',
      titleIcon: Icons.verified_user,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            radius: 18,
            padding: const EdgeInsets.all(14),
            gradient: const LinearGradient(
              colors: [Color(0xFF0F3A1C), Color(0xFF031008)],
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.emeraldBright,
                      width: 3,
                    ),
                  ),
                  child: const Center(child: GoldText('82%', size: 20)),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Account is secure',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Verify your email to reach 100%.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'Verification',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          const MenuRow(
            icon: Icons.phone_android,
            title: 'Phone number',
            subtitle: '+91 98765 43210',
            trailing: StatusChip('Verified'),
          ),
          MenuRow(
            icon: Icons.email_outlined,
            title: 'Email address',
            subtitle: 'Not verified',
            trailing: MiniButton(
              label: 'Verify',
              onPressed: () => Navigator.pushNamed(
                context,
                AppRoutes.verifyContact,
                arguments: 'email',
              ),
              color: AppColors.gold,
              filled: false,
            ),
          ),
          MenuRow(
            icon: Icons.badge_outlined,
            title: 'Host identity (KYC)',
            subtitle: 'Required to receive payouts',
            onTap: () => Navigator.pushNamed(context, AppRoutes.hostKyc),
          ),
          const SectionTitle(
            'Sign-in',
            padding: EdgeInsets.fromLTRB(2, 10, 2, 8),
          ),
          MenuRow(
            icon: Icons.password,
            title: 'Change password',
            subtitle: 'Update your sign-in password',
            onTap: () => Navigator.pushNamed(context, AppRoutes.changePassword),
          ),
          MenuRow(
            icon: Icons.history,
            title: 'Login activity',
            subtitle: 'Devices and recent sign-ins',
            onTap: () => Navigator.pushNamed(context, AppRoutes.loginActivity),
          ),
          const MenuRow(
            icon: Icons.security,
            title: 'Two-factor authentication',
            subtitle: 'Roadmap item — not in baseline',
            trailing: StatusChip('Phase 2', color: AppColors.textSecondary),
          ),
          SectionTitle(
            'Logged-in devices',
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
          ),
          if (_devices.isEmpty)
            const EmptyState(
              icon: Icons.devices_other,
              title: 'No other devices',
              compact: true,
            )
          else
            for (var i = 0; i < _devices.length; i++)
              MenuRow(
                icon: i == 1 ? Icons.laptop : Icons.smartphone,
                title: _devices[i].$1,
                subtitle: _devices[i].$2,
                trailing: _devices[i].$3
                    ? const StatusChip(
                        'Current',
                        color: AppColors.emeraldBright,
                      )
                    : MiniButton(
                        label: 'Log out',
                        filled: false,
                        color: AppColors.live,
                        onPressed: () => setState(() => _devices.removeAt(i)),
                      ),
              ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, AppRoutes.deleteAccount),
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                border: Border.all(
                  color: AppColors.live.withValues(alpha: 0.7),
                ),
              ),
              child: const Text(
                'Delete account',
                style: TextStyle(
                  color: AppColors.live,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Blocked users list with unblock; becomes an empty state when cleared.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final _users = ['Rahul Verma', 'Spam Account 22'];

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Blocked Users',
      titleIcon: Icons.block,
      body: _users.isEmpty
          ? const EmptyState(
              icon: Icons.check_circle_outline,
              title: 'No blocked users',
              message: 'People you block can no longer follow or message you.',
            )
          : ListView(
              padding: kBodyPadding,
              children: [
                for (final u in _users)
                  NeonCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    radius: 14,
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        MockAvatar(name: u, size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            u,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        MiniButton(
                          label: 'Unblock',
                          filled: false,
                          color: AppColors.gold,
                          onPressed: () {
                            setState(() => _users.remove(u));
                            showMock(context, '$u unblocked (mock).');
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

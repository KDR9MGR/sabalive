import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';

/// Friends & follow management: Friends / Following / Followers / Suggested.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  int _tab = 3;

  @override
  Widget build(BuildContext context) {
    final list = switch (_tab) {
      0 => mockHosts.take(4).toList(),
      1 => mockHosts.take(5).toList(),
      2 => const <MockUser>[],
      _ => mockHosts,
    };
    return AppScaffold(
      title: 'Friends',
      titleIcon: Icons.people,
      actions: [
        HeaderIcon(
          icon: Icons.search,
          onTap: () => Navigator.pushNamed(context, AppRoutes.discover),
        ),
      ],
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Friends', 'Following', 'Followers', 'Suggested'],
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: list.isEmpty
                ? const EmptyState(
                    icon: Icons.people_outline,
                    title: 'No followers yet',
                    message:
                        'Go live and share your profile to grow your fan base.',
                  )
                : ListView.builder(
                    padding: kBodyPadding,
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final u = list[i];
                      return NeonCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        radius: 14,
                        padding: const EdgeInsets.all(10),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.userProfile,
                          arguments: u.name,
                        ),
                        child: Row(
                          children: [
                            MockAvatar(
                              name: u.name,
                              size: 48,
                              online: u.online,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          u.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      LevelChip(u.level),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    u.online
                                        ? 'Online now'
                                        : 'Last seen recently',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: u.online
                                          ? AppColors.emeraldBright
                                          : AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            MiniButton(
                              label: 'Message',
                              filled: false,
                              color: AppColors.gold,
                              onPressed: () => Navigator.pushNamed(
                                context,
                                AppRoutes.chat,
                                arguments: u.name,
                              ),
                            ),
                            const SizedBox(width: 6),
                            FollowButton(initial: _tab != 3),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

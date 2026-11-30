import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';

/// Route argument for [HostListScreen].
enum HostListKind { nearby, newArrivals, popular, topUsers, creators, live }

/// One screen behind several Discover / Home tiles. Pass a [HostListKind]
/// as the route argument.
class HostListScreen extends StatefulWidget {
  const HostListScreen({super.key});

  @override
  State<HostListScreen> createState() => _HostListScreenState();
}

class _HostListScreenState extends State<HostListScreen> {
  int _filter = 0;
  bool _init = false;
  HostListKind _kind = HostListKind.popular;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _kind = routeArgs<HostListKind>(context) ?? HostListKind.popular;
  }

  static const _extra = [
    'Nora Ali',
    'Hamza Larik',
    'Mehak Shah',
    'Aryan Singh',
  ];

  (String, IconData, List<String>) get _meta => switch (_kind) {
    HostListKind.nearby => (
      'Nearby Hosts',
      Icons.near_me,
      ['Within 1 km', '5 km', '10 km', '50 km'],
    ),
    HostListKind.newArrivals => (
      'New Arrivals',
      Icons.fiber_new,
      ['Today', 'This week', 'This month'],
    ),
    HostListKind.popular => (
      'Popular Hosts',
      Icons.workspace_premium,
      ['All', 'Singing', 'Gaming', 'Talk'],
    ),
    HostListKind.topUsers => (
      'Top Users',
      Icons.groups,
      ['Gifters', 'Most active', 'New'],
    ),
    HostListKind.creators => (
      'Discover Creators',
      Icons.auto_awesome,
      ['For you', 'Music', 'Dance', 'Comedy'],
    ),
    HostListKind.live => (
      'Live Streams',
      Icons.videocam,
      ['All', 'Live now', 'PK', 'Audio'],
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (title, icon, filters) = _meta;
    final users = [
      ...mockHosts,
      for (final n in _extra)
        MockUser(
          n,
          '10${n.length}9${n.codeUnitAt(0)}',
          40 + n.length,
          online: n.length.isEven,
        ),
    ];
    // Rotate the list per filter so each chip visibly changes the result.
    final shown = [
      ...users.skip(_filter),
      ...users.take(_filter),
    ].take(8 - _filter).toList();
    return AppScaffold(
      title: title,
      titleIcon: icon,
      body: Column(
        children: [
          NeonTabs(
            labels: filters,
            selected: _filter,
            onChanged: (i) => setState(() => _filter = i),
            height: 34,
            fontSize: 13,
          ),
          const SizedBox(height: 4),
          Expanded(
            child: shown.isEmpty
                ? const EmptyState(
                    icon: Icons.search_off,
                    title: 'Nobody here yet',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final u = shown[i];
                      final extra = switch (_kind) {
                        HostListKind.nearby =>
                          '${(i + 1) * (_filter + 1) * 0.4 + 0.3} km away',
                        HostListKind.newArrivals =>
                          'Joined ${i + 1} day(s) ago',
                        HostListKind.topUsers =>
                          '${(9 - i) * 1.3 + 2}M coins sent',
                        _ => '${(9 - i) * 12 + 40}K followers',
                      };
                      return NeonCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        radius: 14,
                        padding: const EdgeInsets.all(10),
                        onTap: () => Navigator.pushNamed(
                          context,
                          u.online && _kind == HostListKind.live
                              ? AppRoutes.liveRoom
                              : AppRoutes.userProfile,
                          arguments: u.name,
                        ),
                        child: Row(
                          children: [
                            MockAvatar(
                              name: u.name,
                              size: 50,
                              online: u.online,
                              crown: i == 0,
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
                                    extra,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_kind == HostListKind.live && u.online)
                              const Padding(
                                padding: EdgeInsets.only(right: 6),
                                child: LiveBadge(small: true),
                              ),
                            const FollowButton(),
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

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';
import 'host_list_screen.dart';
import 'room_card.dart';

/// Search & explore. Search targets (per requirements): users, hosts,
/// room IDs and live rooms.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _q = TextEditingController();
  int _scope = 0;
  String _query = '';
  final _recent = ['Angel Queen', 'PK Battle', '102925'];

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<MockUser> get _users => _query.toLowerCase() == 'none'
      ? const []
      : mockHosts
            .where(
              (h) =>
                  h.name.toLowerCase().contains(_query.toLowerCase()) ||
                  h.id.contains(_query) ||
                  _query.length < 2,
            )
            .toList();

  @override
  Widget build(BuildContext context) {
    final content = ListView(
      padding: kBodyPadding,
      children: [
        Row(
          children: [
            Expanded(
              child: NeonTextField(
                hint: 'Search users, hosts, room ID, live…',
                icon: Icons.search,
                controller: _q,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => _query = v.trim()),
                suffix: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() {
                          _q.clear();
                          _query = '';
                        }),
                      ),
              ),
            ),
            const SizedBox(width: 8),
            GoldButton(
              label: 'Search',
              expand: false,
              height: 46,
              fontSize: 14,
              onPressed: () {
                if (_query.isNotEmpty && !_recent.contains(_query)) {
                  setState(() => _recent.insert(0, _query));
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_query.isEmpty) ..._browse() else ..._results(),
      ],
    );
    if (widget.embedded) {
      return Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 6, 14, 2),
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
      title: 'Search & Explore',
      titleIcon: Icons.search,
      body: content,
    );
  }

  List<Widget> _browse() {
    return [
      SizedBox(
        height: 78,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            _cat(
              'Live Streams',
              Icons.videocam,
              () => _hosts(HostListKind.live),
            ),
            _cat(
              'Popular Hosts',
              Icons.workspace_premium,
              () => _hosts(HostListKind.popular),
            ),
            _cat(
              'Top Users',
              Icons.groups,
              () => _hosts(HostListKind.topUsers),
            ),
            _cat(
              'Hot Gifts',
              Icons.card_giftcard,
              () => Navigator.pushNamed(context, AppRoutes.giftStore),
            ),
            _cat(
              'Gaming',
              Icons.sports_esports,
              () => Navigator.pushNamed(context, AppRoutes.games),
            ),
            _cat(
              'Videos',
              Icons.play_circle,
              () => Navigator.pushNamed(context, AppRoutes.videos),
            ),
          ],
        ),
      ),
      if (_recent.isNotEmpty) ...[
        SectionTitle(
          'Recent Searches',
          icon: Icons.history,
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          actionLabel: 'Clear',
          onAction: () => setState(_recent.clear),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in _recent)
              GestureDetector(
                onTap: () => setState(() {
                  _q.text = r;
                  _query = r;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(r, style: const TextStyle(fontSize: 13)),
                ),
              ),
          ],
        ),
      ],
      SectionTitle(
        'Trending Live',
        icon: Icons.local_fire_department,
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        actionLabel: 'View All',
        onAction: () => _hosts(HostListKind.live),
      ),
      SizedBox(
        height: 150,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, i) => SizedBox(
            width: 112,
            child: RoomCard(room: mockRooms[[0, 1, 3, 0][i]]),
          ),
        ),
      ),
      SectionTitle(
        'Explore More',
        icon: Icons.explore,
        padding: const EdgeInsets.only(top: 16, bottom: 8),
      ),
      GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.9,
        children: [
          IconTile(
            icon: Icons.near_me,
            label: 'Nearby Hosts',
            onTap: () => _hosts(HostListKind.nearby),
          ),
          IconTile(
            icon: Icons.fiber_new,
            label: 'New Arrivals',
            onTap: () => _hosts(HostListKind.newArrivals),
          ),
          IconTile(
            icon: Icons.emoji_events,
            label: 'Top Rankings',
            onTap: () => Navigator.pushNamed(context, AppRoutes.rankings),
          ),
          IconTile(
            icon: Icons.casino,
            label: 'Lucky Draw',
            onTap: () => Navigator.pushNamed(context, AppRoutes.luckyBox),
          ),
          IconTile(
            icon: Icons.sports_esports,
            label: 'Game Zone',
            onTap: () => Navigator.pushNamed(context, AppRoutes.games),
          ),
          IconTile(
            icon: Icons.event,
            label: 'Events',
            onTap: () => Navigator.pushNamed(context, AppRoutes.events),
          ),
          IconTile(
            icon: Icons.person_add_alt_1,
            label: 'Friend Recommend',
            onTap: () => Navigator.pushNamed(context, AppRoutes.friends),
          ),
          IconTile(
            icon: Icons.auto_awesome,
            label: 'Discover Creators',
            onTap: () => _hosts(HostListKind.creators),
          ),
        ],
      ),
    ];
  }

  List<Widget> _results() {
    final users = _users;
    return [
      NeonTabs(
        labels: const ['All', 'Users', 'Hosts', 'Rooms'],
        selected: _scope,
        onChanged: (i) => setState(() => _scope = i),
        padding: EdgeInsets.zero,
        height: 34,
        fontSize: 13,
      ),
      const SizedBox(height: 8),
      if (users.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 40),
          child: EmptyState(
            icon: Icons.search_off,
            title: 'No results found',
            message: 'Try a different name, user ID or room ID.',
          ),
        )
      else ...[
        if (_scope != 3)
          for (final u in users)
            NeonCard(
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
                  MockAvatar(name: u.name, size: 46, online: u.online),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            LevelChip(u.level),
                            const SizedBox(width: 6),
                            Text(
                              'ID: ${u.id}',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  FollowButton(key: ValueKey(u.id)),
                ],
              ),
            ),
        if (_scope == 0 || _scope == 3)
          for (final r in mockRooms.take(3)) RoomRow(room: r),
      ],
    ];
  }

  void _hosts(HostListKind kind) =>
      Navigator.pushNamed(context, AppRoutes.hostList, arguments: kind);

  Widget _cat(String label, IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconTile(
        width: 78,
        icon: icon,
        label: label,
        compact: true,
        onTap: onTap,
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';
import 'room_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _cat = 0;
  int _filter = 0;
  bool _grid = true;
  bool _claimed = false;

  static const _cats = [
    ('For You', Icons.local_fire_department),
    ('Live', Icons.videocam),
    ('Audio', Icons.mic),
    ('Gaming', Icons.sports_esports),
    ('Social', Icons.groups),
    ('Events', Icons.emoji_events),
    ('VIP', Icons.workspace_premium),
  ];

  static const _filters = ['Popular', 'Live', 'Audio', 'Gaming', 'Following'];

  List<MockRoom> get _rooms {
    switch (_filter) {
      case 1:
        return mockRooms
            .where((r) => r.kind == RoomKind.live || r.kind == RoomKind.pk)
            .toList();
      case 2:
        return mockRooms.where((r) => r.kind == RoomKind.audio).toList();
      case 3:
        return mockRooms.where((r) => r.kind == RoomKind.game).toList();
      case 4:
        return const [];
      default:
        return mockRooms;
    }
  }

  void _onCat(int i) {
    switch (_cats[i].$1) {
      case 'Social':
        Navigator.pushNamed(context, AppRoutes.family);
      case 'Events':
        Navigator.pushNamed(context, AppRoutes.events);
      case 'VIP':
        Navigator.pushNamed(context, AppRoutes.vip);
      default:
        setState(() {
          _cat = i;
          _filter = switch (i) {
            1 => 1,
            2 => 2,
            3 => 3,
            _ => 0,
          };
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rooms = _rooms;
    return RefreshIndicator(
      color: AppColors.gold,
      backgroundColor: AppColors.surfaceHigh,
      onRefresh: () => Future<void>.delayed(const Duration(milliseconds: 900)),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          const BrandHeader(),
          NeonTabs(
            labels: [for (final c in _cats) c.$1],
            icons: [for (final c in _cats) c.$2],
            selected: _cat,
            onChanged: _onCat,
            height: 36,
            fontSize: 13.5,
          ),
          const SizedBox(height: 8),
          _banner(context),
          const SizedBox(height: 12),
          SizedBox(
            height: 76,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                _quick('Live Room', Icons.videocam, AppRoutes.goLive),
                _quick('Audio Room', Icons.mic, AppRoutes.audioRoom),
                _quick(
                  'PK Battle',
                  Icons.flash_on,
                  AppRoutes.pk,
                  accent: AppColors.purple,
                ),
                _quick(
                  'Games',
                  Icons.sports_esports,
                  AppRoutes.games,
                  accent: AppColors.emerald,
                ),
                _quick(
                  'CP / Family',
                  Icons.favorite,
                  AppRoutes.family,
                  accent: AppColors.pink,
                ),
                _quick('Agency', Icons.business_center, AppRoutes.agency),
                _quick(
                  'Host Center',
                  Icons.workspace_premium,
                  AppRoutes.hostCenter,
                ),
                _quick(
                  'Wallet',
                  Icons.account_balance_wallet,
                  AppRoutes.wallet,
                ),
                _quick('Rankings', Icons.leaderboard, AppRoutes.rankings),
                _quick('Videos', Icons.play_circle, AppRoutes.videos),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _dailyReward(),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: NeonTabs(
                    labels: _filters,
                    selected: _filter,
                    onChanged: (i) => setState(() {
                      _filter = i;
                      _cat = i == 4 ? _cat : 0;
                    }),
                    height: 34,
                    fontSize: 13,
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      _toggle(
                        Icons.grid_view_rounded,
                        _grid,
                        () => setState(() => _grid = true),
                      ),
                      _toggle(
                        Icons.view_list_rounded,
                        !_grid,
                        () => setState(() => _grid = false),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (rooms.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: EmptyState(
                icon: Icons.person_add_alt_1_outlined,
                title: "You're not following anyone yet",
                message: 'Follow hosts to see their live rooms here.',
                compact: true,
              ),
            )
          else if (_grid)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.96,
                children: [for (final r in rooms) RoomCard(room: r)],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                children: [for (final r in rooms) RoomRow(room: r)],
              ),
            ),
          SectionTitle(
            'Top Hosts',
            actionLabel: 'View All',
            onAction: () => Navigator.pushNamed(context, AppRoutes.rankings),
          ),
          SizedBox(
            height: 108,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: 5,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                final h = mockHosts[i];
                return GestureDetector(
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.userProfile,
                    arguments: h.name,
                  ),
                  child: Column(
                    children: [
                      MockAvatar(
                        name: h.name,
                        size: 64,
                        online: h.online,
                        crown: true,
                        badge: LevelChip(h.level, gold: i > 0),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        h.name,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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

  Widget _toggle(IconData icon, bool on, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          gradient: on ? AppColors.emeraldGradient : null,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 18),
      ),
    );
  }

  Widget _quick(
    String label,
    IconData icon,
    String route, {
    Color accent = AppColors.gold,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconTile(
        width: 76,
        icon: icon,
        label: label,
        accent: accent,
        compact: true,
        iconColor: accent == AppColors.gold ? AppColors.gold : Colors.white,
        onTap: () => Navigator.pushNamed(context, route),
      ),
    );
  }

  Widget _banner(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: NeonCard(
        radius: 18,
        padding: const EdgeInsets.all(14),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F3A1C), Color(0xFF031008)],
        ),
        child: Row(
          children: [
            const MockAvatar(name: 'Angel Queen', size: 76, crown: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [
                  const BrandLogo(
                    size: 24,
                    showMark: false,
                    showTagline: false,
                  ),
                  const Text(
                    'Global Live Streaming Platform',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      _Mini(Icons.videocam, 'Live'),
                      _Mini(Icons.mic, 'Audio'),
                      _Mini(Icons.sports_esports, 'Gaming'),
                      _Mini(Icons.groups, 'Social'),
                      _Mini(Icons.monetization_on, 'Earn'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dailyReward() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: NeonCard(
        radius: 16,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        gradient: const LinearGradient(
          colors: [Color(0xFF123D1E), Color(0xFF04120A)],
        ),
        child: Row(
          children: [
            const Icon(Icons.redeem, color: AppColors.gold, size: 38),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GoldText('Daily Login Reward', size: 18, italic: true),
                  Text(
                    'Login Everyday & Get Free Coins',
                    style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
            _claimed
                ? const StatusChip('Claimed')
                : GoldButton(
                    label: 'Claim Now',
                    icon: Icons.card_giftcard,
                    expand: false,
                    height: 38,
                    fontSize: 13.5,
                    onPressed: () {
                      setState(() => _claimed = true);
                      showMock(context, 'Daily reward claimed (mock).');
                    },
                  ),
          ],
        ),
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.6),
            border: Border.all(color: AppColors.gold),
          ),
          child: Icon(icon, size: 16, color: AppColors.gold),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 9.5)),
      ],
    );
  }
}

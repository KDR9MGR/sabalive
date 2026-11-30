import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

/// Family & CP (couple) rooms.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  int _tab = 0;
  bool _joined = false;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: _tab == 0 ? 'Family Center' : 'CP Room',
      titleIcon: _tab == 0 ? Icons.family_restroom : Icons.favorite,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Family', 'CP Room'],
            expand: true,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13.5,
          ),
          const SizedBox(height: 6),
          Expanded(child: _tab == 0 ? _family() : _cp()),
        ],
      ),
    );
  }

  Widget _family() {
    return ListView(
      padding: kBodyPadding,
      children: [
        NeonCard(
          radius: 20,
          padding: const EdgeInsets.all(14),
          gradient: const LinearGradient(
            colors: [Color(0xFF3A1670), Color(0xFF0F3A1C)],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.purpleGradient,
                      border: Border.all(color: AppColors.gold, width: 2.5),
                    ),
                    child: const Icon(
                      Icons.groups,
                      color: AppColors.gold,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Clefgolive Family',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'Family ID: 100352',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        SizedBox(height: 4),
                        LevelChip(6, gold: true),
                      ],
                    ),
                  ),
                  _joined
                      ? const StatusChip('Joined')
                      : GreenButton(
                          label: 'Join',
                          expand: false,
                          height: 36,
                          fontSize: 13,
                          onPressed: () => setState(() => _joined = true),
                        ),
                ],
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Expanded(child: _Num('128', 'Members')),
                  Expanded(child: _Num('#6', 'Rank')),
                  Expanded(child: _Num('256K', 'Weekly Pts')),
                ],
              ),
            ],
          ),
        ),
        const SectionTitle(
          'Family Hub',
          padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
        ),
        Row(
          children: [
            Expanded(
              child: IconTile(
                icon: Icons.chat,
                label: 'Family Chat',
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.chat,
                  arguments: 'Clefgolive Group',
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: IconTile(
                icon: Icons.mic,
                label: 'Voice Room',
                onTap: () => Navigator.pushNamed(context, AppRoutes.audioRoom),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: IconTile(
                icon: Icons.task_alt,
                label: 'Tasks',
                onTap: () => Navigator.pushNamed(context, AppRoutes.dailyTasks),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: IconTile(
                icon: Icons.leaderboard,
                label: 'Ranking',
                onTap: () => Navigator.pushNamed(context, AppRoutes.rankings),
              ),
            ),
          ],
        ),
        SectionTitle(
          'Top Members',
          padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
          actionLabel: 'View all',
          onAction: () => Navigator.pushNamed(context, AppRoutes.familyMembers),
        ),
        for (final n in const ['Dream Girl', 'Star Boy', 'Angel Queen'])
          MenuRow(
            icon: Icons.person,
            title: n,
            subtitle: 'Weekly contribution 50.2M',
            onTap: () => Navigator.pushNamed(
              context,
              AppRoutes.userProfile,
              arguments: n,
            ),
          ),
        MenuRow(
          icon: Icons.add_circle_outline,
          title: 'Create your own family',
          subtitle: 'Pick a name, emblem and rules',
          onTap: () async {
            final name = await Navigator.pushNamed<String>(
              context,
              AppRoutes.createFamily,
            );
            if (name != null && mounted) {
              setState(() => _joined = true);
              showMock(context, '$name created.');
            }
          },
        ),
      ],
    );
  }

  Widget _cp() {
    return ListView(
      padding: kBodyPadding,
      children: [
        NeonCard(
          radius: 20,
          padding: const EdgeInsets.all(16),
          borderColor: AppColors.pink,
          gradient: const LinearGradient(
            colors: [Color(0xFF4A0F36), Color(0xFF14060F)],
          ),
          child: Column(
            children: [
              const Icon(Icons.favorite, color: AppColors.pink, size: 52),
              const GoldText('CP Room', size: 28, italic: true),
              const Text(
                'Couple Room • Together is Better',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  MockAvatar(name: 'Saba Queen', size: 60),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(Icons.favorite, color: AppColors.pink),
                  ),
                  MockAvatar(name: 'Raza King', size: 60),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: IconTile(
                icon: Icons.add_home,
                label: 'Create CP Room',
                accent: AppColors.pink,
                onTap: () => Navigator.pushNamed(context, AppRoutes.createCp),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: IconTile(
                icon: Icons.leaderboard,
                label: 'CP Ranking',
                accent: AppColors.pink,
                onTap: () => Navigator.pushNamed(context, AppRoutes.rankings),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: IconTile(
                icon: Icons.card_giftcard,
                label: 'CP Gifts',
                accent: AppColors.pink,
                onTap: () => Navigator.pushNamed(context, AppRoutes.giftStore),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: IconTile(
                icon: Icons.favorite_border,
                label: 'Couple Match',
                accent: AppColors.pink,
                onTap: () =>
                    Navigator.pushNamed(context, AppRoutes.coupleMatch),
              ),
            ),
          ],
        ),
        const SectionTitle(
          'Popular Couples',
          padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
        ),
        for (final c in const [
          ('Saba', 'Raza'),
          ('Ali', 'Anaya'),
          ('Hamza', 'Zoya'),
        ])
          NeonCard(
            margin: const EdgeInsets.only(bottom: 8),
            radius: 14,
            borderColor: AppColors.pink,
            padding: const EdgeInsets.all(10),
            onTap: () => Navigator.pushNamed(
              context,
              AppRoutes.liveRoom,
              arguments: c.$1,
            ),
            child: Row(
              children: [
                MockAvatar(name: c.$1, size: 42),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.favorite, color: AppColors.pink, size: 18),
                ),
                MockAvatar(name: c.$2, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${c.$1} & ${c.$2}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                MiniButton(
                  label: 'Join CP',
                  color: AppColors.pink,
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.liveRoom,
                    arguments: c.$1,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Num extends StatelessWidget {
  const _Num(this.v, this.l);

  final String v;
  final String l;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      GoldText(v, size: 18),
      Text(
        l,
        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
      ),
    ],
  );
}

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';

/// Leaderboards. Categories / periods are per the requirements; the score
/// formula, reset time and tie-breaker are pending client confirmation.
class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key});

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen> {
  static const _cats = [
    'Top Hosts',
    'Top Gifters',
    'Top Fans',
    'Couples',
    'Agencies',
  ];
  static const _periods = ['Daily', 'Weekly', 'Monthly', 'All-time'];
  int _cat = 0;
  int _period = 1;

  String _score(int rank) {
    final base = (9.8 - rank * 0.7) * (1 + _period * 1.8) * (1 + _cat * 0.15);
    return '${base.clamp(0.2, 999).toStringAsFixed(1)}M';
  }

  @override
  Widget build(BuildContext context) {
    final users = [...mockHosts, ...mockHosts.take(3)];
    return AppScaffold(
      title: 'Ranking',
      titleIcon: Icons.leaderboard,
      body: Column(
        children: [
          NeonTabs(
            labels: _cats,
            selected: _cat,
            onChanged: (i) => setState(() => _cat = i),
            height: 36,
            fontSize: 13,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: NeonTabs(
              labels: _periods,
              selected: _period,
              expand: true,
              padding: EdgeInsets.zero,
              height: 30,
              fontSize: 12.5,
              onChanged: (i) => setState(() => _period = i),
            ),
          ),
          Expanded(
            child: ListView(
              padding: kBodyPadding,
              children: [
                const SizedBox(height: 8),
                const MockNote(
                  'Score metric, reset time / time zone and tie-breaker are Pending Confirmation.',
                ),
                _podium(users),
                const SizedBox(height: 10),
                for (var i = 3; i < 10; i++)
                  NeonCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    radius: 14,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    onTap: () => Navigator.pushNamed(
                      context,
                      AppRoutes.userProfile,
                      arguments: users[i].name,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: AppColors.emeraldGradient,
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                        const SizedBox(width: 10),
                        MockAvatar(name: users[i].name, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                users[i].name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Row(
                                children: [
                                  const DiamondIcon(size: 14),
                                  const SizedBox(width: 3),
                                  Text(
                                    _score(i),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.cyan,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const FollowButton(),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _podium(List<MockUser> u) {
    Widget spot(int rank, double size, double lift) {
      final user = u[rank];
      final color = [
        AppColors.gold,
        const Color(0xFFC9D1D9),
        const Color(0xFFCD7F32),
      ][rank];
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(top: lift),
          child: Column(
            children: [
              MockAvatar(
                name: user.name,
                size: size,
                ringColor: color,
                ringWidth: 3,
                crown: rank == 0,
              ),
              const SizedBox(height: 6),
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                child: Text(
                  '${rank + 1}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                user.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              GoldText(_score(rank), size: 14),
            ],
          ),
        ),
      );
    }

    return NeonCard(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF3A1670), Color(0xFF0B0620)],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [spot(1, 60, 22), spot(0, 76, 0), spot(2, 58, 28)],
      ),
    );
  }
}

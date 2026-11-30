import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';
import 'game_screens.dart';

/// Gaming zone. Only the titles approved for release should be listed —
/// these are placeholder casual games (no real-money games).
class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key});

  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  int _tab = 0;
  bool _claimed = false;

  static const List<(String, IconData, String)> _games = [
    ('Ludo', Icons.casino, 'Board'),
    ('Carrom', Icons.radio_button_checked, 'Board'),
    ('Pool Ball', Icons.sports_baseball, 'Arcade'),
    ('Chess', Icons.extension, 'Board'),
    ('Domino', Icons.view_module, 'Board'),
    ('Quiz Battle', Icons.quiz, 'Quiz'),
    ('Snake Battle', Icons.gesture, 'Arcade'),
    ('Word Duel', Icons.spellcheck, 'Quiz'),
  ];

  @override
  Widget build(BuildContext context) {
    final list = _tab == 0
        ? _games
        : _games
              .where((g) => g.$3 == const ['', 'Board', 'Quiz', 'Arcade'][_tab])
              .toList();
    return AppScaffold(
      title: 'Gaming Zone',
      titleIcon: Icons.sports_esports,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            radius: 18,
            padding: const EdgeInsets.all(14),
            gradient: const LinearGradient(
              colors: [Color(0xFF0F3A1C), Color(0xFF1B0A3A)],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.sports_esports,
                  color: AppColors.gold,
                  size: 54,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GoldText('Gaming Zone', size: 24, italic: true),
                      Text(
                        'Play • Compete • Win Rewards',
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          NeonCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(
                  Icons.event_available,
                  color: AppColors.gold,
                  size: 30,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Daily Game Reward',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Play games daily & get free coins',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                _claimed
                    ? const StatusChip('Claimed')
                    : GoldButton(
                        label: 'Claim',
                        expand: false,
                        height: 36,
                        fontSize: 13,
                        onPressed: () {
                          setState(() => _claimed = true);
                          showMock(context, 'Game reward claimed (mock).');
                        },
                      ),
              ],
            ),
          ),
          const SectionTitle(
            'Hot Games',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 6),
          ),
          NeonTabs(
            labels: const ['All', 'Board', 'Quiz', 'Arcade'],
            selected: _tab,
            padding: EdgeInsets.zero,
            height: 32,
            fontSize: 12.5,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 8),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.72,
            children: [
              for (final g in list)
                NeonCard(
                  onTap: () => _lobby(g.$1, g.$2),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  radius: 14,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(g.$2, color: AppColors.gold, size: 34),
                      const SizedBox(height: 4),
                      Text(
                        g.$1,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      MiniButton(
                        label: 'Play',
                        height: 22,
                        fontSize: 10.5,
                        onPressed: () => _lobby(g.$1, g.$2),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SectionTitle(
            'Tournaments',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 6),
          ),
          NeonCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.emoji_events, color: AppColors.gold, size: 36),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gaming Tournaments',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Compete, win & get rewards',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                GreenButton(
                  label: 'Join',
                  expand: false,
                  height: 36,
                  fontSize: 13,
                  onPressed: () =>
                      _lobby('Weekly Ludo Cup', Icons.emoji_events),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'Top Gamers',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 6),
          ),
          SizedBox(
            height: 92,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final n in const [
                  'Angel Queen',
                  'Star Boy',
                  'Dream Girl',
                  'Ali Khan',
                  'Cute Rose',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: GestureDetector(
                      onTap: () => Navigator.pushNamed(
                        context,
                        AppRoutes.userProfile,
                        arguments: n,
                      ),
                      child: Column(
                        children: [
                          MockAvatar(name: n, size: 58),
                          const SizedBox(height: 6),
                          Text(
                            n,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Opens the lobby for a game (or the tournament when it is a cup).
  void _lobby(String name, IconData icon) {
    if (name.contains('Cup')) {
      Navigator.pushNamed(context, AppRoutes.tournament);
    } else {
      Navigator.pushNamed(
        context,
        AppRoutes.gameLobby,
        arguments: GameArgs(name, icon),
      );
    }
  }
}

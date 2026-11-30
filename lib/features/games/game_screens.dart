import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/share_sheet.dart';
import '../../core/widgets/tiles.dart';

/// Argument for [GameLobbyScreen].
class GameArgs {
  const GameArgs(this.name, this.icon);

  final String name;
  final IconData icon;
}

/// Argument for [GameResultScreen].
class GameResultArgs {
  const GameResultArgs(this.game, this.win, this.score);

  final GameArgs game;
  final bool win;
  final int score;
}

/// Game lobby → countdown → a tiny playable "tap race" → result. The real
/// game engines and rewards are not implemented (and need confirmation).
class GameLobbyScreen extends StatefulWidget {
  const GameLobbyScreen({super.key});

  @override
  State<GameLobbyScreen> createState() => _GameLobbyScreenState();
}

enum _Phase { lobby, countdown, play }

class _GameLobbyScreenState extends State<GameLobbyScreen> {
  _Phase _phase = _Phase.lobby;
  final _players = <String>['You', 'Star Boy'];
  bool _ready = false;
  int _count = 3;
  int _left = 10;
  int _score = 0;
  int _botScore = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() {
      _phase = _Phase.countdown;
      _count = 3;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_count > 1) {
        setState(() => _count--);
      } else {
        t.cancel();
        _play();
      }
    });
  }

  void _play() {
    setState(() {
      _phase = _Phase.play;
      _left = 10;
      _score = 0;
      _botScore = 0;
    });
    _timer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (!mounted) return;
      setState(() {
        _botScore += 2 + (t.tick % 3);
        if (t.tick % 2 == 0) _left--;
      });
      if (_left <= 0) {
        t.cancel();
        _finish();
      }
    });
  }

  void _finish() {
    final g =
        routeArgs<GameArgs>(context) ?? const GameArgs('Ludo', Icons.casino);
    Navigator.pushReplacementNamed(
      context,
      AppRoutes.gameResult,
      arguments: GameResultArgs(g, _score >= _botScore, _score),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g =
        routeArgs<GameArgs>(context) ?? const GameArgs('Ludo', Icons.casino);
    return AppScaffold(
      title: g.name,
      titleIcon: g.icon,
      body: switch (_phase) {
        _Phase.lobby => _lobby(g),
        _Phase.countdown => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Get ready',
                style: TextStyle(fontSize: 18, color: AppColors.textSecondary),
              ),
              GoldText('$_count', size: 120),
            ],
          ),
        ),
        _Phase.play => _playView(),
      },
    );
  }

  Widget _lobby(GameArgs g) {
    return ListView(
      padding: kBodyPadding,
      children: [
        NeonCard(
          radius: 20,
          padding: const EdgeInsets.all(16),
          gradient: const LinearGradient(
            colors: [Color(0xFF3A1670), Color(0xFF0F3A1C)],
          ),
          child: Column(
            children: [
              Icon(g.icon, color: AppColors.gold, size: 64),
              const SizedBox(height: 6),
              GoldText(g.name, size: 26),
              Text(
                'Lobby • ${_players.length} of 4 players',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SectionTitle(
          'Players',
          padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
        ),
        for (var i = 0; i < 4; i++)
          NeonCard(
            margin: const EdgeInsets.only(bottom: 8),
            radius: 14,
            padding: const EdgeInsets.all(10),
            child: i < _players.length
                ? Row(
                    children: [
                      MockAvatar(name: _players[i], size: 42),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _players[i],
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      StatusChip(
                        i == 0 ? (_ready ? 'Ready' : 'Not ready') : 'Ready',
                        color: i == 0 && !_ready
                            ? AppColors.gold
                            : AppColors.emeraldBright,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.textMuted,
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.person_add,
                          color: AppColors.textMuted,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Waiting for player…',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                      MiniButton(
                        label: 'Invite',
                        filled: false,
                        color: AppColors.gold,
                        onPressed: () async {
                          final p = await showFriendPicker(
                            context,
                            title: 'Invite to game',
                            actionLabel: 'Invite',
                            max: 4 - _players.length,
                          );
                          if (p != null && context.mounted) {
                            setState(() => _players.addAll(p));
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                      MiniButton(
                        label: 'Add bot',
                        filled: false,
                        color: AppColors.cyan,
                        onPressed: () => setState(
                          () => _players.add('Bot ${_players.length}'),
                        ),
                      ),
                    ],
                  ),
          ),
        const SizedBox(height: 6),
        SwitchRow(
          icon: Icons.check_circle,
          title: "I'm ready",
          value: _ready,
          onChanged: (v) => setState(() => _ready = v),
        ),
        const SizedBox(height: 8),
        GreenButton(
          label: 'Start Game',
          icon: Icons.play_arrow_rounded,
          onPressed: _ready && _players.length > 1 ? _start : null,
        ),
        if (!_ready || _players.length < 2)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Center(
              child: Text(
                'Mark yourself ready and have at least 2 players.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
            ),
          ),
      ],
    );
  }

  Widget _playView() {
    final total = (_score + _botScore).clamp(1, 1 << 30);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            'Tap as fast as you can!',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            'Time left: $_left s',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                'You $_score',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              const Spacer(),
              Text(
                'Star Boy $_botScore',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 6),
          NeonProgress(value: _score / total, height: 12),
          const Spacer(),
          GestureDetector(
            onTap: () => setState(() => _score++),
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.emeraldGradient,
                border: Border.all(color: AppColors.gold, width: 4),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.emeraldGlow.withValues(alpha: 0.6),
                    blurRadius: 30,
                  ),
                ],
              ),
              child: const Center(
                child: Text(
                  'TAP',
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

/// Game result: win / lose banner, ranking and reward claim.
class GameResultScreen extends StatefulWidget {
  const GameResultScreen({super.key});

  @override
  State<GameResultScreen> createState() => _GameResultScreenState();
}

class _GameResultScreenState extends State<GameResultScreen> {
  bool _claimed = false;

  @override
  Widget build(BuildContext context) {
    final r =
        routeArgs<GameResultArgs>(context) ??
        const GameResultArgs(GameArgs('Ludo', Icons.casino), true, 42);
    final win = r.win;
    return AppScaffold(
      title: 'Result',
      titleIcon: Icons.emoji_events,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            radius: 22,
            padding: const EdgeInsets.all(20),
            borderColor: win ? AppColors.gold : AppColors.textMuted,
            gradient: LinearGradient(
              colors: win
                  ? const [Color(0xFF3A3A0F), Color(0xFF0F3A1C)]
                  : const [Color(0xFF1C1C2A), Color(0xFF0A0A12)],
            ),
            child: Column(
              children: [
                Icon(
                  win ? Icons.emoji_events : Icons.sentiment_neutral,
                  color: win ? AppColors.gold : AppColors.textSecondary,
                  size: 76,
                ),
                const SizedBox(height: 6),
                GoldText(win ? 'You won!' : 'Good game!', size: 28),
                Text(
                  '${r.game.name} • score ${r.score}',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'Ranking',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          for (var i = 0; i < 2; i++)
            MenuRow(
              icon: i == 0 ? Icons.looks_one : Icons.looks_two,
              title: (win ? ['You', 'Star Boy'] : ['Star Boy', 'You'])[i],
              trailing: Text(
                '${[r.score + (win ? 0 : 6), r.score - (win ? 4 : 0)][i]} pts',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: AppColors.gold,
                ),
              ),
            ),
          const MockNote(
            'Rewards for games need server-validated rules before they are real.',
          ),
          NeonCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const CoinIcon(size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    win ? '+500 coins reward' : '+50 coins for playing',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                _claimed
                    ? const StatusChip('Claimed')
                    : MiniButton(
                        label: 'Claim',
                        onPressed: () {
                          setState(() => _claimed = true);
                          showMock(context, 'Reward claimed.');
                        },
                      ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GreenButton(
            label: 'Play Again',
            icon: Icons.replay,
            onPressed: () => Navigator.pushReplacementNamed(
              context,
              AppRoutes.gameLobby,
              arguments: r.game,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: GoldButton(
                  label: 'Share',
                  icon: Icons.share,
                  height: 44,
                  fontSize: 14,
                  onPressed: () =>
                      showShareSheet(context, title: 'Share result'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MiniButton(
                  label: 'Back to Games',
                  filled: false,
                  color: AppColors.gold,
                  height: 44,
                  fontSize: 14,
                  onPressed: () => Navigator.popUntil(
                    context,
                    (route) =>
                        route.settings.name == AppRoutes.games || route.isFirst,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tournament detail: overview, bracket, leaderboard and rules.
/// Brackets, prizes and tournament rules are Pending Confirmation.
class TournamentScreen extends StatefulWidget {
  const TournamentScreen({super.key});

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends State<TournamentScreen> {
  int _tab = 0;
  bool _joined = false;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Tournament',
      titleIcon: Icons.emoji_events,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Overview', 'Bracket', 'Leaders', 'Rules'],
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          Expanded(
            child: ListView(
              padding: kBodyPadding,
              children: [
                const SizedBox(height: 8),
                const MockNote(
                  'Brackets, prize pool and tournament rules are placeholders pending confirmation.',
                ),
                ...switch (_tab) {
                  0 => [
                    NeonCard(
                      radius: 20,
                      padding: const EdgeInsets.all(16),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF3A1670), Color(0xFF0F3A1C)],
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.emoji_events,
                            color: AppColors.gold,
                            size: 60,
                          ),
                          const GoldText('Weekly Ludo Cup', size: 24),
                          const Text(
                            'Compete • Win • Get rewards',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 10),
                          const Row(
                            children: [
                              Expanded(
                                child: StatTile(value: '64', label: 'Players'),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: StatTile(
                                  value: '—',
                                  label: 'Prize pool',
                                ),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: StatTile(
                                  value: '2d 4h',
                                  label: 'Starts in',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _joined
                        ? const NeonCard(
                            borderColor: AppColors.emerald,
                            child: Center(
                              child: Text(
                                'You are registered — good luck!',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          )
                        : GreenButton(
                            label: 'Join Tournament',
                            icon: Icons.how_to_reg,
                            onPressed: () {
                              setState(() => _joined = true);
                              showMock(
                                context,
                                'Registered for the tournament.',
                              );
                            },
                          ),
                  ],
                  1 => [
                    for (final round in const [
                      'Round of 16',
                      'Quarter-finals',
                      'Semi-finals',
                      'Final',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: NeonCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                round,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.gold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              for (
                                var i = 0;
                                i < (round == 'Final' ? 1 : 2);
                                i++
                              )
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    children: [
                                      MockAvatar(
                                        name: mockHosts[i].name,
                                        size: 28,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(mockHosts[i].name),
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        child: Text(
                                          'vs',
                                          style: TextStyle(
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                      MockAvatar(
                                        name: mockHosts[i + 2].name,
                                        size: 28,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(mockHosts[i + 2].name),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                  2 => [
                    for (var i = 0; i < 6; i++)
                      MenuRow(
                        icon: Icons.person,
                        title: '${i + 1}. ${mockHosts[i].name}',
                        subtitle: '${12 - i} wins',
                        trailing: Text(
                          '${(900 - i * 90)} pts',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: AppColors.gold,
                          ),
                        ),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.userProfile,
                          arguments: mockHosts[i].name,
                        ),
                      ),
                  ],
                  _ => [
                    for (final r in const [
                      'Single elimination, best of one per round.',
                      'Players must join before the start time.',
                      'Disconnection for more than 60 s forfeits the match.',
                      'Rewards are paid after results are verified.',
                    ])
                      MenuRow(icon: Icons.gavel, title: r),
                  ],
                },
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/neon.dart';

/// Opens the right room screen for a room kind.
void openRoom(BuildContext context, MockRoom r) {
  switch (r.kind) {
    case RoomKind.live:
      Navigator.pushNamed(context, AppRoutes.liveRoom, arguments: r.host);
    case RoomKind.pk:
      Navigator.pushNamed(context, AppRoutes.pk);
    case RoomKind.audio:
      Navigator.pushNamed(context, AppRoutes.audioRoom);
    case RoomKind.game:
      Navigator.pushNamed(context, AppRoutes.tournament);
  }
}

/// Thumbnail card for live / audio / PK / game rooms.
class RoomCard extends StatelessWidget {
  const RoomCard({super.key, required this.room, this.onTap});

  final MockRoom room;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = room;
    final (Color border, Widget badge) = switch (r.kind) {
      RoomKind.live => (AppColors.gold, const LiveBadge(small: true)),
      RoomKind.pk => (
        AppColors.purple,
        _tag('PK', Icons.flash_on, AppColors.purple),
      ),
      RoomKind.audio => (
        AppColors.cyan,
        _tag('AUDIO', Icons.mic, const Color(0xFF0E8C8C)),
      ),
      RoomKind.game => (
        AppColors.purple,
        _tag('GAME', Icons.sports_esports, AppColors.purple),
      ),
    };

    return GestureDetector(
      onTap: onTap ?? () => openRoom(context, r),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 1.4),
          boxShadow: [
            BoxShadow(color: border.withValues(alpha: 0.3), blurRadius: 10),
          ],
        ),
        child: MockPhoto(
          seed: r.host,
          radius: 14,
          iconAlpha: r.kind == RoomKind.live ? 0.18 : 0.1,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: badge,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Spacer(),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: ViewerBadge(count: r.viewers),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                if (r.kind == RoomKind.pk)
                  Center(
                    child: Column(
                      children: [
                        const Text(
                          'VS',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: AppColors.gold,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            gradient: AppColors.pkGradient,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            r.subtitle,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (r.kind == RoomKind.game)
                  Center(
                    child: Column(
                      children: [
                        const GoldTitleSmall(),
                        const SizedBox(height: 4),
                        MiniButton(
                          label: r.subtitle,
                          onPressed: () => openRoom(context, r),
                        ),
                      ],
                    ),
                  )
                else if (r.kind == RoomKind.audio)
                  const Center(
                    child: Icon(
                      Icons.graphic_eq,
                      color: AppColors.cyan,
                      size: 38,
                    ),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (r.kind == RoomKind.live)
                      MockAvatar(name: r.host, size: 24, ringWidth: 1.4),
                    if (r.kind == RoomKind.live) const SizedBox(width: 5),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  r.host,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (r.kind == RoomKind.live)
                                const Padding(
                                  padding: EdgeInsets.only(left: 3),
                                  child: Icon(
                                    Icons.verified,
                                    color: AppColors.blue,
                                    size: 13,
                                  ),
                                ),
                            ],
                          ),
                          if (r.kind == RoomKind.live)
                            Text(
                              'Lv.${r.level}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.gold,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          else if (r.kind == RoomKind.audio)
                            Text(
                              r.subtitle,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (r.kind == RoomKind.live)
                      const Icon(
                        Icons.card_giftcard,
                        color: AppColors.live,
                        size: 24,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _tag(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12),
          const SizedBox(width: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

class GoldTitleSmall extends StatelessWidget {
  const GoldTitleSmall({super.key});

  @override
  Widget build(BuildContext context) {
    return const Icon(Icons.emoji_events, color: AppColors.gold, size: 34);
  }
}

/// Compact list-mode row for a room.
class RoomRow extends StatelessWidget {
  const RoomRow({super.key, required this.room});

  final MockRoom room;

  @override
  Widget build(BuildContext context) {
    final r = room;
    final label = switch (r.kind) {
      RoomKind.live => 'LIVE',
      RoomKind.pk => 'PK BATTLE',
      RoomKind.audio => 'AUDIO ROOM',
      RoomKind.game => 'GAME',
    };
    return NeonCard(
      margin: const EdgeInsets.only(bottom: 8),
      radius: 14,
      onTap: () => openRoom(context, r),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          MockAvatar(name: r.host, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.host,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$label  •  ${r.viewers} watching',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (r.kind == RoomKind.live) const LiveBadge(),
          const Icon(Icons.chevron_right, color: AppColors.gold),
        ],
      ),
    );
  }
}

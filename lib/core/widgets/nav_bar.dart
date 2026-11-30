import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'tiles.dart';

/// Floating gold-edged bottom bar with a raised emerald "Go Live" button.
class MainNavBar extends StatelessWidget {
  const MainNavBar({
    super.key,
    required this.index,
    required this.onTap,
    required this.onGoLive,
    this.messageBadge,
  });

  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onGoLive;
  final String? messageBadge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: SizedBox(
        height: 78,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              height: 64,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0A1F10), Color(0xFF020804)],
                ),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppColors.gold, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.gold.withValues(alpha: 0.28),
                    blurRadius: 14,
                  ),
                ],
              ),
              child: Row(
                children: [
                  _item(0, Icons.home_rounded, Icons.home_outlined, 'Home'),
                  _item(1, Icons.explore, Icons.explore_outlined, 'Discover'),
                  const Expanded(child: SizedBox()),
                  _item(
                    3,
                    Icons.chat_bubble,
                    Icons.chat_bubble_outline,
                    'Messages',
                    badge: messageBadge,
                  ),
                  _item(4, Icons.person, Icons.person_outline, 'Profile'),
                ],
              ),
            ),
            Positioned(
              bottom: 2,
              child: GestureDetector(
                onTap: onGoLive,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.emeraldGradient,
                        border: Border.all(color: AppColors.gold, width: 2.4),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.emeraldGlow.withValues(alpha: 0.6),
                            blurRadius: 16,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: AppColors.goldLight,
                        size: 38,
                      ),
                    ),
                    const SizedBox(height: 1),
                    const Text(
                      'Go Live',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(
    int i,
    IconData active,
    IconData inactive,
    String label, {
    String? badge,
  }) {
    final on = index == i;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  on ? active : inactive,
                  color: on ? AppColors.gold : AppColors.goldMid,
                  size: 27,
                ),
                if (badge != null)
                  Positioned(top: -6, right: -14, child: CountBadge(badge)),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                color: on ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

const _palettes = <List<Color>>[
  [Color(0xFF2B6B3A), Color(0xFF0B2414)],
  [Color(0xFF6A2BB8), Color(0xFF1B0A3A)],
  [Color(0xFF9A5B12), Color(0xFF2A1A05)],
  [Color(0xFF1F5FA8), Color(0xFF081A33)],
  [Color(0xFFA8265E), Color(0xFF2E0A1C)],
  [Color(0xFF0F7A6B), Color(0xFF041F1B)],
];

List<Color> paletteFor(String seed) =>
    _palettes[seed.hashCode.abs() % _palettes.length];

/// Placeholder avatar: gradient disc with the person's initial, gold ring,
/// optional online dot and level badge. No real photos in the mock UI.
class MockAvatar extends StatelessWidget {
  const MockAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.ringColor = AppColors.gold,
    this.ringWidth = 2,
    this.online = false,
    this.badge,
    this.crown = false,
  });

  final String name;
  final double size;
  final Color ringColor;
  final double ringWidth;
  final bool online;
  final Widget? badge;
  final bool crown;

  @override
  Widget build(BuildContext context) {
    final p = paletteFor(name);
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: p,
              ),
              border: Border.all(color: ringColor, width: ringWidth),
              boxShadow: [
                BoxShadow(
                  color: ringColor.withValues(alpha: 0.35),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Text(
              initial,
              style: TextStyle(
                fontSize: size * 0.42,
                fontWeight: FontWeight.w800,
                color: Colors.white.withValues(alpha: 0.95),
              ),
            ),
          ),
          if (crown)
            Positioned(
              top: -size * 0.22,
              left: 0,
              right: 0,
              child: Icon(
                Icons.workspace_premium,
                size: size * 0.38,
                color: AppColors.gold,
              ),
            ),
          if (online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: size * 0.26,
                height: size * 0.26,
                decoration: BoxDecoration(
                  color: AppColors.emeraldBright,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black, width: 1.5),
                ),
              ),
            ),
          if (badge != null)
            Positioned(
              bottom: -size * 0.12,
              left: -size,
              right: -size,
              child: Center(child: badge),
            ),
        ],
      ),
    );
  }
}

/// Placeholder for photos / video thumbnails: tinted gradient + silhouette.
class MockPhoto extends StatelessWidget {
  const MockPhoto({
    super.key,
    required this.seed,
    this.radius = 14,
    this.child,
    this.icon = Icons.person,
    this.shade = true,
    this.iconAlpha = 0.16,
  });

  final String seed;
  final double radius;
  final Widget? child;
  final IconData icon;
  final bool shade;
  final double iconAlpha;

  @override
  Widget build(BuildContext context) {
    final p = paletteFor(seed);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: p,
              ),
            ),
          ),
          Align(
            alignment: const Alignment(0, 0.9),
            child: FractionallySizedBox(
              heightFactor: 0.85,
              child: FittedBox(
                child: Icon(
                  icon,
                  color: Colors.white.withValues(alpha: iconAlpha),
                ),
              ),
            ),
          ),
          if (shade)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xAA000000)],
                  stops: [0.5, 1],
                ),
              ),
            ),
          ?child,
        ],
      ),
    );
  }
}

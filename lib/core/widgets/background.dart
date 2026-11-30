import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Royal-black canvas with soft emerald glows and sweeping neon curves,
/// matching the reference screens' backdrop.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child, this.intensity = 1});

  final Widget child;

  /// 0 = plain black, 1 = standard glow, >1 = stronger glow (splash/login).
  final double intensity;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: AppColors.royalBlack),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(1.0, -1.0),
              radius: 1.15,
              colors: [
                AppColors.emerald.withValues(alpha: 0.30 * intensity),
                Colors.transparent,
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-1.0, 1.0),
              radius: 1.2,
              colors: [
                AppColors.emerald.withValues(alpha: 0.26 * intensity),
                Colors.transparent,
              ],
            ),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(painter: _CurvesPainter(intensity: intensity)),
        ),
        child,
      ],
    );
  }
}

class _CurvesPainter extends CustomPainter {
  _CurvesPainter({required this.intensity});

  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0) return;
    final w = size.width;
    final h = size.height;

    void curve(Path p, Color c, double width, double blur, double alpha) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = c.withValues(alpha: alpha * intensity.clamp(0, 1.6))
        ..maskFilter = ui.MaskFilter.blur(BlurStyle.normal, blur);
      canvas.drawPath(p, paint);
    }

    final top = Path()
      ..moveTo(w * 0.35, 0)
      ..cubicTo(w * 0.55, h * 0.06, w * 0.8, h * 0.02, w, h * 0.12);
    curve(top, AppColors.emeraldBright, 3, 6, 0.35);

    final bottom = Path()
      ..moveTo(0, h * 0.93)
      ..cubicTo(w * 0.3, h * 0.88, w * 0.6, h * 1.0, w, h * 0.92);
    curve(bottom, AppColors.emeraldBright, 3, 7, 0.40);

    final gold = Path()
      ..moveTo(0, h * 0.97)
      ..cubicTo(w * 0.35, h * 0.93, w * 0.7, h * 1.02, w, h * 0.96);
    curve(gold, AppColors.gold, 1.6, 3, 0.45);
  }

  @override
  bool shouldRepaint(covariant _CurvesPainter old) =>
      old.intensity != intensity;
}

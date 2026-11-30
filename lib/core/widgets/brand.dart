import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Text filled with the metallic-gold gradient.
class GoldText extends StatelessWidget {
  const GoldText(
    this.text, {
    super.key,
    this.size = 16,
    this.weight = FontWeight.w800,
    this.italic = false,
    this.align,
    this.letterSpacing,
    this.maxLines,
    this.shadow = false,
  });

  final String text;
  final double size;
  final FontWeight weight;
  final bool italic;
  final TextAlign? align;
  final double? letterSpacing;
  final int? maxLines;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => AppColors.goldGradient.createShader(r),
      child: Text(
        text,
        textAlign: align,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: TextStyle(
          color: Colors.white,
          fontSize: size,
          fontWeight: weight,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          letterSpacing: letterSpacing,
          shadows: shadow
              ? const [Shadow(color: Color(0x99000000), blurRadius: 6)]
              : null,
        ),
      ),
    );
  }
}

/// Clefgolive brand mark: crown over a play-button medallion with laurels.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MarkPainter()),
    );
  }
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final goldShader = AppColors.goldGradient.createShader(rect);

    final fill = Paint()..shader = goldShader;
    final glow = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

    // Crown
    final crown = Path()
      ..moveTo(w * 0.24, h * 0.36)
      ..lineTo(w * 0.15, h * 0.10)
      ..lineTo(w * 0.35, h * 0.23)
      ..lineTo(w * 0.50, h * 0.02)
      ..lineTo(w * 0.65, h * 0.23)
      ..lineTo(w * 0.85, h * 0.10)
      ..lineTo(w * 0.76, h * 0.36)
      ..close();
    canvas.drawPath(crown, glow);
    canvas.drawPath(crown, fill);
    final jewel = Paint()..color = AppColors.emeraldBright;
    canvas.drawCircle(Offset(w * 0.50, h * 0.22), w * 0.035, jewel);

    // Laurels
    final c = Offset(w / 2, h * 0.68);
    final laurel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.045
      ..shader = goldShader;
    final arcRect = Rect.fromCircle(center: c, radius: w * 0.40);
    canvas.drawArc(arcRect, math.pi * 0.62, math.pi * 0.70, false, laurel);
    canvas.drawArc(arcRect, math.pi * 1.68, math.pi * 0.70, false, laurel);

    // Medallion
    final r = w * 0.29;
    canvas.drawCircle(c, r, glow);
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0A0A0A));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.065
        ..shader = goldShader,
    );

    // Play triangle
    final tri = Path()
      ..moveTo(c.dx - r * 0.28, c.dy - r * 0.42)
      ..lineTo(c.dx + r * 0.50, c.dy)
      ..lineTo(c.dx - r * 0.28, c.dy + r * 0.42)
      ..close();
    canvas.drawPath(tri, fill);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Wordmark: gold italic "Clefgolive", optionally with the mark and tagline.
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.size = 28,
    this.showMark = true,
    this.showTagline = true,
    this.stacked = false,
  });

  /// Font size of the wordmark; mark and tagline scale from it.
  final double size;
  final bool showMark;
  final bool showTagline;

  /// Mark above the wordmark (splash/login) instead of beside it (headers).
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final word = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        GoldText(
          'Clefgolive',
          size: size,
          italic: true,
          weight: FontWeight.w900,
          shadow: true,
        ),
        if (showTagline)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              'Live  •  Connect  •  Earn',
              style: TextStyle(
                color: Colors.white,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w600,
                fontSize: math.max(8.5, size * 0.36),
                letterSpacing: 0.4,
              ),
            ),
          ),
      ],
    );

    if (!showMark) return word;
    final mark = BrandMark(size: stacked ? size * 2.4 : size * 1.55);
    return stacked
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              mark,
              SizedBox(height: size * 0.1),
              word,
            ],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              mark,
              SizedBox(width: size * 0.18),
              word,
            ],
          );
  }
}

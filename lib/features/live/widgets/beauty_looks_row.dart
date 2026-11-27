import 'package:flutter/material.dart' hide Text;

import '../../../core/i18n/text.dart';
import '../../../services/beauty_looks.dart';
import '../../../theme/app_colors.dart';

/// The "Looks" part of the host's Beauty panel (owner, 2026-11-27): a row of round chips (Original, then Natural, Glow, Rosy, Golden, Studio) and, once a look is
/// chosen, one Strength slider. It only reports what was tapped; the screen decides what the four sliders and the filter do with it.
class BeautyLooksRow extends StatelessWidget {
  const BeautyLooksRow({
    super.key,
    required this.selected,
    required this.strength,
    required this.onPick,
    required this.onStrength,
  });

  /// The chosen look, or null for Original (the four sliders only).
  final BeautyLook? selected;

  /// 0..1.
  final double strength;

  /// A chip was tapped (null = Original).
  final ValueChanged<BeautyLook?> onPick;
  final ValueChanged<double> onStrength;

  /// The colour of a chip's disc: a hint of what the look does, not a promise of a colour.
  static const _swatches = <String, List<Color>>{
    'natural': [Color(0xFFF4D9C6), Color(0xFFE2B598)],
    'glow': [Color(0xFFFFF0DE), Color(0xFFFFC9A0)],
    'rosy': [Color(0xFFFFC2CF), Color(0xFFF2799A)],
    'golden': [Color(0xFFFFDC8A), Color(0xFFF09A32)],
    'studio': [Color(0xFFEEF2F8), Color(0xFFB4C1D4)],
  };

  @override
  Widget build(BuildContext context) {
    final look = selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'Looks',
            style: TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        SizedBox(
          height: 82,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _Chip(
                key: const ValueKey('look-original'),
                label: 'Original',
                selected: look == null,
                onTap: () => onPick(null),
                child: Icon(Icons.block_rounded, size: 22, color: AppColors.textSecondary),
              ),
              for (final l in kBeautyLooks)
                _Chip(
                  key: ValueKey('look-${l.id}'),
                  label: l.label,
                  selected: look?.id == l.id,
                  onTap: () => onPick(l),
                  gradient: _swatches[l.id],
                ),
            ],
          ),
        ),
        if (look != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Row(
                    children: [
                      Text(
                        'Strength',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          '${(strength * 100).round()}%',
                          key: const ValueKey('look-strength-value'),
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Slider(
                  key: const ValueKey('look-strength'),
                  value: strength.clamp(0.0, 1.0).toDouble(),
                  onChanged: onStrength,
                  activeColor: AppColors.primaryBright,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.gradient,
    this.child,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final List<Color>? gradient;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: gradient == null
                    ? null
                    : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: gradient!),
                color: gradient == null ? AppColors.bgElevated : null,
                border: Border.all(
                  color: selected ? AppColors.primaryBright : AppColors.textMuted.withValues(alpha: 0.45),
                  width: selected ? 2.5 : 1,
                ),
              ),
              alignment: Alignment.center,
              child: child,
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 11,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

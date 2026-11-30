import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// Dark-green card with a glowing gold (or custom) border.
class NeonCard extends StatelessWidget {
  const NeonCard({
    super.key,
    this.child,
    this.padding = const EdgeInsets.all(12),
    this.margin,
    this.radius = 16,
    this.borderColor = AppColors.gold,
    this.borderWidth = 1.2,
    this.glow = true,
    this.gradient = AppColors.cardGradient,
    this.color,
    this.onTap,
    this.width,
    this.height,
    this.clip = false,
  });

  final Widget? child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final Color borderColor;
  final double borderWidth;
  final bool glow;
  final Gradient? gradient;
  final Color? color;
  final VoidCallback? onTap;
  final double? width;
  final double? height;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    Widget content = Padding(padding: padding, child: child);
    if (onTap != null) {
      content = Material(
        color: Colors.transparent,
        child: InkWell(borderRadius: br, onTap: onTap, child: content),
      );
    }
    if (clip) content = ClipRRect(borderRadius: br, child: content);
    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: color,
        gradient: color == null ? gradient : null,
        borderRadius: br,
        border: Border.all(
          color: borderColor.withValues(alpha: 0.9),
          width: borderWidth,
        ),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: borderColor.withValues(alpha: 0.22),
                  blurRadius: 10,
                ),
              ]
            : null,
      ),
      child: content,
    );
  }
}

/// Primary call-to-action: emerald gradient pill with gold outline.
class GreenButton extends StatelessWidget {
  const GreenButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailing,
    this.height = 50,
    this.fontSize = 17,
    this.expand = true,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailing;
  final double height;
  final double fontSize;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return _PillButton(
      gradient: AppColors.emeraldGradient,
      borderColor: AppColors.gold,
      glowColor: AppColors.emeraldGlow,
      foreground: Colors.white,
      label: label,
      onPressed: onPressed,
      icon: icon,
      trailing: trailing,
      height: height,
      fontSize: fontSize,
      expand: expand,
      loading: loading,
    );
  }
}

/// Premium call-to-action: metallic gold gradient with dark text.
class GoldButton extends StatelessWidget {
  const GoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailing,
    this.height = 50,
    this.fontSize = 17,
    this.expand = true,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailing;
  final double height;
  final double fontSize;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return _PillButton(
      gradient: AppColors.goldButtonGradient,
      borderColor: AppColors.goldLight,
      glowColor: AppColors.gold,
      foreground: const Color(0xFF1A1200),
      label: label,
      onPressed: onPressed,
      icon: icon,
      trailing: trailing,
      height: height,
      fontSize: fontSize,
      expand: expand,
      loading: loading,
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.gradient,
    required this.borderColor,
    required this.glowColor,
    required this.foreground,
    required this.label,
    required this.onPressed,
    required this.icon,
    required this.trailing,
    required this.height,
    required this.fontSize,
    required this.expand,
    required this.loading,
  });

  final Gradient gradient;
  final Color borderColor;
  final Color glowColor;
  final Color foreground;
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailing;
  final double height;
  final double fontSize;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final radius = BorderRadius.circular(height / 2);
    final button = Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: height * 0.45),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: radius,
          border: Border.all(color: borderColor, width: 1.4),
          boxShadow: [
            BoxShadow(color: glowColor.withValues(alpha: 0.35), blurRadius: 12),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? onPressed : null,
            child: Center(
              child: loading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: foreground,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, color: foreground, size: fontSize + 4),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: foreground,
                              fontSize: fontSize,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (trailing != null) ...[
                          const SizedBox(width: 8),
                          Icon(trailing, color: foreground, size: fontSize + 4),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Small outlined pill button (Follow, Join, Send, …).
class MiniButton extends StatelessWidget {
  const MiniButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.filled = true,
    this.color = AppColors.emerald,
    this.height = 28,
    this.fontSize = 12,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;
  final Color color;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(height / 2),
        onTap: onPressed,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: height * 0.45),
          decoration: BoxDecoration(
            color: filled ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(
              color: filled ? AppColors.gold.withValues(alpha: 0.9) : color,
              width: 1.1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: fontSize + 3, color: fg),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal pill tabs; the active tab is an emerald pill with a gold edge.
class NeonTabs extends StatelessWidget {
  const NeonTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.icons,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    this.height = 38,
    this.fontSize = 14,
    this.expand = false,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final List<IconData>? icons;
  final EdgeInsetsGeometry padding;
  final double height;
  final double fontSize;

  /// Share the width equally instead of scrolling.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i) {
      final active = i == selected;
      final child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: height,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: expand ? 8 : 14),
          decoration: BoxDecoration(
            gradient: active ? AppColors.emeraldGradient : null,
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(
              color: active ? AppColors.gold : Colors.transparent,
              width: 1.3,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: AppColors.emeraldGlow.withValues(alpha: 0.35),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icons != null) ...[
                Icon(
                  icons![i],
                  size: fontSize + 3,
                  color: active ? Colors.white : AppColors.gold,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? Colors.white : AppColors.textSecondary,
                    fontSize: fontSize,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      return child;
    }

    if (expand) {
      return Padding(
        padding: padding,
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                  child: tab(i),
                ),
              ),
          ],
        ),
      );
    }
    return SizedBox(
      height: height + 4,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: padding,
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) => Center(child: tab(i)),
      ),
    );
  }
}

/// Text field styled like the reference login/registration inputs.
class NeonTextField extends StatefulWidget {
  const NeonTextField({
    super.key,
    required this.hint,
    this.icon,
    this.controller,
    this.obscure = false,
    this.keyboardType,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
    this.maxLines = 1,
    this.maxLength,
    this.suffix,
    this.textInputAction,
    this.inputFormatters,
    this.enabled = true,
    this.textAlign = TextAlign.start,
  });

  final String hint;
  final IconData? icon;
  final TextEditingController? controller;
  final bool obscure;
  final TextInputType? keyboardType;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int maxLines;
  final int? maxLength;
  final Widget? suffix;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final bool enabled;
  final TextAlign textAlign;

  @override
  State<NeonTextField> createState() => _NeonTextFieldState();
}

class _NeonTextFieldState extends State<NeonTextField> {
  final _focus = FocusNode();
  late bool _hidden = widget.obscure;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null;
    final borderColor = hasError
        ? AppColors.live
        : _focus.hasFocus
        ? AppColors.gold
        : AppColors.gold.withValues(alpha: 0.35);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(widget.maxLines > 1 ? 16 : 28),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: _focus.hasFocus
                ? [
                    BoxShadow(
                      color: borderColor.withValues(alpha: 0.25),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
          child: TextField(
            focusNode: _focus,
            controller: widget.controller,
            obscureText: _hidden,
            enabled: widget.enabled,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            inputFormatters: widget.inputFormatters,
            maxLines: widget.obscure ? 1 : widget.maxLines,
            maxLength: widget.maxLength,
            textAlign: widget.textAlign,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            cursorColor: AppColors.gold,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              border: InputBorder.none,
              counterText: '',
              hintText: widget.hint,
              hintStyle: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 15,
              ),
              prefixIcon: widget.icon == null
                  ? null
                  : Icon(widget.icon, color: AppColors.gold, size: 20),
              suffixIcon: widget.obscure
                  ? IconButton(
                      icon: Icon(
                        _hidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    )
                  : widget.suffix,
              contentPadding: EdgeInsets.symmetric(
                horizontal: widget.icon == null ? 18 : 6,
                vertical: 14,
              ),
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 4),
            child: Text(
              widget.errorText!,
              style: const TextStyle(
                color: Color(0xFFFF6B6B),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

/// Toggle with the emerald/gold treatment.
class NeonSwitch extends StatelessWidget {
  const NeonSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: onChanged,
      activeThumbColor: AppColors.goldLight,
      activeTrackColor: AppColors.emerald,
      inactiveThumbColor: AppColors.textSecondary,
      inactiveTrackColor: Colors.black,
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.gold
            : AppColors.textMuted,
      ),
    );
  }
}

// ── Badges & chips ──────────────────────────────────────────────────────────

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.label = 'LIVE', this.small = false});

  final String label;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 5 : 7,
        vertical: small ? 1.5 : 2.5,
      ),
      decoration: BoxDecoration(
        gradient: AppColors.liveGradient,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.play_arrow_rounded, size: small ? 11 : 14),
          Text(
            label,
            style: TextStyle(
              fontSize: small ? 9 : 11,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class ViewerBadge extends StatelessWidget {
  const ViewerBadge({super.key, required this.count, this.icon});

  final String count;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon ?? Icons.remove_red_eye_outlined, size: 12),
          const SizedBox(width: 3),
          Text(
            count,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Purple diamond level chip ("Lv.78").
class LevelChip extends StatelessWidget {
  const LevelChip(this.level, {super.key, this.gold = false});

  final int level;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        gradient: gold
            ? AppColors.goldButtonGradient
            : const LinearGradient(
                colors: [Color(0xFF9C4DFF), Color(0xFF5B21C4)],
              ),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.diamond,
            size: 9,
            color: gold ? const Color(0xFF1A1200) : Colors.white,
          ),
          const SizedBox(width: 2),
          Text(
            'Lv.$level',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: gold ? const Color(0xFF1A1200) : Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class VipChip extends StatelessWidget {
  const VipChip({super.key, this.label = 'VIP'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        gradient: AppColors.goldButtonGradient,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.workspace_premium,
            size: 10,
            color: Color(0xFF1A1200),
          ),
          const SizedBox(width: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: Color(0xFF1A1200),
            ),
          ),
        ],
      ),
    );
  }
}

/// Status pill used for transaction / ticket / KYC states.
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.color});

  final String label;
  final Color? color;

  static Color colorFor(String s) {
    switch (s.toLowerCase()) {
      case 'success':
      case 'completed':
      case 'verified':
      case 'resolved':
      case 'claimed':
        return AppColors.emeraldBright;
      case 'pending':
      case 'in review':
      case 'processing':
        return AppColors.gold;
      case 'failed':
      case 'rejected':
        return AppColors.live;
      case 'refunded':
        return AppColors.cyan;
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = color ?? colorFor(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.8)),
      ),
      child: Text(
        label,
        style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Gold coin glyph.
class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.goldGradient,
        border: Border.all(color: AppColors.goldDeep, width: size * 0.07),
      ),
      child: Text(
        r'$',
        style: TextStyle(
          color: AppColors.goldDeep,
          fontWeight: FontWeight.w900,
          fontSize: size * 0.6,
          height: 1,
        ),
      ),
    );
  }
}

class DiamondIcon extends StatelessWidget {
  const DiamondIcon({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.diamond, size: size, color: AppColors.cyan);
  }
}

/// Slider with the emerald track and gold thumb.
class NeonSlider extends StatelessWidget {
  const NeonSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.divisions,
    this.label,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int? divisions;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: AppColors.emeraldBright,
        inactiveTrackColor: Colors.black,
        thumbColor: AppColors.gold,
        overlayColor: AppColors.gold.withValues(alpha: 0.2),
        trackHeight: 6,
        valueIndicatorColor: AppColors.emerald,
      ),
      child: Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: divisions,
        label: label,
        onChanged: onChanged,
      ),
    );
  }
}

/// Single-choice chips (visibility, quality, who-can-…).
class ChoiceChips extends StatelessWidget {
  const ChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<String> options;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < options.length; i++)
          GestureDetector(
            onTap: () => onChanged(i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                gradient: i == selected ? AppColors.emeraldGradient : null,
                color: i == selected
                    ? null
                    : Colors.black.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: i == selected
                      ? AppColors.gold
                      : AppColors.gold.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                options[i],
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

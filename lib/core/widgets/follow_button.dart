import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'neon.dart';

/// Follow / Following toggle (local state only in the mock UI).
class FollowButton extends StatefulWidget {
  const FollowButton({
    super.key,
    this.initial = false,
    this.small = false,
    this.iconOnly = false,
  });

  final bool initial;
  final bool small;

  /// Compact circular +/✓ button for tight layouts.
  final bool iconOnly;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  late bool _on = widget.initial;

  @override
  Widget build(BuildContext context) {
    if (widget.iconOnly) {
      return GestureDetector(
        onTap: () => setState(() => _on = !_on),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: _on ? null : AppColors.emeraldGradient,
            color: _on ? Colors.black : null,
            border: Border.all(
              color: _on ? AppColors.textSecondary : AppColors.gold,
            ),
          ),
          child: Icon(_on ? Icons.check : Icons.add, size: 16),
        ),
      );
    }
    return MiniButton(
      label: _on ? 'Following' : 'Follow',
      icon: _on ? Icons.check : Icons.add,
      filled: !_on,
      color: _on ? AppColors.textSecondary : AppColors.emerald,
      height: widget.small ? 24 : 28,
      fontSize: widget.small ? 11 : 12,
      onPressed: () => setState(() => _on = !_on),
    );
  }
}

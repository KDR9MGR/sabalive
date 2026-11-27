import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../../core/i18n/text.dart';
import '../../../services/ar_filters.dart';
import '../../../theme/app_colors.dart';

/// The "AR filters" tab of the host's Beauty sheet (owner, 2026-11-27: three filters in each of four rows). Tapping a chip puts that filter on the host's face, tapping it
/// again (or Clear) takes it off. A line under the title says what the face finder is doing (it asks the phone every second while the tab is open), so a host whose face is
/// out of view is told, and a filter that reacts to the face says what to do.
class ArFilterPicker extends StatefulWidget {
  const ArFilterPicker({
    super.key,
    required this.selected,
    required this.onPick,
    required this.statusLoader,
  });

  /// The id of the filter on the face, or null.
  final String? selected;

  /// A chip was tapped; null = take the filter off.
  final ValueChanged<String?> onPick;

  /// Asks the phone for the face finder's state.
  final Future<ArState> Function() statusLoader;

  @override
  State<ArFilterPicker> createState() => _ArFilterPickerState();
}

class _ArFilterPickerState extends State<ArFilterPicker> {
  ArState _state = ArState.off;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _poll();
    _timer = Timer.periodic(const Duration(milliseconds: 1200), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (widget.selected == null) {
      if (_state != ArState.off && mounted) {
        setState(() => _state = ArState.off);
      }
      return;
    }
    ArState s;
    try {
      s = await widget.statusLoader();
    } catch (_) {
      s = ArState.off;
    }
    if (mounted && s != _state) setState(() => _state = s);
  }

  @override
  void didUpdateWidget(ArFilterPicker old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
      if (widget.selected == null) _state = ArState.off;
      _poll();
    }
  }

  String? get _statusLine {
    final f = arFilterById(widget.selected);
    if (f == null) return null;
    switch (_state) {
      case ArState.failed:
        return 'Face filters are not available on this phone';
      case ArState.loading:
        return 'Loading the face finder…';
      case ArState.searching:
        return 'Show your face to the camera';
      case ArState.tracking:
        return f.hint;
      case ArState.off:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final line = _statusLine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: line == null
                  ? const SizedBox(height: 18)
                  : Text(
                      line,
                      key: const ValueKey('ar-status'),
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.w500,
                        fontSize: 12,
                        color: _state == ArState.failed
                            ? const Color(0xFFFF8A80)
                            : AppColors.textSecondary,
                      ),
                    ),
            ),
            if (widget.selected != null)
              GestureDetector(
                key: const ValueKey('ar-clear'),
                onTap: () => widget.onPick(null),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                  child: Text(
                    'Clear',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      color: AppColors.primaryBright,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (final category in ArCategory.values) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8, top: 6),
            child: Text(
              category.label,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final f in arFiltersIn(category))
                Expanded(
                  child: _Chip(
                    key: ValueKey('ar-${f.id}'),
                    filter: f,
                    selected: widget.selected == f.id,
                    onTap: () =>
                        widget.onPick(widget.selected == f.id ? null : f.id),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.filter,
    required this.selected,
    required this.onTap,
  });

  final ArFilter filter;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected
                    ? AppColors.primaryBright.withValues(alpha: 0.22)
                    : AppColors.bgElevated,
                border: Border.all(
                  color: selected
                      ? AppColors.primaryBright
                      : AppColors.textMuted.withValues(alpha: 0.45),
                  width: selected ? 2.5 : 1,
                ),
              ),
              child: Text(filter.emoji, style: const TextStyle(fontSize: 26)),
            ),
            const SizedBox(height: 5),
            Text(
              filter.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 11,
                height: 1.15,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

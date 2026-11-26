import 'package:flutter/widgets.dart';

/// Calls [onLocked] the moment the app becomes covered by an "Update required" screen (the server's minimum version, or Google Play's own update check).
///
/// Both screens only COVER the app: nothing underneath is torn down, so without this a live that was running when the lock landed kept playing its sound behind the cover and a host
/// kept broadcasting. Maintenance mode already ends the live (see `_MaintenanceOverlay` in app.dart); this does the same for the update locks. Ending a live that is not running does nothing.
class UpdateLockWatcher extends StatefulWidget {
  const UpdateLockWatcher({super.key, required this.listenable, required this.isLocked, required this.onLocked, required this.child});

  /// Tells when something may have changed (the controllers that decide the lock).
  final Listenable listenable;

  /// Is the app covered right now?
  final bool Function() isLocked;

  /// The app just became covered.
  final VoidCallback onLocked;
  final Widget child;

  @override
  State<UpdateLockWatcher> createState() => _UpdateLockWatcherState();
}

class _UpdateLockWatcherState extends State<UpdateLockWatcher> {
  bool _was = false;

  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_onChange);
    // already covered when this first builds (a lock that was known before the first frame)
    WidgetsBinding.instance.addPostFrameCallback((_) => _onChange());
  }

  @override
  void didUpdateWidget(UpdateLockWatcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listenable != widget.listenable) {
      oldWidget.listenable.removeListener(_onChange);
      widget.listenable.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    final locked = widget.isLocked();
    if (locked && !_was) widget.onLocked();
    _was = locked;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

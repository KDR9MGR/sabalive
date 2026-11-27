import 'beauty_looks.dart';

/// What the host's screen should do about Beauty after the AR filter changed.
enum AutoLookStep { none, apply, revert }

/// The automatic Natural look (owner, 2026-11-27: "auto Natural look"): picking an AR filter puts the Natural look on by itself, at a gentle strength, so the host looks good
/// without opening the Beauty tab; taking the filter off puts Beauty back the way it was.
///
/// It never overrides the host. It acts only when Beauty is off, no look is chosen, and the host has not used a Beauty control (the switch, a look, the strength or a slider)
/// in this live. The moment the host does, the look is theirs and this stays out of the way.
class AutoNaturalLook {
  /// Gentle: Natural is already the subtlest look.
  static const double strength = 0.5;

  static BeautyLook get look => beautyLookById('natural')!;

  bool _touched = false;
  bool _auto = false;

  /// True while the Natural look on the screen is the one this put there.
  bool get isAutoOn => _auto;

  /// Call when the AR filter changes from [previous] to [next] (null = none), with Beauty's state at that moment.
  AutoLookStep onArFilterChanged({
    required String? previous,
    required String? next,
    required bool beautyOn,
    required BeautyLook? chosenLook,
  }) {
    if (previous == null && next != null) {
      if (_touched || _auto || beautyOn || chosenLook != null) {
        return AutoLookStep.none;
      }
      _auto = true;
      return AutoLookStep.apply;
    }
    if (previous != null && next == null && _auto) {
      _auto = false;
      return AutoLookStep.revert;
    }
    return AutoLookStep.none;
  }

  /// The host used a Beauty control: from now on the look is theirs (and it stays on when the filter goes off).
  void hostTouchedBeauty() {
    _touched = true;
    _auto = false;
  }
}

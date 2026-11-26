import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// How far a bottom-anchored control must rise to sit just above the keyboard.
///
/// The control rests [restInset] above the bottom of the screen (by default the system bar,
/// [MediaQueryData.viewPadding], which does not change while the keyboard moves), and the keyboard's top edge
/// is [MediaQueryData.viewInsets] up from the bottom, so the distance is the difference. Never negative.
double keyboardLiftFor(MediaQueryData mq, {double? restInset}) =>
    math.max(0, mq.viewInsets.bottom - (restInset ?? mq.viewPadding.bottom));

/// Wraps a live screen's layout so the keyboard cannot move the stage (video, seats, top bar).
///
/// Everything below sees the SYSTEM bars as constant and no keyboard at all, so nothing is laid out again
/// when the keyboard opens (relaying out and resizing a live video surface on every keyboard frame is slow
/// and can crash some phones). The few parts that should rise, the chat and the input bar, are wrapped in
/// [KeyboardLift], which paints them higher without touching the layout.
class KeyboardStable extends StatelessWidget {
  const KeyboardStable({super.key, required this.child, this.restInset});

  final Widget child;

  /// How far above the bottom of the screen the lifted controls rest. Null = the system bar's height. A screen
  /// that leaves more room under its input bar (the watch screens count the system bar twice) passes that.
  final double? restInset;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return _LiftScope(
      lift: keyboardLiftFor(mq, restInset: restInset),
      open: mq.viewInsets.bottom > 0,
      child: MediaQuery(
        data: mq.copyWith(padding: mq.viewPadding, viewInsets: EdgeInsets.zero),
        child: child,
      ),
    );
  }
}

class _LiftScope extends InheritedWidget {
  const _LiftScope({required this.lift, required this.open, required super.child});

  final double lift;
  final bool open;

  @override
  bool updateShouldNotify(_LiftScope old) => old.lift != lift || old.open != open;
}

/// Whether the keyboard is up, for a widget inside a [KeyboardStable]. False outside one.
bool keyboardIsOpen(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_LiftScope>()?.open ?? false;

/// While the keyboard is up (someone is typing), fades [child] out and stops it taking touches, so that only the
/// input box is left over the live and the host is not covered. It stays in the layout, so nothing moves.
class KeyboardHide extends StatelessWidget {
  const KeyboardHide({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hidden = keyboardIsOpen(context);
    return IgnorePointer(
      ignoring: hidden,
      child: AnimatedOpacity(
        opacity: hidden ? 0 : 1,
        duration: const Duration(milliseconds: 160),
        child: child,
      ),
    );
  }
}

/// Paints [child] above the keyboard (inside a [KeyboardStable]) without moving anything else.
/// Touches follow the painted position, BUT Flutter only offers a touch to a child when it lands inside every ANCESTOR's own box first, so each box around a lifted
/// child must still cover the place it is painted at (the screen, or [KeyboardLiftedBottom] below): a short box pinned to the bottom of the screen leaves the lifted bar
/// outside it and the bar's buttons never get the tap (owner, 2026-11-20: on the host's screen the Send button did nothing while the keyboard was up).
/// Outside a [KeyboardStable] it does nothing.
class KeyboardLift extends StatelessWidget {
  const KeyboardLift({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lift = context.dependOnInheritedWidgetOfExactType<_LiftScope>()?.lift ?? 0;
    // always a Transform, even at zero: swapping the wrapper when the keyboard opens would rebuild the
    // text field under it and drop its focus
    return Transform.translate(offset: Offset(0, -lift), child: child);
  }
}

/// The bottom of a live screen: [chat] and a [rail] side by side, then the input [bar] under them, all pinned to the bottom of the screen and painted higher by the keyboard.
/// It fills the screen's height (the content is pushed to the bottom with `MainAxisAlignment.end`) and has no touchable surface of its own, so a touch anywhere else
/// still reaches what is behind it; what matters is that its box covers the place the lifted bar is painted at, or the bar cannot be tapped while the keyboard is up
/// (see [KeyboardLift]). Place it directly inside a [Stack].
class KeyboardLiftedBottom extends StatelessWidget {
  const KeyboardLiftedBottom({super.key, required this.chat, required this.rail, required this.bar, this.gap = 14});

  /// The chat list (give it its own [KeyboardLift]); an empty box when there is none.
  final Widget chat;

  /// The side rail to the right of the chat; it steps aside while the keyboard is up.
  final Widget rail;

  /// The input bar (give it its own [KeyboardLift]).
  final Widget bar;

  /// The space between the chat and the bar.
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // while someone types, only the input box stays over the picture
              Expanded(
                child: KeyboardHide(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [chat]),
                ),
              ),
              KeyboardHide(child: rail),
            ],
          ),
          SizedBox(height: gap),
          bar,
        ],
      ),
    );
  }
}

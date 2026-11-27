import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/features/live/widgets/beauty_looks_row.dart';
import 'package:sabalive/services/beauty_looks.dart';

/// The Looks row of the host's Beauty panel (owner, 2026-11-27): six chips and one Strength slider that only shows once a look is chosen.
void main() {
  Future<void> show(
    WidgetTester tester, {
    BeautyLook? selected,
    double strength = 0.6,
    ValueChanged<BeautyLook?>? onPick,
    ValueChanged<double>? onStrength,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: BeautyLooksRow(
              selected: selected,
              strength: strength,
              onPick: onPick ?? (_) {},
              onStrength: onStrength ?? (_) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows Original and the five looks by name', (tester) async {
    await show(tester);
    for (final name in ['Original', 'Natural', 'Glow', 'Rosy', 'Golden', 'Studio']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('Looks'), findsOneWidget);
  });

  testWidgets('with no look chosen there is no Strength slider', (tester) async {
    await show(tester);
    expect(find.byKey(const ValueKey('look-strength')), findsNothing);
    expect(find.text('Strength'), findsNothing);
  });

  testWidgets('tapping a chip reports that look, and Original reports null', (tester) async {
    final picked = <BeautyLook?>[];
    await show(tester, selected: beautyLookById('glow'), onPick: picked.add);
    await tester.tap(find.byKey(const ValueKey('look-rosy')));
    await tester.tap(find.byKey(const ValueKey('look-original')));
    await tester.tap(find.byKey(const ValueKey('look-studio')));
    expect([for (final l in picked) l?.id], ['rosy', null, 'studio']);
  });

  testWidgets('a chosen look shows the Strength slider with its percentage', (tester) async {
    await show(tester, selected: beautyLookById('golden'), strength: 0.6);
    expect(find.text('Strength'), findsOneWidget);
    expect(find.byKey(const ValueKey('look-strength')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('look-strength-value')), matching: find.text('60%')), findsOneWidget);
  });

  testWidgets('moving the slider reports the new strength', (tester) async {
    final strengths = <double>[];
    await show(tester, selected: beautyLookById('natural'), strength: 0.5, onStrength: strengths.add);
    final slider = find.byKey(const ValueKey('look-strength'));
    final box = tester.getRect(slider);
    await tester.tapAt(Offset(box.right - 8, box.center.dy)); // near the right end
    expect(strengths, isNotEmpty);
    expect(strengths.last, greaterThan(0.85));
  });

  testWidgets('a strength outside 0..1 does not break the slider', (tester) async {
    await show(tester, selected: beautyLookById('studio'), strength: 7);
    expect(tester.takeException(), isNull);
    expect(tester.widget<Slider>(find.byKey(const ValueKey('look-strength'))).value, 1.0);
  });

  testWidgets('fits a narrow phone without overflowing', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await show(tester, selected: beautyLookById('rosy'));
    expect(tester.takeException(), isNull);
  });
}

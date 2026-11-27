import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/features/live/widgets/ar_filter_picker.dart';
import 'package:sabalive/services/ar_filters.dart';

/// The "AR filters" tab of the host's Beauty sheet (owner, 2026-11-27): four rows of three chips, a status line and a Clear button.
void main() {
  Future<void> show(
    WidgetTester tester, {
    String? selected,
    ValueChanged<String?>? onPick,
    Future<ArState> Function()? status,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ArFilterPicker(selected: selected, onPick: onPick ?? (_) {}, statusLoader: status ?? () async => ArState.off),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows the four rows and all twelve filters by name', (tester) async {
    await show(tester);
    for (final c in ArCategory.values) {
      expect(find.text(c.label), findsOneWidget, reason: c.name);
    }
    for (final f in kArFilters) {
      expect(find.byKey(ValueKey('ar-${f.id}')), findsOneWidget, reason: f.id);
      expect(find.text(f.label), findsOneWidget, reason: f.label);
    }
  });

  testWidgets('tapping a chip picks that filter', (tester) async {
    final picked = <String?>[];
    await show(tester, onPick: picked.add);
    await tester.tap(find.byKey(const ValueKey('ar-halo')));
    await tester.tap(find.byKey(const ValueKey('ar-crown_3d')));
    expect(picked, ['halo', 'crown_3d']);
  });

  testWidgets('tapping the chosen chip again, or Clear, takes the filter off', (tester) async {
    final picked = <String?>[];
    await show(tester, selected: 'halo', onPick: picked.add);
    await tester.tap(find.byKey(const ValueKey('ar-halo')));
    await tester.tap(find.byKey(const ValueKey('ar-clear')));
    expect(picked, [null, null]);
  });

  testWidgets('there is no Clear button and no status line with nothing chosen', (tester) async {
    await show(tester);
    expect(find.byKey(const ValueKey('ar-clear')), findsNothing);
    expect(find.byKey(const ValueKey('ar-status')), findsNothing);
  });

  testWidgets('the status line follows what the phone says', (tester) async {
    var state = ArState.loading;
    await show(tester, selected: 'heart_eyes', status: () async => state);
    await tester.pump();
    expect(find.text('Loading the face finder…'), findsOneWidget);
    state = ArState.searching;
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.text('Show your face to the camera'), findsOneWidget);
    state = ArState.tracking;
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.text('Smile to make hearts'), findsOneWidget, reason: 'a filter that reacts to the face says what to do');
    state = ArState.failed;
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.text('Face filters are not available on this phone'), findsOneWidget);
  });

  testWidgets('a filter with no hint says nothing while it tracks', (tester) async {
    await show(tester, selected: 'halo', status: () async => ArState.tracking);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('ar-status')), findsNothing);
  });

  testWidgets('a status call that throws is treated as off and does not break the tab', (tester) async {
    await show(tester, selected: 'halo', status: () async => throw StateError('boom'));
    await tester.pump(const Duration(milliseconds: 1300));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('ar-status')), findsNothing);
  });

  testWidgets('the poll stops when the tab goes away', (tester) async {
    var calls = 0;
    await show(tester, selected: 'halo', status: () async {
      calls++;
      return ArState.tracking;
    });
    await tester.pump(const Duration(milliseconds: 1300));
    final before = calls;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    expect(calls, before);
  });

  testWidgets('fits a narrow phone without overflowing', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await show(tester, selected: 'glasses_3d', status: () async => ArState.searching);
    expect(tester.takeException(), isNull);
  });
}

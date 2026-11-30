import 'package:flutter_test/flutter_test.dart';

import 'package:elf/app.dart';

void main() {
  testWidgets('App boots to the Clefgolive splash screen', (tester) async {
    await tester.pumpWidget(const ClefgoliveApp());
    await tester.pump();

    expect(find.text('Clefgolive'), findsWidgets);
    expect(find.textContaining('Loading'), findsOneWidget);

    // Let the splash timer finish so no timers are left pending.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });
}

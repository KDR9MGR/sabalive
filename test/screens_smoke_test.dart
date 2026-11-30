import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:elf/app.dart';
import 'package:elf/core/routes.dart';
import 'package:elf/core/theme/app_theme.dart';

/// Renders every screen at small / typical / large phone sizes and fails on
/// any framework exception (layout overflow, null errors, etc.).
///
/// Flutter's default test font (Ahem) has much wider glyphs than the real
/// Roboto used on Android, which makes overflow checks meaningless — so the
/// real Roboto files from the Flutter SDK are loaded first.
Future<void> _loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? r'C:\flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  var any = false;
  for (final f in [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-black.ttf',
    'roboto-italic.ttf',
    'roboto-bolditalic.ttf',
  ]) {
    final file = File('$dir/$f');
    if (file.existsSync()) {
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
      any = true;
    }
  }
  if (any) await loader.load();
}

void main() {
  setUpAll(_loadRoboto);

  const sizes = <String, Size>{
    'small 360x640': Size(360, 640),
    'typical 390x844': Size(390, 844),
    'large 412x915': Size(412, 915),
  };

  // Routes that need arguments to show their main state.
  final args = <String, Object?>{
    AppRoutes.liveRoom: 'Angel Queen',
    AppRoutes.chat: 'Saba Queen',
    AppRoutes.userProfile: 'Zara Khan',
  };

  final routes = appRoutes.keys.where((r) => r != AppRoutes.splash).toList();

  ThemeData theme() {
    final t = buildAppTheme();
    return t.copyWith(
      textTheme: t.textTheme.apply(fontFamily: 'Roboto'),
      primaryTextTheme: t.primaryTextTheme.apply(fontFamily: 'Roboto'),
    );
  }

  for (final entry in sizes.entries) {
    for (final route in routes) {
      testWidgets('${entry.key}: $route renders without errors', (
        tester,
      ) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: theme(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pushNamed(
                      context,
                      route,
                      arguments: args[route],
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
            onGenerateRoute: (s) {
              final b = appRoutes[s.name];
              return b == null
                  ? null
                  : MaterialPageRoute<void>(builder: b, settings: s);
            },
          ),
        );
        final problems = <String>[];
        final oldHandler = FlutterError.onError;
        FlutterError.onError = (d) {
          final msg = d.exceptionAsString();
          final amount = RegExp(
            r'overflowed by ([\d.]+) pixels on the (\w+)',
          ).firstMatch(msg);
          final info = d.toDiagnosticsNode().toStringDeep();
          final loc = RegExp(r'lib/([\w/]+\.dart:\d+)').firstMatch(info);
          final what = amount == null
              ? msg.split('\n').first
              : '${amount.group(1)}px ${amount.group(2)}';
          problems.add('$what @ ${loc?.group(1) ?? '?'}');
        };
        addTearDown(() => FlutterError.onError = oldHandler);

        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        tester.takeException();
        FlutterError.onError = oldHandler;

        expect(
          problems.toSet().toList(),
          isEmpty,
          reason: '$route @ ${entry.key}',
        );

        // Tear down so periodic timers are cancelled before the test ends.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}

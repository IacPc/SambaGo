// Section 4.4.3's "Clear cache", which the spec places in settings.
//
// There is no settings screen until M5, so it is on the home screen's
// overflow menu. The test asserts it is reachable from there, because a cache
// with a 500 MB cap and no way to empty it is the actual gap.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/features/playback/application/playback_providers.dart';
import 'package:samba_go/features/servers/ui/servers_screen.dart';

import '../../ui/harness.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('clear_cache');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  void write(String name, int size) => File('${root.path}/$name')
    ..createSync(recursive: true)
    ..writeAsBytesSync(List.filled(size, 0x41));

  Future<void> openHome(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) async {
    await pumpApp(
      tester,
      const ServersScreen(),
      locale: locale,
      overrides: [
        mediaCacheProvider.overrideWith(
          (ref) async => MediaCache(directory: root),
        ),
      ],
    );
    await tester.pumpAndSettle();
  }

  testWidgets('is on the home screen, under the overflow menu', (tester) async {
    await openHome(tester);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('Clear cache'), findsOneWidget);
  });

  testWidgets('empties the cache and says how much it freed', (tester) async {
    write('a.jpg', 300 * 1024);
    write('b.mp4', 700 * 1024);

    await openHome(tester);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    // Under `runAsync`, because the clear is real file I/O. A widget test
    // runs in a fake-async zone, where the continuation after the first
    // `await file.delete()` never resumes -- the first file would vanish and
    // the rest would silently stay, which is what this test saw before.
    await tester.runAsync(() async {
      await tester.tap(find.text('Clear cache'));
      for (var i = 0; i < 100 && root.listSync().isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    await tester.pumpAndSettle();

    expect(root.listSync(), isEmpty);
    expect(find.textContaining('Freed'), findsOneWidget);
    // 1,024,000 bytes, in the binary units and the grouped thousands the
    // rest of the app uses for a size.
    expect(find.text('Freed 1,000 KiB'), findsOneWidget);
  });

  testWidgets('acknowledges a tap even when nothing was cached', (
    tester,
  ) async {
    // Otherwise the menu item looks dead, and the user taps it again.
    await openHome(tester);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear cache'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Freed'), findsOneWidget);
  });

  testWidgets('is translated', (tester) async {
    await openHome(tester, locale: const Locale('it'));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('Svuota la cache'), findsOneWidget);
  });
}

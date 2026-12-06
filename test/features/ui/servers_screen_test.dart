// Section 10.4 asks for a widget test per key screen state, and section 8
// requires loading, empty and error states on every screen. Those three plus
// the populated list are what this covers.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/servers/ui/servers_screen.dart';
import 'package:samba_go/features/shared/ui/state_views.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:samba_go/l10n/generated/app_localizations_it.dart';

import 'harness.dart';

void main() {
  final en = AppL10nEn();

  testWidgets('shows a skeleton while the servers load', (tester) async {
    final repo = FakeServerRepository()..delay = const Duration(seconds: 5);
    await pumpApp(tester, const ServersScreen(), repository: repo);

    expect(find.byType(ListSkeleton), findsOne);
    expect(find.text(en.serversEmpty), findsNothing);

    // Let the delayed stream settle so the test does not end with a pending
    // timer, which would be reported as a leak.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('offers to add one when there are no servers', (tester) async {
    await pumpApp(tester, const ServersScreen());
    await tester.pumpAndSettle();

    expect(find.text(en.serversEmpty), findsOne);
    expect(find.text(en.serversEmptyAction), findsOne);
    expect(find.widgetWithText(FilledButton, en.serversAdd), findsOne);
  });

  testWidgets('reports a failure to read the saved servers', (tester) async {
    final repo = FakeServerRepository()..loadError = StateError('db gone');
    await pumpApp(tester, const ServersScreen(), repository: repo);
    await tester.pumpAndSettle();

    expect(find.text(en.serversLoadFailed), findsOne);
    expect(find.text(en.actionRetry), findsOne);
  });

  testWidgets('lists saved servers with their address and account', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ServersScreen(),
      profiles: [
        aProfile(id: 'a'),
        aProfile(
          id: 'b',
          displayName: 'Backup',
          host: '192.168.1.9',
          port: 1445,
          sortOrder: 1,
        ),
      ],
    );
    await tester.pumpAndSettle();

    expect(find.text('Media NAS'), findsOne);
    expect(find.text('Backup'), findsOne);
    expect(find.text('nas.local · alice'), findsOne);
    // A non-default port is shown, because it is part of the address the user
    // has to recognise; 445 is not, because every server has it.
    expect(find.textContaining('192.168.1.9:1445'), findsOne);
  });

  testWidgets('marks a guest profile as guest rather than blank', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ServersScreen(),
      profiles: [aProfile(useGuest: true, username: null)],
    );
    await tester.pumpAndSettle();
    expect(find.textContaining(en.serverGuestBadge), findsOne);
  });

  testWidgets('shows servers in the user order, not insertion order', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ServersScreen(),
      profiles: [
        aProfile(id: 'z', displayName: 'Third', sortOrder: 2),
        aProfile(id: 'a', displayName: 'First'),
        aProfile(id: 'm', displayName: 'Second', sortOrder: 1),
      ],
    );
    await tester.pumpAndSettle();

    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((t) => (t.title! as Text).data)
        .toList();
    expect(titles, ['First', 'Second', 'Third']);
  });

  group('deleting', () {
    testWidgets('asks first, and does nothing when cancelled', (tester) async {
      final repo = await pumpApp(
        tester,
        const ServersScreen(),
        profiles: [aProfile()],
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Media NAS'));
      await tester.pumpAndSettle();
      expect(find.text(en.serverDeleteTitle('Media NAS')), findsOne);
      // The body has to say what is and is not destroyed: a user cannot be
      // expected to guess that the files are safe.
      expect(find.text(en.serverDeleteBody), findsOne);

      await tester.tap(find.text(en.actionCancel));
      await tester.pumpAndSettle();
      expect(await repo.loadAll(), hasLength(1));
    });

    testWidgets('removes the server and its password when confirmed', (
      tester,
    ) async {
      final repo = FakeServerRepository(profiles: [aProfile()]);
      repo.passwords['p1'] = 'hunter2';
      await pumpApp(tester, const ServersScreen(), repository: repo);
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Media NAS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.actionDelete));
      await tester.pumpAndSettle();

      expect(await repo.loadAll(), isEmpty);
      expect(repo.passwords, isEmpty, reason: 'no orphaned credential');
      expect(find.text(en.serverDeleted('Media NAS')), findsOne);
    });
  });

  testWidgets('renders in Italian when the locale is Italian', (tester) async {
    // i18n is a requirement, not a nicety: section 8 wants every string in
    // ARB. A screen that still says "No servers yet" in Italian is a bug the
    // English tests cannot see.
    await pumpApp(tester, const ServersScreen(), locale: const Locale('it'));
    await tester.pumpAndSettle();
    expect(find.text(AppL10nIt().serversEmpty), findsOne);
    expect(find.text(en.serversEmpty), findsNothing);
  });

  testWidgets('stays usable at 200% text scale', (tester) async {
    // Section 8 requires text scaling to 200%. The empty state is the one
    // most likely to overflow, because it stacks an icon, two paragraphs and
    // a button vertically.
    await tester.binding.setSurfaceSize(const Size(400, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester, const ServersScreen());
    await tester.pumpAndSettle();

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(en.serversEmpty), findsOne);
  });
}

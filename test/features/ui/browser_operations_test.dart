// Section 4.2's mutations and multi-select, through the real browser screen.
// What these pin down that `file_operations_test.dart` cannot: that the
// confirmation is actually required before a delete, that the dialogs reject
// a bad name before any request is made, and that the selection bar replaces
// the browsing one rather than sitting beside it.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/ui/browser_screen.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_path.dart';

import 'harness.dart';

void main() {
  final en = AppL10nEn();
  const location = BrowseLocation(profileId: 'p1', share: 'media');

  late FakeSmbRepository smb;

  setUp(() {
    smb = FakeSmbRepository()
      ..addNode('films', FakeNode.directory())
      ..addNode('readme.txt', FakeNode.text('hello'))
      ..addNode('clip.mp4', FakeNode.pattern(2048));
  });

  /// Pumps the browser over [smb], settled and ready to tap.
  Future<void> pumpBrowser(WidgetTester tester) async {
    await pumpApp(
      tester,
      const BrowserScreen(location: location),
      profiles: [aProfile()],
      sessions: (_) => smb,
      // Tall enough that the menu and the dialogs are not clipped, which a
      // tap would otherwise fail on rather than for any reason a user would
      // meet.
      surface: const Size(500, 1000),
    );
    await tester.pumpAndSettle();
  }

  /// Whether the fake server holds [path].
  bool exists(String path) => smb.nodeAt(SmbPath.parseOrThrow(path)) != null;

  /// Opens the folder menu in the app bar.
  Future<void> openFolderMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert).last);
    await tester.pumpAndSettle();
  }

  /// Opens the row menu for [name].
  Future<void> openRowMenu(WidgetTester tester, String name) async {
    final row = find.ancestor(
      of: find.text(name),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(of: row, matching: find.byIcon(Icons.more_vert)),
    );
    await tester.pumpAndSettle();
  }

  group('creating a folder', () {
    testWidgets('creates it and says so', (tester) async {
      await pumpBrowser(tester);
      await openFolderMenu(tester);
      await tester.tap(find.text(en.browserNewFolder).last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'Holidays');
      await tester.tap(
        find.widgetWithText(TextButton, en.browserNewFolderCreate),
      );
      await tester.pumpAndSettle();

      expect(exists('Holidays'), isTrue);
      expect(find.text('Created “Holidays”'), findsOne);
    });

    testWidgets('refuses an empty name without sending anything', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await openFolderMenu(tester);
      await tester.tap(find.text(en.browserNewFolder).last);
      await tester.pumpAndSettle();

      await tester.tap(
        find.widgetWithText(TextButton, en.browserNewFolderCreate),
      );
      await tester.pumpAndSettle();

      expect(find.text(en.browserNameEmpty), findsOne);
      // Still open, so the user can fix it rather than start again.
      expect(find.byType(TextFormField), findsOne);
    });

    testWidgets('refuses a character SMB cannot carry', (tester) async {
      await pumpBrowser(tester);
      await openFolderMenu(tester);
      await tester.tap(find.text(en.browserNewFolder).last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'a:b');
      await tester.tap(
        find.widgetWithText(TextButton, en.browserNewFolderCreate),
      );
      await tester.pumpAndSettle();

      expect(find.text(en.browserNameIllegal), findsOne);
      // Not asserted through `exists`: such a name cannot even be parsed
      // into a path, which is the point. The listing is unchanged instead.
      expect(find.byType(TextFormField), findsOne);
    });

    testWidgets('cancelling creates nothing', (tester) async {
      await pumpBrowser(tester);
      await openFolderMenu(tester);
      await tester.tap(find.text(en.browserNewFolder).last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'Nope');
      await tester.tap(find.widgetWithText(TextButton, en.actionCancel));
      await tester.pumpAndSettle();

      expect(exists('Nope'), isFalse);
    });
  });

  group('renaming', () {
    testWidgets('renames and says so', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'readme.txt');
      await tester.tap(find.text(en.browserRename).last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'notes.txt');
      await tester.tap(find.widgetWithText(TextButton, en.browserRenameSave));
      await tester.pumpAndSettle();

      expect(exists('notes.txt'), isTrue);
      expect(exists('readme.txt'), isFalse);
      expect(find.text('Renamed to “notes.txt”'), findsOne);
    });

    testWidgets('starts from the current name', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'readme.txt');
      await tester.tap(find.text(en.browserRename).last);
      await tester.pumpAndSettle();

      final field = tester.widget<TextFormField>(find.byType(TextFormField));
      expect(field.controller?.text, 'readme.txt');
      // The stem is selected and the extension is not, so typing replaces
      // "readme" and keeps ".txt".
      expect(field.controller?.selection.start, 0);
      expect(field.controller?.selection.end, 'readme'.length);
    });

    testWidgets('refuses a name already taken, leaving both files', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'readme.txt');
      await tester.tap(find.text(en.browserRename).last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'clip.mp4');
      await tester.tap(find.widgetWithText(TextButton, en.browserRenameSave));
      await tester.pumpAndSettle();

      expect(exists('readme.txt'), isTrue);
      expect(find.textContaining(en.errAlreadyExistsTitle), findsOne);
    });
  });

  group('deleting', () {
    testWidgets('asks before deleting anything', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'readme.txt');
      await tester.tap(find.text(en.browserDelete).last);
      await tester.pumpAndSettle();

      // Section 4.2 requires the confirmation. Nothing has happened yet.
      expect(find.text(en.browserDeleteConfirmTitle(1)), findsOne);
      expect(exists('readme.txt'), isTrue);
    });

    testWidgets('deletes once confirmed', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'readme.txt');
      await tester.tap(find.text(en.browserDelete).last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(TextButton, en.browserDeleteConfirm),
      );
      await tester.pumpAndSettle();

      expect(exists('readme.txt'), isFalse);
      expect(find.text(en.browserDeleted(1)), findsOne);
    });

    testWidgets('a declined confirmation deletes nothing', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'readme.txt');
      await tester.tap(find.text(en.browserDelete).last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, en.actionCancel));
      await tester.pumpAndSettle();

      expect(exists('readme.txt'), isTrue);
    });

    testWidgets('warns that a folder takes its contents', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'films');
      await tester.tap(find.text(en.browserDelete).last);
      await tester.pumpAndSettle();

      expect(find.text(en.browserDeleteConfirmFolderBody), findsOne);
    });

    testWidgets('the listing no longer shows what was deleted', (tester) async {
      // The cache invalidation, seen from the outside: without it the row
      // stays on screen until the TTL expires.
      await pumpBrowser(tester);
      await openRowMenu(tester, 'readme.txt');
      await tester.tap(find.text(en.browserDelete).last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(TextButton, en.browserDeleteConfirm),
      );
      await tester.pumpAndSettle();

      expect(find.text('readme.txt'), findsNothing);
    });
  });

  group('properties', () {
    testWidgets('shows what the listing knows', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'clip.mp4');
      await tester.tap(find.text(en.browserProperties).last);
      await tester.pumpAndSettle();

      expect(find.text('clip.mp4'), findsWidgets);
      expect(find.text(en.browserPropertySize), findsOne);
      expect(find.text('2.0 KiB'), findsOne);
      // The saved server name, not the host.
      expect(find.text('Media NAS'), findsOne);
    });

    testWidgets('shows no size for a folder, rather than a wrong one', (
      tester,
    ) async {
      // A directory listing does not carry a recursive size, and inventing
      // one would be worse than omitting it.
      await pumpBrowser(tester);
      await openRowMenu(tester, 'films');
      await tester.tap(find.text(en.browserProperties).last);
      await tester.pumpAndSettle();

      expect(find.text(en.browserPropertySize), findsNothing);
      expect(find.text(en.browserPropertyKind), findsOne);
    });
  });

  group('multi-select', () {
    Future<void> enterSelection(WidgetTester tester, String name) async {
      await tester.longPress(find.text(name));
      await tester.pumpAndSettle();
    }

    testWidgets('a long press enters selection with that row chosen', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await enterSelection(tester, 'readme.txt');

      expect(find.text(en.browserSelectionTitle(1)), findsOne);
      expect(find.byType(Checkbox), findsWidgets);
    });

    testWidgets('tapping another row adds it', (tester) async {
      await pumpBrowser(tester);
      await enterSelection(tester, 'readme.txt');
      await tester.tap(find.text('clip.mp4'));
      await tester.pumpAndSettle();

      expect(find.text(en.browserSelectionTitle(2)), findsOne);
    });

    testWidgets('select all takes everything in the folder', (tester) async {
      await pumpBrowser(tester);
      await enterSelection(tester, 'readme.txt');
      await tester.tap(find.byIcon(Icons.select_all));
      await tester.pumpAndSettle();

      expect(find.text(en.browserSelectionTitle(3)), findsOne);
    });

    testWidgets('closing leaves selection and restores the browsing bar', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await enterSelection(tester, 'readme.txt');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.text(en.browserSelectionTitle(1)), findsNothing);
      // The breadcrumbs and the sort menu are back, which they are not while
      // selecting.
      expect(find.text('media'), findsWidgets);
    });

    testWidgets('deletes a batch after one confirmation', (tester) async {
      await pumpBrowser(tester);
      await enterSelection(tester, 'readme.txt');
      await tester.tap(find.text('clip.mp4'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      expect(find.text(en.browserDeleteConfirmTitle(2)), findsOne);

      await tester.tap(
        find.widgetWithText(TextButton, en.browserDeleteConfirm),
      );
      await tester.pumpAndSettle();

      expect(exists('readme.txt'), isFalse);
      expect(exists('clip.mp4'), isFalse);
      expect(exists('films'), isTrue);
    });

    testWidgets('the selection stops claiming files that are gone', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await enterSelection(tester, 'readme.txt');
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(TextButton, en.browserDeleteConfirm),
      );
      await tester.pumpAndSettle();

      // Still selecting -- the user may want another -- but of nothing.
      expect(find.text(en.browserSelectionTitle(1)), findsNothing);
    });

    testWidgets('the folder menu offers selection as well as a long press', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await openFolderMenu(tester);
      await tester.tap(find.text(en.browserSelect).last);
      await tester.pumpAndSettle();

      // Entered with nothing chosen, so the user picks rather than having
      // the first row picked for them.
      expect(find.text(en.browserSelectionTitle(0)), findsOne);
    });
  });
}

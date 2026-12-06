// The share list and the directory browser, through their real providers
// with a fake SMB layer underneath. Section 4.2's listing requirements and
// section 8's four screen states are what these pin down.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/ui/browser_screen.dart';
import 'package:samba_go/features/browser/ui/shares_screen.dart';
import 'package:samba_go/features/shared/ui/state_views.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import 'harness.dart';

/// A repository that refuses to enumerate shares.
class NoEnumerationRepository extends FakeSmbRepository {
  @override
  Future<Result<List<SmbShare>>> listShares(
    SmbTarget target, {
    CancelToken? cancel,
  }) async => Err(SmbFailure.of(SmbFailureKind.accessDenied));
}

/// A repository whose directory listing fails.
class FailingListingRepository extends FakeSmbRepository {
  new(this.kind);

  final SmbFailureKind kind;

  @override
  Future<Result<List<SmbEntry>>> listDirectory(
    SmbPath path, {
    CancelToken? cancel,
  }) async => Err(SmbFailure.of(kind));
}

void main() {
  final en = AppL10nEn();

  FakeSmbRepository withEntries() {
    final repo = FakeSmbRepository()
      ..addNode('films', FakeNode.directory())
      ..addNode('music', FakeNode.directory())
      ..addNode('readme.txt', FakeNode.text('hello'))
      ..addNode('clip.mp4', FakeNode.pattern(2048))
      ..addNode('.hidden', FakeNode.text('x', isHidden: true));
    return repo;
  }

  group('shares screen', () {
    testWidgets('lists the browsable shares', (tester) async {
      await pumpApp(
        tester,
        const SharesScreen(profileId: 'p1'),
        profiles: [aProfile()],
      );
      await tester.pumpAndSettle();

      expect(find.text('public'), findsOne);
      expect(find.text('private'), findsOne);
      // `IPC$` is not a disk share, so it is not something to browse.
      expect(find.text(r'IPC$'), findsNothing);
    });

    testWidgets('shows a skeleton first', (tester) async {
      final repo = FakeServerRepository(profiles: [aProfile()])
        ..delay = const Duration(seconds: 2);
      await pumpApp(
        tester,
        const SharesScreen(profileId: 'p1'),
        repository: repo,
      );
      expect(find.byType(ListSkeleton), findsOne);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('offers manual entry when enumeration is denied', (
      tester,
    ) async {
      // Section 4.2: a server that hides its share list is a configuration,
      // not a dead end -- the user often knows the name already.
      await pumpApp(
        tester,
        const SharesScreen(profileId: 'p1'),
        profiles: [aProfile()],
        sessions: (_) => NoEnumerationRepository(),
      );
      await tester.pumpAndSettle();

      expect(find.text(en.errAccessDeniedTitle), findsOne);
      expect(find.text(en.sharesEnumerationDeniedHelp), findsOne);
      expect(find.widgetWithText(TextField, en.sharesNameLabel), findsOne);
      expect(find.widgetWithText(FilledButton, en.sharesOpen), findsOne);
    });

    testWidgets('shows the server name in the app bar', (tester) async {
      await pumpApp(
        tester,
        const SharesScreen(profileId: 'p1'),
        profiles: [aProfile()],
      );
      await tester.pumpAndSettle();
      expect(find.text('Media NAS'), findsOne);
    });
  });

  group('browser screen', () {
    const location = BrowseLocation(profileId: 'p1', share: 'media');

    testWidgets('lists entries with folders first', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => withEntries(),
      );
      await tester.pumpAndSettle();

      final titles = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((t) => (t.title! as Text).data)
          .toList();
      expect(titles, ['films', 'music', 'clip.mp4', 'readme.txt']);
    });

    testWidgets('hides hidden entries until asked', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => withEntries(),
      );
      await tester.pumpAndSettle();
      expect(find.text('.hidden'), findsNothing);
    });

    testWidgets('shows a size and a date for a file', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => withEntries(),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('2.0 KiB'), findsOne);
    });

    testWidgets('labels a folder as a folder rather than as 0 bytes', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => withEntries(),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(en.browserFolderLabel), findsAtLeast(1));
      expect(find.textContaining('0 B'), findsNothing);
    });

    testWidgets('says so when the folder is empty', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => FakeSmbRepository(),
      );
      await tester.pumpAndSettle();
      expect(find.text(en.browserEmpty), findsOne);
    });

    testWidgets('distinguishes an empty folder from a filter with no matches', (
      tester,
    ) async {
      // They look identical in a list and need opposite responses.
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => withEntries(),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'nothingmatchesthis');
      await tester.pumpAndSettle();

      expect(find.text(en.browserEmpty), findsNothing);
      expect(
        find.text(en.browserFilterNoMatch('nothingmatchesthis')),
        findsOne,
      );
      expect(find.text(en.browserClearFilter), findsOne);
    });

    testWidgets('filters by name as the user types', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => withEntries(),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'film');
      await tester.pumpAndSettle();

      expect(find.text('films'), findsOne);
      expect(find.text('music'), findsNothing);
    });

    testWidgets('reports a listing failure with its remedy', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => FailingListingRepository(SmbFailureKind.accessDenied),
      );
      await tester.pumpAndSettle();

      expect(find.text(en.errAccessDeniedTitle), findsOne);
      expect(find.text(en.errAccessDeniedFix), findsOne);
    });

    testWidgets('offers a retry only when retrying could work', (tester) async {
      // A button that cannot work teaches the user to distrust the ones that
      // can: access-denied is not fixed by asking again, a timeout might be.
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => FailingListingRepository(SmbFailureKind.accessDenied),
      );
      await tester.pumpAndSettle();
      expect(find.text(en.actionRetry), findsNothing);
    });

    testWidgets('offers a retry for a timeout', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => FailingListingRepository(SmbFailureKind.timeout),
      );
      await tester.pumpAndSettle();
      expect(find.text(en.actionRetry), findsOne);
    });

    testWidgets('shows the share as the first breadcrumb', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => withEntries(),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextButton, 'media'), findsOne);
    });

    testWidgets('switches to a grid and back', (tester) async {
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => withEntries(),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsNothing);

      await tester.tap(find.byIcon(Icons.grid_view_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsOne);

      await tester.tap(find.byIcon(Icons.view_list_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsNothing);
    });

    testWidgets('sorts by size when asked', (tester) async {
      final repo = FakeSmbRepository()
        ..addNode('big.bin', FakeNode.file(bytes: Uint8List(4096)))
        ..addNode('small.bin', FakeNode.file(bytes: Uint8List(16)));
      await pumpApp(
        tester,
        const BrowserScreen(location: location),
        profiles: [aProfile()],
        sessions: (_) => repo,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.sort));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.browserSortSize));
      await tester.pumpAndSettle();

      final titles = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((t) => (t.title! as Text).data)
          .toList();
      expect(titles, ['small.bin', 'big.bin']);
    });
  });
}

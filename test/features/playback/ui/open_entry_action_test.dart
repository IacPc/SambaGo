// The fork in section 4.4: what a tap on a file actually does.
//
// This is the piece that makes the rest of M4 reachable, and the piece most
// easily got wrong in a way nothing else notices -- a video routed to the
// image viewer, the chooser used for the default action, or a position a
// player reported never written back. Driven through the real browser screen,
// with only the two platform seams faked.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/ui/browser_screen.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/features/playback/application/open_in_player.dart';
import 'package:samba_go/features/playback/application/open_local_file.dart';
import 'package:samba_go/features/playback/application/playback_providers.dart';
import 'package:samba_go/features/playback/domain/playback_target.dart';
import 'package:samba_go/features/playback/ui/image_viewer_screen.dart';
import 'package:samba_go/features/playback/ui/player_screen.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';

import '../../ui/harness.dart';
import '../player_backend_test.dart' show FakePlayerBackend;

/// Records what was handed to a player, and answers as told.
class FakeLauncher implements PlayerLauncher {
  /// Creates a launcher that returns [result].
  new({this.result = const PlayerResult(outcome: PlayerOutcome.opened)});

  /// What every launch returns.
  PlayerResult result;

  /// Targets opened in the user's default player.
  final defaults = <PlaybackTarget>[];

  /// Targets opened through the system chooser.
  final chosen = <PlaybackTarget>[];

  @override
  Future<bool> canPlay(String mimeType) async => true;

  @override
  Future<PlayerResult> openDefault(PlaybackTarget target) async {
    defaults.add(target);
    return result;
  }

  @override
  Future<PlayerResult> openWithChooser(PlaybackTarget target) async {
    chosen.add(target);
    return result;
  }
}

/// Records what was handed to another app.
class FakeOpener implements LocalFileOpener {
  /// Creates an opener that reports [canOpen].
  new({this.canOpen = true});

  /// Whether an app takes the file.
  bool canOpen;

  /// Paths offered to another app.
  final opened = <String>[];

  /// Paths offered to the share sheet.
  final shared = <String>[];

  @override
  Future<bool> open(String path, String mimeType) async {
    opened.add(path);
    return canOpen;
  }

  @override
  Future<bool> share(String path, String mimeType) async {
    shared.add(path);
    return true;
  }
}

void main() {
  final en = AppL10nEn();
  const location = BrowseLocation(profileId: 'p1', share: 'media');

  late FakeSmbRepository smb;
  late Directory cacheRoot;
  late FakeLauncher launcher;
  late FakeOpener opener;
  late AppDatabase db;
  late FakePlayerBackend backend;

  setUp(() {
    cacheRoot = Directory.systemTemp.createTempSync('open_entry');
    // In memory, because the real provider reaches path_provider, which has
    // no implementation in a widget test.
    db = AppDatabase.memory();
    backend = FakePlayerBackend();
    launcher = FakeLauncher();
    opener = FakeOpener();
    smb = FakeSmbRepository()
      ..addNode('holiday.mkv', FakeNode.pattern(4096))
      ..addNode('holiday.eng.srt', FakeNode.text('1\n00:00:01,000 --> x\nhi'))
      ..addNode('song.flac', FakeNode.pattern(2048))
      ..addNode('beach.jpg', FakeNode.file(bytes: _jpeg()))
      ..addNode('sunset.jpg', FakeNode.file(bytes: _jpeg()))
      ..addNode('manual.pdf', FakeNode.pattern(1024));
  });

  tearDown(() async {
    await backend.dispose();
    await db.close();
    if (cacheRoot.existsSync()) cacheRoot.deleteSync(recursive: true);
  });

  Future<void> pumpBrowser(WidgetTester tester) async {
    await pumpApp(
      tester,
      const BrowserScreen(location: location),
      profiles: [aProfile()],
      sessions: (_) => smb,
      surface: const Size(500, 1000),
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        mediaCacheProvider.overrideWith(
          (ref) async => MediaCache(directory: cacheRoot),
        ),
        playerLauncherProvider.overrideWithValue(launcher),
        // The real provider constructs a `Player`, which throws without
        // libmpv loaded. This is what section 4.4.4's interface buys.
        playerBackendProvider.overrideWithValue(backend),
        localFileOpenerProvider.overrideWithValue(opener),
      ],
    );
    await tester.pumpAndSettle();
  }

  /// Taps the row for [name] and lets the real I/O behind it finish.
  Future<void> tapRow(WidgetTester tester, String name) async {
    // `runAsync`, because publishing and fetching are real file and socket
    // work: in a widget test's fake-async zone the continuation after the
    // first await never resumes.
    await tester.runAsync(() async {
      await tester.tap(find.text(name));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    // Fixed pumps, not `pumpAndSettle`: the in-app player shows a buffering
    // spinner, and a spinner never settles.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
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

  group('a video', () {
    testWidgets('goes to the default player, not the chooser', (tester) async {
      // Section 4.4.2: the chooser is a separate action. Wrapping the default
      // one in it would bypass the player the user already chose.
      await pumpBrowser(tester);
      await tapRow(tester, 'holiday.mkv');

      expect(launcher.defaults, hasLength(1));
      expect(launcher.chosen, isEmpty);
    });

    testWidgets('is handed a loopback URL, never an smb:// one', (
      tester,
    ) async {
      // Section 4.4.2 forbids passing credentials to another app, which is
      // exactly what an smb://user:pass@host URL would do.
      await pumpBrowser(tester);
      await tapRow(tester, 'holiday.mkv');

      final url = launcher.defaults.single.url;
      expect(url.scheme, 'http');
      expect(url.host, '127.0.0.1');
    });

    testWidgets('carries the sidecar subtitle next to it', (tester) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'holiday.mkv');

      expect(
        launcher.defaults.single.subtitles.map((s) => s.name),
        contains('holiday.eng.srt'),
      );
    });

    testWidgets('an explicit MIME type goes on the intent', (tester) async {
      // Players refuse a URL with no type, or sniff it wrongly.
      await pumpBrowser(tester);
      await tapRow(tester, 'holiday.mkv');

      expect(launcher.defaults.single.mimeType, 'video/x-matroska');
    });

    testWidgets('audio takes the same path', (tester) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'song.flac');

      expect(launcher.defaults, hasLength(1));
      expect(launcher.defaults.single.mimeType, startsWith('audio/'));
    });

    testWidgets('"Open with…" uses the chooser instead', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'holiday.mkv');

      await tester.runAsync(() async {
        await tester.tap(find.text(en.playbackOpenWith).last);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(launcher.chosen, hasLength(1));
      expect(launcher.defaults, isEmpty);
    });

    testWidgets('falls back to the in-app player when nothing will take it', (
      tester,
    ) async {
      // Section 4.4.2's "no app can handle the intent" case. Before M4 this
      // was a dead end.
      // `needsFallback` is derived from the outcome, so this is the whole
      // "nothing installed will take it" state.
      launcher.result = const PlayerResult(outcome: PlayerOutcome.noPlayer);
      await pumpBrowser(tester);
      await tapRow(tester, 'holiday.mkv');

      expect(find.byType(PlayerScreen), findsOneWidget);
    });

    testWidgets('does not open the in-app player when one did take it', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'holiday.mkv');

      expect(find.byType(PlayerScreen), findsNothing);
    });
  });

  group('an image', () {
    testWidgets('opens the built-in viewer', (tester) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'beach.jpg');

      expect(find.byType(ImageViewerScreen), findsOneWidget);
    });

    testWidgets('never reaches a player', (tester) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'beach.jpg');

      expect(launcher.defaults, isEmpty);
      expect(opener.opened, isEmpty);
    });

    testWidgets('the gallery holds the folder, so swiping works', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'beach.jpg');

      // Both images in the folder, and nothing that is not one.
      expect(find.text('1 of 2'), findsOneWidget);
    });

    testWidgets('starts on the image that was tapped', (tester) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'sunset.jpg');

      expect(find.text('2 of 2'), findsOneWidget);
    });
  });

  group('anything else', () {
    testWidgets('is fetched and handed to another app', (tester) async {
      // Section 4.4.3: a gallery or document app will not take an http URL,
      // so the bytes have to land on disk first.
      await pumpBrowser(tester);
      await tapRow(tester, 'manual.pdf');

      expect(opener.opened, hasLength(1));
      expect(opener.opened.single, endsWith('.pdf'));
      expect(File(opener.opened.single).existsSync(), isTrue);
    });

    testWidgets('lands in the cache, not a throwaway temp file', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'manual.pdf');

      expect(opener.opened.single, startsWith(cacheRoot.path));
    });

    testWidgets('leaves no .part behind', (tester) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'manual.pdf');

      expect(
        cacheRoot.listSync().map((e) => e.path),
        everyElement(isNot(endsWith('.part'))),
      );
    });

    testWidgets('offers the share sheet when no app will open it', (
      tester,
    ) async {
      // Section 4.4.3: the fallback is a share, not an error -- the user
      // usually has somewhere to send it even with nothing to open it.
      opener.canOpen = false;
      await pumpBrowser(tester);
      await tapRow(tester, 'manual.pdf');

      expect(find.text(en.playbackNoViewer), findsOneWidget);
      expect(find.text(en.playbackShare), findsOneWidget);

      await tester.tap(find.text(en.playbackShare));
      await tester.pumpAndSettle();

      expect(opener.shared, hasLength(1));
    });

    testWidgets('a subtitle file opens in a text app, not a player', (
      tester,
    ) async {
      await pumpBrowser(tester);
      await tapRow(tester, 'holiday.eng.srt');

      expect(opener.opened, hasLength(1));
      expect(launcher.defaults, isEmpty);
    });
  });

  group('the row menu', () {
    testWidgets('offers Play and "Open with…" for a video', (tester) async {
      await pumpBrowser(tester);
      await openRowMenu(tester, 'holiday.mkv');

      expect(find.text(en.playbackOpen), findsWidgets);
      expect(find.text(en.playbackOpenWith), findsWidgets);
      expect(find.text(en.playbackView), findsNothing);
    });

    testWidgets('offers no "Open with…" for an image', (tester) async {
      // Nothing streams: the chooser would be over a local file that has not
      // been fetched yet.
      await pumpBrowser(tester);
      await openRowMenu(tester, 'beach.jpg');

      expect(find.text(en.playbackView), findsWidgets);
      expect(find.text(en.playbackOpenWith), findsNothing);
    });

    testWidgets('a folder gets neither', (tester) async {
      smb.addNode('films', FakeNode.directory());
      await pumpBrowser(tester);
      await openRowMenu(tester, 'films');

      expect(find.text(en.playbackOpen), findsNothing);
      expect(find.text(en.playbackView), findsNothing);
    });
  });
}

/// A 1x1 JPEG, so the viewer has something it can decode.
Uint8List _jpeg() => File('test/fixtures/orient1.jpg').readAsBytesSync();

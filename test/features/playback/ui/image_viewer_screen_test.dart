// Section 4.4.3's viewer, as a user meets it.
//
// The model is tested in image_gallery_test.dart. This covers what only a
// widget test can see: that the page is zoomable at all, that the counter
// counts, that a failed fetch offers a retry that actually refetches, and
// that tapping hides the chrome so a photo can be looked at.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/image_gallery.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/features/playback/ui/image_viewer_screen.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../ui/harness.dart';

/// Serves a real JPEG, so `Image.file` has something it can decode.
///
/// Failures are counted *per name* rather than globally, because the viewer
/// prefetches: a plain "fail the first N downloads" would be spent on a
/// neighbour before the page under test ever asked.
class JpegRepository extends FakeSmbRepository {
  /// Creates a repository that fails the named files [failures] times each.
  new({Map<String, int> failures = const {}, this.gate})
    : _failures = {...failures};

  final Map<String, int> _failures;

  /// Held open to keep a fetch in flight, so the loading state is observable.
  final Completer<void>? gate;

  /// Every path asked for, so prefetching can be observed.
  final fetches = <String>[];

  @override
  Future<Result<int>> download(
    SmbPath remote,
    String localPath, {
    ProgressCallback? onProgress,
    CancelToken? cancel,
  }) async {
    fetches.add(remote.libraryPath);
    final name = remote.libraryPath.split('/').last;
    if (gate != null) await gate!.future;
    final remaining = _failures[name] ?? 0;
    if (remaining > 0) {
      _failures[name] = remaining - 1;
      return Err(SmbFailure.of(SmbFailureKind.connectionLost));
    }
    final bytes = File('test/fixtures/orient1.jpg').readAsBytesSync();
    File(localPath)
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    onProgress?.call(bytes.length, bytes.length);
    return Ok(bytes.length);
  }
}

void main() {
  late Directory root;
  late MediaCache cache;

  setUp(() {
    root = Directory.systemTemp.createTempSync('viewer');
    cache = MediaCache(directory: root);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  SmbEntry image(String name) => SmbEntry(
    name: name,
    type: SmbEntryType.file,
    size: 500,
    modified: DateTime.utc(2026, 5, 2),
  );

  ImageGallery gallery({
    List<String> names = const ['a.jpg', 'b.jpg', 'c.jpg'],
    String selected = 'a.jpg',
    SmbRepository? repository,
  }) => ImageGallery.fromListing(
    entries: names.map(image),
    selected: image(selected),
    folder: SmbPath.parseOrThrow('photos'),
    repository: repository ?? JpegRepository(),
    cache: cache,
    poolKey: 'host/share',
  )!;

  Future<void> open(
    WidgetTester tester,
    ImageGallery gallery, {
    Locale locale = const Locale('en'),
  }) async {
    await pumpApp(tester, ImageViewerScreen(gallery: gallery), locale: locale);
    await tester.pumpAndSettle();
  }

  group('what the viewer shows', () {
    testWidgets('names the image in the bar', (tester) async {
      await open(tester, gallery());

      expect(find.text('a.jpg'), findsOneWidget);
    });

    testWidgets('decodes and shows the file once fetched', (tester) async {
      await open(tester, gallery());

      expect(find.byType(Image), findsWidgets);
    });

    testWidgets('counts the folder, so position is never a guess', (
      tester,
    ) async {
      await open(tester, gallery(selected: 'b.jpg'));

      expect(find.text('2 of 3'), findsOneWidget);
    });

    testWidgets('a lone image has no counter', (tester) async {
      // "1 of 1" is noise: there is nowhere to swipe to.
      await open(tester, gallery(names: ['only.jpg'], selected: 'only.jpg'));

      expect(find.textContaining(' of '), findsNothing);
    });

    testWidgets('the counter is translated', (tester) async {
      await open(
        tester,
        gallery(selected: 'c.jpg'),
        locale: const Locale('it'),
      );

      expect(find.text('3 di 3'), findsOneWidget);
    });

    testWidgets('shows a spinner and the size while bytes are arriving', (
      tester,
    ) async {
      // Not a bare spinner: a 40 MB photo over a slow link takes long enough
      // that the user deserves to know why it is waiting. The gate holds the
      // fetch open, since a fake that returns at once is never seen loading.
      final gate = Completer<void>();
      final repository = JpegRepository(gate: gate);
      await pumpApp(
        tester,
        ImageViewerScreen(gallery: gallery(repository: repository)),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsWidgets);
      expect(find.text('500 B'), findsWidgets);

      gate.complete();
      // Not pumpAndSettle: the spinner animates for ever, so nothing settles
      // until it is gone.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('zoom and chrome', () {
    testWidgets('the page is zoomable, which is the SHOULD', (tester) async {
      await open(tester, gallery());

      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer).first,
      );
      expect(viewer.maxScale, greaterThan(1));
    });

    testWidgets('tapping hides the bar, and tapping again brings it back', (
      tester,
    ) async {
      await open(tester, gallery());
      expect(find.byType(AppBar), findsOneWidget);

      await tester.tap(find.byType(InteractiveViewer).first);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);

      await tester.tap(find.byType(InteractiveViewer).first);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
    });
  });

  group('swiping', () {
    testWidgets('moves to the next image and updates the bar', (tester) async {
      await open(tester, gallery());

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
      // Fixed pumps rather than pumpAndSettle: the page being swiped to
      // builds a spinner while its own fetch resolves, and a spinner never
      // settles.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('b.jpg'), findsOneWidget);
      expect(find.text('2 of 3'), findsOneWidget);
    });

    testWidgets('prefetches the neighbour it is about to need', (tester) async {
      final repository = JpegRepository();
      await open(tester, gallery(repository: repository));

      // Section 4.4.3's "prefetch neighbours": b.jpg is fetched before the
      // user has swiped to it, so the swipe is instant.
      expect(repository.fetches, contains('photos/b.jpg'));
      expect(repository.fetches, isNot(contains('photos/c.jpg')));
    });
  });

  group('when a fetch fails', () {
    testWidgets('says so rather than showing an empty page', (tester) async {
      await open(
        tester,
        gallery(repository: JpegRepository(failures: {'a.jpg': 99})),
      );

      expect(find.byIcon(Icons.broken_image_outlined), findsWidgets);
      expect(find.text('Try again'), findsWidgets);
    });

    testWidgets('retry refetches, and shows the image when it works', (
      tester,
    ) async {
      final repository = JpegRepository(failures: {'a.jpg': 1});
      await open(tester, gallery(repository: repository));
      expect(find.text('Try again'), findsWidgets);

      await tester.tap(find.text('Try again').first);
      await tester.pumpAndSettle();

      // The point of the button: it has to actually ask again, not just
      // rebuild the same failed future.
      expect(
        repository.fetches.where((f) => f == 'photos/a.jpg').length,
        greaterThan(1),
      );
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('the failure text is translated', (tester) async {
      await open(
        tester,
        gallery(repository: JpegRepository(failures: {'a.jpg': 99})),
        locale: const Locale('it'),
      );

      expect(find.text('Riprova'), findsWidgets);
    });
  });

  group('accessibility (section 8)', () {
    // Audited here rather than in the central accessibility test, because
    // this screen needs a gallery and a cache directory; a second copy of
    // that setup would drift from this one.
    testWidgets('touch targets are at least 48 dp', (tester) async {
      await open(tester, gallery());

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('everything tappable is labelled', (tester) async {
      await open(tester, gallery());

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('the failure state is labelled too', (tester) async {
      // The retry button is the only control on a failed page, so an
      // unlabelled one is a dead end for a screen-reader user.
      await open(
        tester,
        gallery(repository: JpegRepository(failures: {'a.jpg': 99})),
      );

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('and 200 % text does not break the bar', (tester) async {
      // The counter and a long file name share one app bar, which is where a
      // fixed-width row runs out of room first.
      await pumpApp(
        tester,
        ImageViewerScreen(
          gallery: gallery(
            names: ['a-rather-long-photograph-name.jpg', 'b.jpg'],
            selected: 'a-rather-long-photograph-name.jpg',
          ),
        ),
        textScale: 2,
        surface: const Size(320, 568),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(tester.takeException(), isNull);
    });
  });
}

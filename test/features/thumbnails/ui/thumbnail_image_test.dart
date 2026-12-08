// Section 4.2's "cancel when the tile scrolls off-screen", which is the one
// part of the thumbnail pipeline that only a widget can do.
//
// A `FutureProvider` keyed on the request would look the same and behave
// differently: flinging through a long folder would leave a queue of fetches
// for tiles nobody is looking at, and the tiles now on screen would wait
// behind them. So the test flings a real list and counts what was abandoned.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/thumbnails/application/network_cost.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_loader.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_providers.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_store.dart';
import 'package:samba_go/features/thumbnails/domain/thumbnail_request.dart';
import 'package:samba_go/features/thumbnails/ui/thumbnail_image.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_path.dart';

import '../../ui/harness.dart';

/// Serves a photo, and can be made to hold a read open.
///
/// A completer rather than a `Future.delayed`: a widget test's fake clock
/// does not advance inside `tester.runAsync`, which is where the store's real
/// file I/O has to run, so a timer-based delay would never fire. A completer
/// needs no clock at all.
class GatedRepository extends FakeSmbRepository {
  new({required this.bytes});

  final Uint8List bytes;

  /// When set, every read waits on it. The test completes it when ready.
  Completer<void>? gate;

  /// Paths whose read began.
  final started = <String>[];

  /// Paths whose read was cancelled before it delivered anything.
  final abandoned = <String>[];

  @override
  Stream<Uint8List> openRead(
    SmbPath path, {
    int offset = 0,
    int? length,
    CancelToken? cancel,
  }) async* {
    started.add(path.libraryPath);
    final held = gate;
    if (held != null) await held.future;
    if (cancel?.isCancelled ?? false) {
      abandoned.add(path.libraryPath);
      return;
    }
    final end = length == null
        ? bytes.length
        : (offset + length).clamp(0, bytes.length);
    yield Uint8List.sublistView(bytes, offset, end);
  }
}

void main() {
  late Directory root;
  late Uint8List photo;

  setUpAll(() {
    photo = File('test/fixtures/photo_with_thumb.jpg').readAsBytesSync();
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('tile');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  ThumbnailRequest request(String name) => ThumbnailRequest(
    poolKey: 'nas/photos',
    path: SmbPath.parseOrThrow(name),
    size: photo.length,
    modified: DateTime.utc(2026, 5, 2),
  );

  /// Mounts [child] and lets its thumbnail load actually finish.
  ///
  /// Everything happens inside `tester.runAsync`, and that is the whole
  /// difficulty of testing this widget. A widget test runs in a fake-async
  /// zone where the continuation after real file I/O never resumes, and the
  /// tile starts its load from `initState` -- so the load inherits whichever
  /// zone the *pump* ran in. Pumping normally and then calling `runAsync`
  /// does not help: by then the work is already stuck in the fake zone. The
  /// pump has to be inside.
  Future<void> show(
    WidgetTester tester,
    Widget child,
    ThumbnailLoader loader,
  ) async {
    await tester.runAsync(() async {
      await pumpApp(
        tester,
        child,
        overrides: [thumbnailLoaderProvider.overrideWithValue(loader)],
      );
      // The pipeline is a read, then an extract or decode, then a write and a
      // rename: several real awaits, none of them a timer.
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    await tester.pump();
  }

  /// Lets any in-flight load finish, without remounting.
  Future<void> settleLoad(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    await tester.pump();
  }

  /// A loader over [repository], with the thumbnail cache in a temp folder.
  ThumbnailLoader loaderFor(
    GatedRepository repository, {
    int maxConcurrent = 2,
    AppSettings settings = const AppSettings(),
  }) => ThumbnailLoader(
    store: ThumbnailStore(directory: root),
    settings: () => settings,
    networkCost: const FixedNetworkCost(metered: false),
    maxConcurrent: maxConcurrent,
  );

  /// A tile for [name], over [repository].
  Widget tile(
    GatedRepository repository,
    String name, {
    IconData icon = Icons.image_outlined,
  }) => ThumbnailImage(
    request: request(name),
    session: repository,
    placeholder: Icon(icon),
    size: 40,
  );

  group('what a tile shows', () {
    testWidgets('the placeholder until the thumbnail arrives', (tester) async {
      // The gate keeps the read open, which is the only way a loading tile is
      // observable at all: without it the thumbnail is there on the first
      // frame.
      final repository = GatedRepository(bytes: photo)
        ..gate = Completer<void>();
      await show(tester, tile(repository, 'a.jpg'), loaderFor(repository));

      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      repository.gate!.complete();
      await settleLoad(tester);
    });

    testWidgets('and the image once it has', (tester) async {
      final repository = GatedRepository(bytes: photo);

      await show(tester, tile(repository, 'a.jpg'), loaderFor(repository));

      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('the rotation is applied, so portraits are upright', (
      tester,
    ) async {
      // The fixture is orientation 6. Without the RotatedBox every portrait
      // photo in the grid would sit on its side -- and the picture would
      // still be there, so nothing else would notice.
      final repository = GatedRepository(bytes: photo);

      await show(tester, tile(repository, 'a.jpg'), loaderFor(repository));

      expect(
        tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns,
        1,
      );
    });

    testWidgets('a file with no thumbnail keeps the placeholder', (
      tester,
    ) async {
      // Not a broken-image icon and not a spinner that never stops: the type
      // icon is the honest resting state, and most files have no thumbnail.
      final repository = GatedRepository(bytes: Uint8List.fromList([1, 2, 3]));

      await show(
        tester,
        tile(repository, 'a.txt', icon: Icons.description_outlined),
        loaderFor(repository),
      );

      expect(find.byIcon(Icons.description_outlined), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('the policy being off fetches nothing at all', (tester) async {
      final repository = GatedRepository(bytes: photo);

      await show(
        tester,
        tile(repository, 'a.jpg'),
        loaderFor(
          repository,
          settings: const AppSettings(thumbnails: ThumbnailPolicy.off),
        ),
      );

      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      expect(repository.started, isEmpty);
    });

    testWidgets('a metered network fetches nothing by default', (tester) async {
      // Section 4.2's default. The tile is the place a user would notice it
      // regressing, and a folder of 200 photos on mobile data is hundreds of
      // megabytes.
      final repository = GatedRepository(bytes: photo);

      await show(
        tester,
        tile(repository, 'a.jpg'),
        ThumbnailLoader(
          store: ThumbnailStore(directory: root),
          settings: () => const AppSettings(),
          networkCost: const FixedNetworkCost(metered: true),
        ),
      );

      expect(repository.started, isEmpty);
      expect(find.byType(Image), findsNothing);
    });
  });

  group('cancelling when a tile leaves', () {
    testWidgets('a disposed tile abandons its fetch', (tester) async {
      final repository = GatedRepository(bytes: photo)
        ..gate = Completer<void>();
      final loader = loaderFor(repository);
      await show(tester, tile(repository, 'a.jpg'), loader);
      expect(repository.started, hasLength(1));

      // The tile goes away mid-fetch, as it does on a scroll.
      await show(tester, const SizedBox.shrink(), loader);
      repository.gate!.complete();
      await settleLoad(tester);

      expect(repository.abandoned, ['a.jpg']);
    });

    testWidgets('and nothing is cached for it', (tester) async {
      // An abandoned fetch must not leave a half-written entry that the next
      // visit serves as a hit.
      final repository = GatedRepository(bytes: photo)
        ..gate = Completer<void>();
      final store = ThumbnailStore(directory: root);
      final loader = ThumbnailLoader(
        store: store,
        settings: () => const AppSettings(),
        networkCost: const FixedNetworkCost(metered: false),
      );
      await show(tester, tile(repository, 'a.jpg'), loader);

      await show(tester, const SizedBox.shrink(), loader);
      repository.gate!.complete();
      await settleLoad(tester);

      expect(await store.read(request('a.jpg')), isNull);
    });

    testWidgets('flinging past tiles does not queue their fetches', (
      tester,
    ) async {
      // The behaviour that matters in a 10,000-file folder. With a limit of
      // two and two hundred tiles flung past, the tiles that end up on screen
      // must not be waiting behind fetches for tiles that are long gone.
      final repository = GatedRepository(bytes: photo)
        ..gate = Completer<void>();
      // Two is the helper's default, and the figure under test.
      final loader = loaderFor(repository);
      await show(
        tester,
        SizedBox(
          height: 300,
          child: ListView.builder(
            itemCount: 200,
            itemExtent: 60,
            itemBuilder: (context, index) => tile(repository, 'p$index.jpg'),
          ),
        ),
        loader,
      );

      await tester.fling(find.byType(ListView), const Offset(0, -4000), 8000);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 25));
      }
      repository.gate!.complete();
      await settleLoad(tester);

      // Far fewer reads than tiles passed. The exact number depends on
      // scheduling, so the assertion is the shape: a small multiple of the
      // concurrency limit, not two hundred.
      expect(repository.started.length, lessThan(60));
    });

    testWidgets('a recycled tile shows the new file, not the old one', (
      tester,
    ) async {
      // The classic recycled-view bug: the element survives and the request
      // changes, so without `didUpdateWidget` the grid shows the previous
      // file's picture under the new name.
      //
      // The request is swapped through a notifier rather than by pumping a
      // new tree, and that distinction is the test. Remounting gives a fresh
      // `initState` and so passes whether or not `didUpdateWidget` does its
      // job -- which is how a first version of this test passed against a
      // deliberately broken widget.
      final repository = GatedRepository(bytes: photo);
      final loader = loaderFor(repository);
      final which = ValueNotifier(request('a.jpg'));
      addTearDown(which.dispose);

      await show(
        tester,
        ValueListenableBuilder(
          valueListenable: which,
          builder: (context, value, _) => ThumbnailImage(
            request: value,
            session: repository,
            placeholder: const Icon(Icons.image_outlined),
            size: 40,
          ),
        ),
        loader,
      );
      expect(find.byType(Image), findsOneWidget);

      which.value = request('b.txt');
      await tester.pump();

      // The old image is gone on the very next frame, rather than lingering
      // until the new fetch resolves.
      expect(find.byType(Image), findsNothing);
      await settleLoad(tester);
    });

    testWidgets('and the recycled tile cancels the old fetch', (tester) async {
      final repository = GatedRepository(bytes: photo)
        ..gate = Completer<void>();
      final loader = loaderFor(repository);
      final which = ValueNotifier(request('a.jpg'));
      addTearDown(which.dispose);

      await show(
        tester,
        ValueListenableBuilder(
          valueListenable: which,
          builder: (context, value, _) => ThumbnailImage(
            request: value,
            session: repository,
            placeholder: const Icon(Icons.image_outlined),
            size: 40,
          ),
        ),
        loader,
      );

      which.value = request('b.jpg');
      await tester.pump();
      repository.gate!.complete();
      await settleLoad(tester);

      expect(repository.abandoned, contains('a.jpg'));
    });
  });

  group('the cache', () {
    testWidgets('a second tile for the same file reads nothing', (
      tester,
    ) async {
      // Going back to a folder has to be instant, which is the point of the
      // store. A tile that refetched would make the second visit as slow as
      // the first.
      final repository = GatedRepository(bytes: photo);
      final loader = loaderFor(repository);
      await show(tester, tile(repository, 'a.jpg'), loader);
      final first = repository.started.length;

      await show(tester, const SizedBox.shrink(), loader);
      await show(tester, tile(repository, 'a.jpg'), loader);

      expect(repository.started, hasLength(first));
      expect(find.byType(Image), findsOneWidget);
    });
  });
}

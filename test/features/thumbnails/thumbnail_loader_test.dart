// Section 4.2's pipeline, and the three limits on it: "at most 2-3 concurrent
// fetches; cancel when the tile scrolls off-screen; disabled on metered
// networks by default."
//
// Those limits are what stop a 10,000-file folder from trying to move 80 GB
// the moment it opens, so each is tested as a behaviour rather than as a
// field. The EXIF parser has its own test; here it is only the ordering --
// cache, then head, then whole file -- and what each step costs.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/thumbnails/application/network_cost.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_loader.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_store.dart';
import 'package:samba_go/features/thumbnails/domain/thumbnail_request.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_path.dart';

/// Serves file bytes, and records exactly how much was asked for.
///
/// The byte count is the assertion in several tests below: the whole point of
/// the EXIF path is that it reads 128 KiB instead of 4 MB, and a loader that
/// quietly fetched the file anyway would look identical from the outside.
class RecordingRepository extends FakeSmbRepository {
  new({required this.contents, this.gate});

  /// File bytes by share-relative path.
  final Map<String, Uint8List> contents;

  /// Held open to keep a read in flight, so concurrency is observable.
  final Completer<void>? gate;

  /// Every read this test cares about, as (path, bytes requested).
  ///
  /// Named apart from `FakeSmbRepository.reads`, which records a different
  /// shape.
  final ranges = <({String path, int? length})>[];

  /// How many reads are in flight right now.
  int inFlight = 0;

  /// The most that were ever in flight at once.
  int peakInFlight = 0;

  @override
  Stream<Uint8List> openRead(
    SmbPath path, {
    int offset = 0,
    int? length,
    CancelToken? cancel,
  }) async* {
    ranges.add((path: path.libraryPath, length: length));
    inFlight++;
    peakInFlight = inFlight > peakInFlight ? inFlight : peakInFlight;
    try {
      if (gate != null) await gate!.future;
      final bytes = contents[path.libraryPath];
      if (bytes == null) throw StateError('no such file');
      final end = length == null
          ? bytes.length
          : (offset + length).clamp(0, bytes.length);
      yield Uint8List.sublistView(bytes, offset, end);
    } finally {
      inFlight--;
    }
  }
}

void main() {
  // `ui.ImageDescriptor` needs a binding for the decode path.
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late ThumbnailStore store;
  late Uint8List photoWithThumb;
  late Uint8List photoWithoutThumb;

  setUpAll(() {
    photoWithThumb = File('test/fixtures/photo_with_thumb.jpg')
        .readAsBytesSync();
    photoWithoutThumb = File('test/fixtures/photo_without_thumb.jpg')
        .readAsBytesSync();
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('loader');
    store = ThumbnailStore(directory: root);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  ThumbnailRequest request({
    String path = 'a.jpg',
    int? size,
    DateTime? modified,
  }) => ThumbnailRequest(
    poolKey: 'nas/photos',
    path: SmbPath.parseOrThrow(path),
    size: size ?? photoWithThumb.length,
    modified: modified ?? _baseTime,
  );

  ThumbnailLoader loader({
    AppSettings settings = const AppSettings(),
    bool metered = false,
    int maxConcurrent = 3,
    int? maxDecodeBytes,
  }) => ThumbnailLoader(
    store: store,
    settings: () => settings,
    networkCost: FixedNetworkCost(metered: metered),
    maxConcurrent: maxConcurrent,
    maxDecodeBytes: maxDecodeBytes ?? ThumbnailLoader.defaultMaxDecodeBytes,
  );

  RecordingRepository serving(
    Map<String, Uint8List> files, {
    Completer<void>? gate,
  }) => RecordingRepository(contents: files, gate: gate);

  group('the EXIF fast path', () {
    test('a photo with an embedded thumbnail yields one', () async {
      final repository = serving({'a.jpg': photoWithThumb});

      final found = await loader().load(request(), session: repository);

      expect(found, isNotNull);
      expect(found!.source, ThumbnailSource.exif);
    });

    test('and it reads the head, not the file', () async {
      // The entire reason this path exists. A 4 MB photo must cost 128 KiB.
      final repository = serving({'a.jpg': photoWithThumb});

      await loader().load(request(), session: repository);

      expect(repository.ranges, hasLength(1));
      expect(repository.ranges.single.length, ExifThumbnailHeadBytes.value);
    });

    test('the orientation comes through, so portraits are upright', () async {
      // The fixture is orientation 6.
      final repository = serving({'a.jpg': photoWithThumb});

      final found = await loader().load(request(), session: repository);

      expect(found!.quarterTurns, 1);
    });

    test('a file smaller than the head is not over-read', () async {
      // A 1.9 KB image: asking for 128 KiB of it would be a range the server
      // has to clamp, and some servers answer a past-the-end range with an
      // error rather than a short read.
      final repository = serving({'a.jpg': photoWithoutThumb});

      await loader().load(
        request(size: photoWithoutThumb.length),
        session: repository,
      );

      expect(repository.ranges.first.length, photoWithoutThumb.length);
    });
  });

  group('the decode path', () {
    test('a photo with no embedded thumbnail still gets one', () async {
      final repository = serving({'a.jpg': photoWithoutThumb});

      final found = await loader().load(
        request(size: photoWithoutThumb.length),
        session: repository,
      );

      expect(found, isNotNull);
      expect(found!.source, ThumbnailSource.decoded);
    });

    test('and it reads the whole file, having tried the head first', () async {
      final repository = serving({'a.jpg': photoWithoutThumb});

      await loader().load(
        request(size: photoWithoutThumb.length),
        session: repository,
      );

      expect(repository.ranges, hasLength(2));
      expect(repository.ranges.last.length, photoWithoutThumb.length);
    });

    test('the result is smaller than the original', () async {
      // Otherwise the cache is storing originals under a different name.
      final repository = serving({'a.jpg': photoWithoutThumb});

      final found = await loader().load(
        request(size: photoWithoutThumb.length),
        session: repository,
      );

      expect(found!.bytes.length, lessThan(photoWithoutThumb.length));
    });

    test('a file over the cap gets nothing, rather than stalling', () async {
      // Section 4.2's "for files under a size cap". A RAW file or a panorama
      // is not worth tens of megabytes for a 96 dp tile, and the honest
      // outcome is a type icon.
      final repository = serving({'a.jpg': photoWithoutThumb});

      final found = await loader(maxDecodeBytes: 1024)
          .load(request(size: photoWithoutThumb.length), session: repository);

      expect(found, isNull);
      // The head was still tried: it is cheap, and a huge RAW may well carry
      // an embedded thumbnail.
      expect(repository.ranges, hasLength(1));
    });

    test('something that is not an image at all yields null', () async {
      final text = Uint8List.fromList(List.filled(4096, 0x41));
      final repository = serving({'a.txt': text});

      final found = await loader().load(
        request(path: 'a.txt', size: text.length),
        session: repository,
      );

      expect(found, isNull);
    });
  });

  group('the cache', () {
    test('a second load reads no bytes at all', () async {
      final repository = serving({'a.jpg': photoWithThumb});
      final subject = loader();
      await subject.load(request(), session: repository);
      final after = repository.ranges.length;

      await subject.load(request(), session: repository);

      expect(repository.ranges, hasLength(after));
    });

    test('a cached thumbnail is served even on a metered network', () async {
      // It costs nothing. Refusing to show a picture already on disk because
      // of the network would be pointless.
      final repository = serving({'a.jpg': photoWithThumb});
      await loader().load(request(), session: repository);

      final found = await loader(metered: true)
          .load(request(), session: repository);

      expect(found, isNotNull);
    });

    test('a replaced file is refetched, not served stale', () async {
      final repository = serving({'a.jpg': photoWithThumb});
      final subject = loader();
      await subject.load(request(), session: repository);

      await subject.load(
        request(modified: _baseTime.add(const Duration(days: 60))),
        session: repository,
      );

      expect(repository.ranges.length, greaterThan(1));
    });
  });

  group('the policy gate', () {
    test('off means nothing is fetched', () async {
      final repository = serving({'a.jpg': photoWithThumb});

      final found = await loader(
        settings: const AppSettings(thumbnails: ThumbnailPolicy.off),
      ).load(request(), session: repository);

      expect(found, isNull);
      expect(repository.ranges, isEmpty);
    });

    test('unmetered-only fetches nothing on mobile data', () async {
      // Section 4.2's default, and the one that costs real money if it
      // regresses: a folder of 200 photos is hundreds of megabytes.
      final repository = serving({'a.jpg': photoWithThumb});

      // The default policy, stated by not overriding it.
      final found = await loader(metered: true)
          .load(request(), session: repository);

      expect(found, isNull);
      expect(repository.ranges, isEmpty);
    });

    test('unmetered-only does fetch on Wi-Fi', () async {
      final repository = serving({'a.jpg': photoWithThumb});

      // Unmetered is the loader helper's default.
      final found = await loader().load(request(), session: repository);

      expect(found, isNotNull);
    });

    test('always fetches on mobile data too', () async {
      final repository = serving({'a.jpg': photoWithThumb});

      final found = await loader(
        settings: const AppSettings(thumbnails: ThumbnailPolicy.always),
        metered: true,
      ).load(request(), session: repository);

      expect(found, isNotNull);
    });

    test('the default is unmetered-only, not always', () async {
      expect(const AppSettings().thumbnails, ThumbnailPolicy.unmeteredOnly);
    });
  });

  group('concurrency', () {
    test('no more than the limit run at once', () async {
      // Section 4.2's "at most 2-3". More connections to one consumer NAS
      // reliably makes it slower, and a grid can ask for sixty tiles in one
      // frame.
      final gate = Completer<void>();
      final files = {for (var i = 0; i < 12; i++) 'p$i.jpg': photoWithThumb};
      final repository = serving(files, gate: gate);
      // Three is the default, which is the figure under test.
      final subject = loader();

      final all = [
        for (var i = 0; i < 12; i++)
          subject.load(request(path: 'p$i.jpg'), session: repository),
      ];
      await pumpEventQueue();
      expect(repository.inFlight, 3);

      gate.complete();
      await Future.wait(all);

      expect(repository.peakInFlight, lessThanOrEqualTo(3));
    });

    test('a limit of one serialises them', () async {
      final gate = Completer<void>();
      final files = {for (var i = 0; i < 4; i++) 'p$i.jpg': photoWithThumb};
      final repository = serving(files, gate: gate);
      final subject = loader(maxConcurrent: 1);

      final all = [
        for (var i = 0; i < 4; i++)
          subject.load(request(path: 'p$i.jpg'), session: repository),
      ];
      await pumpEventQueue();
      expect(repository.inFlight, 1);

      gate.complete();
      await Future.wait(all);

      expect(repository.peakInFlight, 1);
    });

    test('every queued request eventually completes', () async {
      // A slot leak would leave a folder with permanently blank tiles, and
      // nothing on screen to say why.
      final files = {for (var i = 0; i < 20; i++) 'p$i.jpg': photoWithThumb};
      final repository = serving(files);
      final subject = loader(maxConcurrent: 2);

      final found = await Future.wait([
        for (var i = 0; i < 20; i++)
          subject.load(request(path: 'p$i.jpg'), session: repository),
      ]);

      expect(found.where((t) => t != null), hasLength(20));
    });

    test('two tiles for one file share a single fetch', () async {
      // A folder with duplicates, or a rebuild while a fetch is in flight.
      final repository = serving({'a.jpg': photoWithThumb});
      final subject = loader();

      final both = await Future.wait([
        subject.load(request(), session: repository),
        subject.load(request(), session: repository),
      ]);

      expect(both.every((t) => t != null), isTrue);
      expect(repository.ranges, hasLength(1));
    });
  });

  group('cancellation', () {
    test('a cancelled request returns null', () async {
      final repository = serving({'a.jpg': photoWithThumb});
      final cancel = CancelToken()..cancel();

      final found = await loader().load(
        request(),
        session: repository,
        cancel: cancel,
      );

      expect(found, isNull);
    });

    test('and does not read anything', () async {
      final repository = serving({'a.jpg': photoWithThumb});
      final cancel = CancelToken()..cancel();

      await loader().load(request(), session: repository, cancel: cancel);

      expect(repository.ranges, isEmpty);
    });

    test('one cancelled while queued never starts its read', () async {
      // Section 4.2's "cancel when the tile scrolls off-screen". The case
      // that matters is a fling: the tile is gone before its turn comes, and
      // without this the tiles now on screen wait behind it.
      final gate = Completer<void>();
      final files = {for (var i = 0; i < 6; i++) 'p$i.jpg': photoWithThumb};
      final repository = serving(files, gate: gate);
      final subject = loader(maxConcurrent: 1);
      final doomed = CancelToken();

      final first = subject.load(request(path: 'p0.jpg'), session: repository);
      final queued = subject.load(
        request(path: 'p5.jpg'),
        session: repository,
        cancel: doomed,
      );
      await pumpEventQueue();
      expect(repository.ranges, hasLength(1));

      doomed.cancel();
      gate.complete();

      expect(await queued, isNull);
      await first;
      expect(repository.ranges.map((r) => r.path), isNot(contains('p5.jpg')));
    });

    test('cancelling one does not starve the rest', () async {
      final gate = Completer<void>();
      final files = {for (var i = 0; i < 5; i++) 'p$i.jpg': photoWithThumb};
      final repository = serving(files, gate: gate);
      final subject = loader(maxConcurrent: 1);
      final doomed = CancelToken();

      final all = [
        subject.load(request(path: 'p0.jpg'), session: repository),
        subject.load(
          request(path: 'p1.jpg'),
          session: repository,
          cancel: doomed,
        ),
        subject.load(request(path: 'p2.jpg'), session: repository),
        subject.load(request(path: 'p3.jpg'), session: repository),
      ];
      await pumpEventQueue();
      doomed.cancel();
      gate.complete();

      final found = await Future.wait(all);

      expect(found[0], isNotNull);
      expect(found[1], isNull);
      expect(found[2], isNotNull);
      expect(found[3], isNotNull);
    });
  });

  group('failures are never fatal', () {
    // "No session for that server" is no longer representable here: the
    // session is a required argument, because the caller has just listed the
    // folder and so already holds one. The case where there is none belongs to
    // the tile, and is covered in thumbnail_image_test.dart.

    test('a read that throws yields null', () async {
      // A folder listing must keep working when a thumbnail cannot be had.
      final repository = serving(const {});

      final found = await loader().load(request(), session: repository);

      expect(found, isNull);
    });

    test('a zero-byte file yields null', () async {
      final repository = serving({'a.jpg': Uint8List(0)});

      final found = await loader().load(request(size: 0), session: repository);

      expect(found, isNull);
    });
  });
}

/// The request's base mtime, so a "replaced file" can be an offset from it.
final _baseTime = DateTime.utc(2026, 5, 2);

/// The head size, named so the test does not restate the constant.
abstract final class ExifThumbnailHeadBytes {
  static const int value = 128 * 1024;
}

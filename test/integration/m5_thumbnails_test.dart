// Section 4.2's thumbnails, against a real Samba server.
//
// The unit tests prove the parser and the pipeline over fakes. What only a
// real server can show is that the EXIF fast path works over SMB's actual
// read semantics: a 128 KiB range on a 280 KB file, over a connection that
// chunks as it pleases, has to produce the same bytes the parser was tested
// against -- and a file smaller than the range must not be an error.
@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/thumbnails/application/exif_thumbnail.dart';
import 'package:samba_go/features/thumbnails/application/network_cost.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_loader.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_store.dart';
import 'package:samba_go/features/thumbnails/domain/thumbnail_request.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import 'matrix.dart';

void main() {
  // No `TestWidgetsFlutterBinding.ensureInitialized()`: it installs an
  // `HttpOverrides` that answers every request with 400, which M4's proxy
  // tests were defeated by. Nothing here needs the binding -- and, measured
  // rather than assumed, `dart:ui`'s codec works without it under
  // `flutter test`, so the decode path is covered below as well as the EXIF
  // one.
  late Directory root;
  late DartSmb2Repository smb;
  late ThumbnailStore store;
  var connected = false;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('m5_thumbs');
    store = ThumbnailStore(directory: Directory('${root.path}/thumbs'));
    if (!await matrixReachable()) return;
    connected = true;
    smb = DartSmb2Repository(
      target: SmbTarget(
        host: matrixHost,
        share: 'public',
        port: matrixPort,
        username: matrixUser,
        password: matrixPassword,
      ),
    );
  });

  tearDown(() async {
    if (connected) {
      connected = false;
      await smb.disconnect();
    }
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  ThumbnailLoader loader({bool metered = false, int maxConcurrent = 3}) =>
      ThumbnailLoader(
        store: store,
        settings: () => const AppSettings(),
        networkCost: FixedNetworkCost(metered: metered),
        maxConcurrent: maxConcurrent,
      );

  /// Uploads [bytes] as [name] and returns the request identifying it.
  ///
  /// The size and mtime come from the server's own listing rather than from
  /// what was uploaded: section 4.2 keys the cache on what a listing reports,
  /// and a server that rounds an mtime would make a cache that keys on the
  /// local value miss every time.
  Future<ThumbnailRequest> upload(String name, Uint8List bytes) async {
    final local = File('${root.path}/$name')
      ..writeAsBytesSync(bytes, flush: true);
    final put = await smb.upload(
      local.path,
      SmbPath.parseOrThrow(name),
      conflict: ConflictPolicy.overwrite,
    );
    expect(put, isA<Ok<UploadReceipt>>());

    final listing = await smb.listDirectory(SmbPath.root);
    final entries = (listing as Ok<List<SmbEntry>>).value;
    final entry = entries.firstWhere((e) => e.name == name);
    return ThumbnailRequest(
      poolKey: 'matrix/public',
      path: SmbPath.parseOrThrow(name),
      size: entry.size,
      modified: entry.modified,
    );
  }

  Uint8List fixture(String name) =>
      File('test/fixtures/$name').readAsBytesSync();

  group('the EXIF fast path over SMB', () {
    matrixTest('extracts the thumbnail from a real photo', () async {
      final bytes = fixture('photo_with_thumb.jpg');
      final request = await upload('exif_photo.jpg', bytes);

      final found = await loader().load(request, session: smb);

      expect(found, isNotNull);
      expect(found!.source, ThumbnailSource.exif);
      // Orientation 6, as exiftool wrote it: the rotation survives the round
      // trip through SMB, which is the only thing that could have lost it.
      expect(found.quarterTurns, 1);
    });

    matrixTest('and the bytes are a decodable JPEG', () async {
      // The failure this catches is a short or misaligned read: SMB delivers
      // in chunks of its own choosing, and a loader that took the first chunk
      // for the whole range would produce plausible, undecodable bytes.
      final request = await upload(
        'exif_decodable.jpg',
        fixture('photo_with_thumb.jpg'),
      );

      final found = await loader().load(request, session: smb);

      expect(found!.bytes.sublist(0, 2), [0xFF, 0xD8]);
      expect(found.bytes.sublist(found.bytes.length - 2), [0xFF, 0xD9]);
    });

    matrixTest('it reads 128 KiB, not the 280 KB file', () async {
      // The whole economic case for this path, measured against a real
      // server rather than a fake that reports what it was asked.
      final bytes = fixture('photo_with_thumb.jpg');
      final request = await upload('exif_cheap.jpg', bytes);

      final head = <int>[];
      final stream = smb.openRead(
        request.path,
        length: ExifThumbnailReader.headBytes,
      );
      await stream.forEach(head.addAll);

      expect(bytes.length, greaterThan(ExifThumbnailReader.headBytes));
      expect(head, hasLength(ExifThumbnailReader.headBytes));
      expect(ExifThumbnailReader.read(Uint8List.fromList(head)), isNotNull);
    });

    matrixTest('a file smaller than the range is not an error', () async {
      // Asking for 128 KiB of a 1.9 KB file. Some servers answer a
      // past-the-end range with an error rather than a short read, which is
      // why the loader clamps the request to the file's size.
      final bytes = fixture('photo_without_thumb.jpg');
      final request = await upload('exif_small.jpg', bytes);

      final read = <int>[];
      await smb.openRead(request.path, length: 128 * 1024).forEach(read.addAll);

      expect(read, hasLength(bytes.length));
    });

    matrixTest(
      'a photo without one falls through to the decode path',
      () async {
        // The fast path declines and the slow one takes over, which is the
        // handover the two paths exist to make.
        final request = await upload(
          'exif_none.jpg',
          fixture('photo_without_thumb.jpg'),
        );

        final found = await loader().load(request, session: smb);

        expect(found, isNotNull);
        expect(found!.source, ThumbnailSource.decoded);
        // Zero, not the EXIF orientation: this path decodes the original, and
        // Flutter's decoder has already applied the tag.
        expect(found.quarterTurns, 0);
      },
    );

    matrixTest('a file over the decode cap gets nothing', () async {
      // Section 4.2's size cap, against a real file. The honest outcome is a
      // type icon, not a stalled tile.
      final request = await upload(
        'exif_huge.jpg',
        fixture('photo_without_thumb.jpg'),
      );
      final capped = ThumbnailLoader(
        store: store,
        settings: () => const AppSettings(),
        networkCost: const FixedNetworkCost(metered: false),
        maxDecodeBytes: 512,
      );

      final found = await capped.load(request, session: smb);

      expect(found, isNull);
    });
  });

  group("the cache, against the server's own metadata", () {
    matrixTest('a second load reads nothing from the server', () async {
      final request = await upload(
        'cache_hit.jpg',
        fixture('photo_with_thumb.jpg'),
      );
      final subject = loader();
      await subject.load(request, session: smb);

      // Disconnected, so a second fetch could not succeed even if it tried.
      await smb.disconnect();
      connected = false;
      final found = await subject.load(request, session: smb);

      expect(found, isNotNull);
      expect(found!.source, ThumbnailSource.exif);
    });

    matrixTest('replacing the file invalidates its thumbnail', () async {
      // Section 4.2's key includes size and mtime for exactly this. The
      // request is rebuilt from a fresh listing, which is what the browser
      // does, so the server's own mtime is what decides.
      final request = await upload(
        'cache_replaced.jpg',
        fixture('photo_with_thumb.jpg'),
      );
      await loader().load(request, session: smb);
      expect(await store.read(request), isNotNull);

      final replaced = await upload(
        'cache_replaced.jpg',
        fixture('photo_without_thumb.jpg'),
      );

      expect(replaced.size, isNot(request.size));
      expect(await store.read(replaced), isNull);
      // And the old entry is still there under its own key, which is what
      // makes this a cache and not a single slot.
      expect(await store.read(request), isNotNull);
    });
  });

  group('the limits hold against a real server', () {
    matrixTest('cancelling stops the read', () async {
      final request = await upload(
        'cancelled.jpg',
        fixture('photo_with_thumb.jpg'),
      );
      final cancel = CancelToken()..cancel();

      final found = await loader().load(request, session: smb, cancel: cancel);

      expect(found, isNull);
      expect(await store.read(request), isNull);
    });

    matrixTest(
      'a folder of photos stays within the concurrency limit',
      () async {
        // Twelve files, three at a time, over one real connection. The point is
        // that the limit does not deadlock against a server that serialises
        // reads on a single session -- which is what libsmb2 does.
        final bytes = fixture('photo_with_thumb.jpg');
        final requests = <ThumbnailRequest>[];
        for (var i = 0; i < 12; i++) {
          requests.add(await upload('grid_$i.jpg', bytes));
        }
        // Three is the default, and the figure under test.
        final subject = loader();

        final found = await Future.wait([
          for (final request in requests) subject.load(request, session: smb),
        ]);

        expect(found.where((t) => t != null), hasLength(12));
      },
    );

    matrixTest('a metered network fetches nothing', () async {
      final request = await upload(
        'metered.jpg',
        fixture('photo_with_thumb.jpg'),
      );

      final found = await loader(metered: true).load(request, session: smb);

      expect(found, isNull);
    });
  });

  group('what it costs (section 10.6)', () {
    // Printed, not asserted against a threshold. A timing assertion on shared
    // hardware is a flake generator; the figures go in the milestone report
    // and a human compares them with the budget. What *is* asserted is the
    // part that is a correctness claim rather than a speed one: that the head
    // read is a small fraction of the file and still yields the thumbnail.
    matrixTest('a thumbnail head is a fraction of the photo', () async {
      final bytes = fixture('photo_with_thumb.jpg');
      final request = await upload('bench_photo.jpg', bytes);

      final headWatch = Stopwatch()..start();
      final head = <int>[];
      await smb
          .openRead(request.path, length: ExifThumbnailReader.headBytes)
          .forEach(head.addAll);
      headWatch.stop();
      final thumb = ExifThumbnailReader.read(Uint8List.fromList(head));

      final wholeWatch = Stopwatch()..start();
      var whole = 0;
      await smb
          .openRead(request.path)
          .forEach((chunk) => whole += chunk.length);
      wholeWatch.stop();

      expect(whole, request.size);
      expect(thumb, isNotNull);
      expect(head.length, lessThan(request.size ~/ 2));

      final saved = 100 - head.length / request.size * 100;
      debugPrint(
        'M5 BENCH thumbnail: whole file ${request.size} B in '
        '${wholeWatch.elapsedMilliseconds} ms; head ${head.length} B in '
        '${headWatch.elapsedMilliseconds} ms; embedded thumbnail '
        '${thumb!.bytes.length} B at orientation ${thumb.orientation}; '
        '${saved.toStringAsFixed(1)} % of the file never read',
      );
    });

    matrixTest('and parsing it is not the expensive part', () async {
      // 200 parses, because one is below the clock's resolution. If parsing
      // were comparable to the network read, the head trick would be pointless
      // on a slow phone.
      final bytes = fixture('photo_with_thumb.jpg');
      final request = await upload('bench_parse.jpg', bytes);
      final head = <int>[];
      await smb
          .openRead(request.path, length: ExifThumbnailReader.headBytes)
          .forEach(head.addAll);
      final head8 = Uint8List.fromList(head);

      final watch = Stopwatch()..start();
      for (var i = 0; i < 200; i++) {
        ExifThumbnailReader.read(head8);
      }
      watch.stop();

      debugPrint(
        'M5 BENCH parse: '
        '${(watch.elapsedMicroseconds / 200).toStringAsFixed(1)} us per '
        'parse of a ${head8.length} B head',
      );
    });

    matrixTest('a full grid of tiles, end to end', () async {
      // Twelve photos is about one screen of a 3-wide grid. This is the
      // number that matters to a user: how long until the grid is populated,
      // with the loader's own concurrency limit of 3 in effect.
      final bytes = fixture('photo_with_thumb.jpg');
      final requests = <ThumbnailRequest>[];
      for (var i = 0; i < 12; i++) {
        requests.add(await upload('grid_$i.jpg', bytes));
      }
      final tiles = loader();

      final watch = Stopwatch()..start();
      final found = await Future.wait(
        requests.map((r) => tiles.load(r, session: smb)),
      );
      watch.stop();

      expect(found.whereType<Thumbnail>(), hasLength(12));
      debugPrint(
        'M5 BENCH grid: 12 tiles in ${watch.elapsedMilliseconds} ms '
        '(${(watch.elapsedMilliseconds / 12).toStringAsFixed(1)} ms each, '
        'concurrency 3)',
      );
    });
  });
}

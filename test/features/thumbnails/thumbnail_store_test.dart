// Section 4.2's "disk LRU cache keyed by (server, path, size, mtime)".
//
// The key is the part worth testing hardest. All four components have to
// matter: drop the server and two NASes collide, drop size or mtime and a
// replaced file keeps its old picture for ever -- which is the bug a user
// notices, because overwriting the file is the obvious way to fix a bad photo.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_store.dart';
import 'package:samba_go/features/thumbnails/domain/thumbnail_request.dart';
import 'package:samba_go/smb/smb_path.dart';

/// The request's base mtime, so a "replaced file" is an offset from it.
final _baseTime = DateTime.utc(2026, 5, 2, 11, 30);

void main() {
  late Directory root;
  late ThumbnailStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync('thumbs');
    store = ThumbnailStore(directory: root);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  ThumbnailRequest request({
    String poolKey = 'nas/photos',
    String path = 'holiday/IMG_0001.jpg',
    int size = 4_000_000,
    DateTime? modified,
  }) => ThumbnailRequest(
    poolKey: poolKey,
    path: SmbPath.parseOrThrow(path),
    size: size,
    modified: modified ?? _baseTime,
  );

  Thumbnail thumbnail({
    int byte = 0x41,
    int length = 64,
    ThumbnailSource source = ThumbnailSource.exif,
    int quarterTurns = 1,
  }) => Thumbnail(
    bytes: Uint8List.fromList(List.filled(length, byte)),
    source: source,
    quarterTurns: quarterTurns,
  );

  group('storing and reading back', () {
    test('a miss is null, not an error', () async {
      expect(await store.read(request()), isNull);
    });

    test('what went in comes out', () async {
      await store.write(request(), thumbnail());

      final found = await store.read(request());

      expect(found, isNotNull);
      expect(found!.bytes, hasLength(64));
      expect(found.bytes.first, 0x41);
    });

    test('the rotation survives the round trip', () async {
      // It cannot be recovered from the bytes: an extracted EXIF thumbnail is
      // a standalone JPEG with no orientation tag. Losing it on the way to
      // disk would put every portrait photo sideways on the second visit but
      // not the first -- which is a maddening bug to be handed.
      await store.write(request(), thumbnail(quarterTurns: 3));

      expect((await store.read(request()))!.quarterTurns, 3);
    });

    test('and so does the source', () async {
      await store.write(
        request(),
        thumbnail(source: ThumbnailSource.decoded, quarterTurns: 0),
      );

      expect((await store.read(request()))!.source, ThumbnailSource.decoded);
    });

    test('the directory is created if it is missing', () async {
      // The OS may clear a cache directory at any moment, including between
      // one tile and the next.
      root.deleteSync(recursive: true);

      await store.write(request(), thumbnail());

      expect(await store.read(request()), isNotNull);
    });
  });

  group('the key', () {
    test('a different server is a different entry', () async {
      await store.write(request(), thumbnail());

      expect(await store.read(request(poolKey: 'other/photos')), isNull);
    });

    test('a different path is a different entry', () async {
      await store.write(request(), thumbnail());

      expect(await store.read(request(path: 'holiday/IMG_0002.jpg')), isNull);
    });

    test('a changed size is a different entry', () async {
      await store.write(request(), thumbnail());

      expect(await store.read(request(size: 4_000_001)), isNull);
    });

    test('a changed mtime is a different entry', () async {
      // The one that matters most in practice. A user who replaces a photo
      // and sees the old thumbnail concludes the app is broken, and they are
      // not wrong.
      await store.write(request(), thumbnail());

      expect(
        await store.read(
          request(modified: _baseTime.add(const Duration(days: 30))),
        ),
        isNull,
      );
    });

    test('the same four components are a hit', () async {
      await store.write(request(), thumbnail());

      expect(await store.read(request()), isNotNull);
    });
  });

  group('corruption', () {
    test('a truncated entry is discarded rather than served', () async {
      // What a process killed mid-write leaves behind. Serving it hands
      // `Image.memory` bytes it cannot decode, which renders as a broken
      // tile that never fixes itself.
      await store.write(request(), thumbnail());
      store.fileFor(request()).writeAsBytesSync(Uint8List(1));

      expect(await store.read(request()), isNull);
    });

    test('and the file is removed, so the next visit regenerates', () async {
      await store.write(request(), thumbnail());
      store.fileFor(request()).writeAsBytesSync(Uint8List(1));

      await store.read(request());

      expect(store.fileFor(request()).existsSync(), isFalse);
    });

    test('an empty file is discarded', () async {
      await store.write(request(), thumbnail());
      store.fileFor(request()).writeAsBytesSync(Uint8List(0));

      expect(await store.read(request()), isNull);
    });

    test('a write is atomic, leaving no half-file to be read', () async {
      await store.write(request(), thumbnail());

      // No stray `.part` left behind: the write renames into place.
      expect(root.listSync().where((e) => e.path.endsWith('.part')), isEmpty);
    });
  });

  group('the LRU bound', () {
    test('nothing is evicted under the cap', () async {
      final small = ThumbnailStore(directory: root, maxBytes: 1024 * 1024);

      await small.write(request(), thumbnail());

      expect(await small.read(request()), isNotNull);
    });

    test('the cache is brought back under its cap', () async {
      final tiny = ThumbnailStore(directory: root, maxBytes: 300);

      for (var i = 0; i < 6; i++) {
        await tiny.write(
          request(path: 'holiday/IMG_000$i.jpg'),
          thumbnail(length: 100),
        );
      }

      expect(await tiny.sizeBytes(), lessThanOrEqualTo(300));
    });

    test('the least recently used goes first', () async {
      final tiny = ThumbnailStore(directory: root, maxBytes: 250);
      final first = request(path: 'a.jpg');
      final second = request(path: 'b.jpg');
      await tiny.write(first, thumbnail(length: 100));
      await tiny.write(second, thumbnail(length: 100));

      // Reading `first` makes `second` the oldest. The sleep is needed
      // because access times have one-second granularity on some
      // filesystems, and without it the order is undefined rather than wrong.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await tiny.read(first);
      await tiny.write(request(path: 'c.jpg'), thumbnail(length: 100));

      expect(await tiny.read(first), isNotNull);
      expect(await tiny.read(second), isNull);
    });

    test('a cap smaller than one entry does not loop for ever', () async {
      final absurd = ThumbnailStore(directory: root, maxBytes: 1);

      await absurd.write(request(), thumbnail(length: 100));

      expect(await absurd.sizeBytes(), 0);
    });
  });

  group('clearing', () {
    test('removes everything', () async {
      await store.write(request(), thumbnail());
      await store.write(request(path: 'b.jpg'), thumbnail());

      await store.clear();

      expect(await store.sizeBytes(), 0);
      expect(await store.read(request()), isNull);
    });

    test('an absent directory is not an error', () async {
      root.deleteSync(recursive: true);

      await expectLater(store.clear(), completes);
      expect(await store.sizeBytes(), 0);
    });
  });
}

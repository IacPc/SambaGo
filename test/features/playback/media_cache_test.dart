// Section 4.4.3's LRU cache: "LRU with a size cap (default 500 MB,
// configurable) and 'Clear cache' in settings."
//
// The interesting parts are the key, which has to make a file changed on the
// server a miss rather than a stale hit, and eviction order, which has to be
// by last *use* and not by last write.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/smb/smb_path.dart';

void main() {
  late Directory root;
  late MediaCache cache;

  setUp(() {
    root = Directory.systemTemp.createTempSync('media_cache');
    cache = MediaCache(directory: root, maxBytes: 1000);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  final modified = DateTime.utc(2026, 3, 4);

  File write(String name, {int size = 100, DateTime? accessed}) {
    final file = File('${root.path}/$name')
      ..writeAsBytesSync(List.filled(size, 0x41));
    if (accessed != null) file.setLastAccessedSync(accessed);
    return file;
  }

  String key({
    String path = 'films/clip.jpg',
    int size = 100,
    DateTime? when,
    String poolKey = 'host/share',
  }) => cache.keyFor(
    poolKey: poolKey,
    path: SmbPath.parseOrThrow(path),
    size: size,
    modified: when ?? modified,
  );

  group('the key', () {
    test('keeps the extension, because the receiving app sniffs it', () {
      expect(key(), endsWith('.jpg'));
    });

    test('two files of the same name in different folders differ', () {
      expect(key(path: 'a/photo.jpg'), isNot(key(path: 'b/photo.jpg')));
    });

    test('a different size is a different file', () {
      expect(key(), isNot(key(size: 200)));
    });

    test('a changed mtime is a different file', () {
      // The point: a file edited on the server must be a miss, not a stale
      // hit showing yesterday's image.
      expect(
        key(when: DateTime.utc(2026)),
        isNot(key(when: DateTime.utc(2027))),
      );
    });

    test('the same server share is the same file', () {
      expect(key(), key());
    });

    test('two servers holding the same path differ', () {
      expect(key(poolKey: 'a/media'), isNot(key(poolKey: 'b/media')));
    });

    test('a path too long for a filename still yields a usable name', () {
      final deep = List.filled(40, 'directory-with-a-long-name').join('/');
      final name = key(path: '$deep/file.jpg');

      // Every filesystem Android and iOS ship caps a component at 255 bytes.
      expect(name.length, lessThan(255));
    });
  });

  group('lookup', () {
    test('misses when nothing is cached', () async {
      expect(
        await cache.lookup(
          poolKey: 'host/share',
          path: SmbPath.parseOrThrow('a.jpg'),
          size: 100,
          modified: modified,
        ),
        isNull,
      );
    });

    test('hits a file written under the right key', () async {
      write(key(path: 'a.jpg'));

      final hit = await cache.lookup(
        poolKey: 'host/share',
        path: SmbPath.parseOrThrow('a.jpg'),
        size: 100,
        modified: modified,
      );

      expect(hit, isNotNull);
      expect(hit!.sizeBytes, 100);
    });

    test('a short file is discarded rather than served', () async {
      // What a process killed mid-fetch leaves behind. Serving it would show
      // a truncated image, which looks like a corrupt file on the server.
      write(key(path: 'a.jpg'), size: 40);

      final hit = await cache.lookup(
        poolKey: 'host/share',
        path: SmbPath.parseOrThrow('a.jpg'),
        size: 100,
        modified: modified,
      );

      expect(hit, isNull);
      expect(File('${root.path}/${key(path: 'a.jpg')}').existsSync(), isFalse);
    });

    test('a hit counts as use, so reopening keeps a file alive', () async {
      final old = DateTime.now().subtract(const Duration(days: 30));
      final file = write(key(path: 'a.jpg'), accessed: old);

      await cache.lookup(
        poolKey: 'host/share',
        path: SmbPath.parseOrThrow('a.jpg'),
        size: 100,
        modified: modified,
      );

      expect(file.statSync().accessed.isAfter(old), isTrue);
    });
  });

  group('eviction', () {
    test('does nothing while under the cap', () async {
      write('a', size: 400);
      write('b', size: 400);

      expect(await cache.evict(), isEmpty);
      expect(await cache.sizeBytes(), 800);
    });

    test('removes the least recently used first', () async {
      final now = DateTime.now();
      write('old', size: 600, accessed: now.subtract(const Duration(days: 2)));
      write('new', size: 600, accessed: now);

      final removed = await cache.evict();

      expect(removed, ['old']);
      expect(File('${root.path}/new').existsSync(), isTrue);
    });

    test('keeps removing until it is within the cap', () async {
      final now = DateTime.now();
      for (var i = 0; i < 5; i++) {
        write('f$i', size: 400, accessed: now.subtract(Duration(days: 5 - i)));
      }

      await cache.evict();

      expect(await cache.sizeBytes(), lessThanOrEqualTo(1000));
      // The two newest survive: 2 x 400 fits, 3 x 400 does not.
      expect(File('${root.path}/f4').existsSync(), isTrue);
      expect(File('${root.path}/f3').existsSync(), isTrue);
      expect(File('${root.path}/f0').existsSync(), isFalse);
    });

    test('never evicts an unfinished download', () async {
      // A `.part` belongs to whoever is writing it. Evicting it would make
      // the fetch fail halfway with a file-not-found.
      final now = DateTime.now();
      write(
        'fetching.part',
        size: 900,
        accessed: now.subtract(const Duration(days: 9)),
      );
      write('kept', size: 900, accessed: now);

      await cache.evict();

      expect(File('${root.path}/fetching.part').existsSync(), isTrue);
    });

    test('a single file larger than the cap is still removed', () async {
      // Otherwise one oversized entry pins the cache above its cap for ever.
      write('huge', size: 5000);

      await cache.evict();

      expect(await cache.sizeBytes(), 0);
    });
  });

  group('size and clearing', () {
    test('reports what it holds, ignoring part files', () async {
      write('a');
      write('b.part', size: 900);

      expect(await cache.sizeBytes(), 100);
    });

    test('a missing directory is empty, not an error', () async {
      root.deleteSync(recursive: true);

      expect(await cache.sizeBytes(), 0);
      expect(await cache.evict(), isEmpty);
    });

    test('clear removes everything and says how much it freed', () async {
      write('a');
      write('b', size: 250);

      expect(await cache.clear(), 350);
      expect(await cache.sizeBytes(), 0);
    });
  });

  group('the default cap', () {
    test("is section 4.4.3's 500 MB", () {
      expect(MediaCache.defaultMaxBytes, 500 * 1024 * 1024);
      expect(MediaCache(directory: root).maxBytes, 500 * 1024 * 1024);
    });
  });
}

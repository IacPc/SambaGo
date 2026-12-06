import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/streaming/chunk_cache.dart';

Uint8List bytes(int length, [int fill = 7]) =>
    Uint8List(length)..fillRange(0, length, fill);

void main() {
  group('ChunkCache', () {
    test('stores and returns a chunk', () {
      final cache = ChunkCache(maxBytes: 1024, chunkSize: 256)
        ..put('a', 0, bytes(256));
      expect(cache.get('a', 0), hasLength(256));
      expect(cache.stats.hits, 1);
      expect(cache.byteCount, 256);
    });

    test('a miss is reported as such', () {
      final cache = ChunkCache(maxBytes: 1024, chunkSize: 256);
      expect(cache.get('a', 0), isNull);
      expect(cache.stats.misses, 1);
    });

    test('evicts the least recently used chunk to stay in budget', () {
      final cache = ChunkCache(maxBytes: 512, chunkSize: 256)
        ..put('a', 0, bytes(256))
        ..put('a', 1, bytes(256));
      expect(cache.byteCount, 512);

      // Touch chunk 0 so chunk 1 becomes the least recently used.
      cache
        ..get('a', 0)
        ..put('a', 2, bytes(256));

      expect(cache.byteCount, 512);
      expect(cache.get('a', 0), isNotNull, reason: 'recently used');
      expect(cache.get('a', 1), isNull, reason: 'evicted');
      expect(cache.get('a', 2), isNotNull);
      expect(cache.stats.evictions, 1);
    });

    test('never exceeds its byte budget', () {
      final cache = ChunkCache(maxBytes: 1000, chunkSize: 256);
      for (var i = 0; i < 50; i++) {
        cache.put('a', i, bytes(256));
      }
      expect(cache.byteCount, lessThanOrEqualTo(1000));
    });

    test('a chunk larger than the whole budget is dropped, not stored', () {
      // Otherwise one oversized chunk would evict the entire cache on every
      // write and then not even be usable.
      final cache = ChunkCache(maxBytes: 100, chunkSize: 256)
        ..put('a', 0, bytes(256));
      expect(cache.length, 0);
      expect(cache.byteCount, 0);
    });

    test('an empty chunk is ignored', () {
      final cache = ChunkCache()..put('a', 0, Uint8List(0));
      expect(cache.length, 0);
    });

    test('re-putting a chunk does not double-count its bytes', () {
      final cache = ChunkCache(maxBytes: 1024, chunkSize: 256)
        ..put('a', 0, bytes(256))
        ..put('a', 0, bytes(256));
      expect(cache.byteCount, 256);
      expect(cache.length, 1);
    });

    test('resources are isolated from each other', () {
      final cache = ChunkCache(maxBytes: 4096, chunkSize: 256)
        ..put('a', 0, bytes(256, 1))
        ..put('b', 0, bytes(256, 2));
      expect(cache.get('a', 0)!.first, 1);
      expect(cache.get('b', 0)!.first, 2);
    });

    test('evictResource drops only that resource', () {
      final cache = ChunkCache(maxBytes: 4096, chunkSize: 256)
        ..put('a', 0, bytes(256))
        ..put('a', 1, bytes(256))
        ..put('b', 0, bytes(256))
        ..evictResource('a');
      expect(cache.get('a', 0), isNull);
      expect(cache.get('a', 1), isNull);
      expect(cache.get('b', 0), isNotNull);
      expect(cache.byteCount, 256);
    });

    test('chunk arithmetic aligns offsets', () {
      final cache = ChunkCache(chunkSize: 512);
      expect(cache.chunkIndexOf(0), 0);
      expect(cache.chunkIndexOf(511), 0);
      expect(cache.chunkIndexOf(512), 1);
      expect(cache.chunkIndexOf(1023), 1);
      expect(cache.chunkStartOf(0), 0);
      expect(cache.chunkStartOf(3), 1536);
    });
  });

  group('readRange', () {
    test('serves a range inside one chunk', () {
      final chunk = Uint8List.fromList(List.generate(256, (i) => i % 256));
      final cache = ChunkCache(maxBytes: 4096, chunkSize: 256)
        ..put('a', 0, chunk);
      final slice = cache.readRange('a', 10, 5);
      expect(slice, [10, 11, 12, 13, 14]);
    });

    test('stitches a range spanning several chunks', () {
      final cache = ChunkCache(maxBytes: 4096, chunkSize: 4)
        ..put('a', 0, Uint8List.fromList([0, 1, 2, 3]))
        ..put('a', 1, Uint8List.fromList([4, 5, 6, 7]))
        ..put('a', 2, Uint8List.fromList([8, 9, 10, 11]));
      expect(cache.readRange('a', 2, 8), [2, 3, 4, 5, 6, 7, 8, 9]);
    });

    test('returns null when any chunk the range touches is missing', () {
      final cache = ChunkCache(maxBytes: 4096, chunkSize: 4)
        ..put('a', 0, Uint8List.fromList([0, 1, 2, 3]))
        ..put('a', 2, Uint8List.fromList([8, 9, 10, 11]));
      expect(cache.readRange('a', 2, 8), isNull, reason: 'chunk 1 is absent');
    });

    test('returns null when a short cached chunk does not cover the range',
        () {
      // A truncated final chunk must not be stitched as if it were full.
      final cache = ChunkCache(maxBytes: 4096, chunkSize: 4)
        ..put('a', 0, Uint8List.fromList([0, 1]));
      expect(cache.readRange('a', 0, 4), isNull);
    });

    test('a zero or negative length is not a hit', () {
      final cache = ChunkCache(maxBytes: 4096, chunkSize: 4)
        ..put('a', 0, Uint8List.fromList([0, 1, 2, 3]));
      expect(cache.readRange('a', 0, 0), isNull);
      expect(cache.readRange('a', 0, -1), isNull);
    });

    test('a hit keeps every chunk it used warm', () {
      final cache = ChunkCache(maxBytes: 12, chunkSize: 4)
        ..put('a', 0, Uint8List.fromList([0, 1, 2, 3]))
        ..put('a', 1, Uint8List.fromList([4, 5, 6, 7]))
        ..put('a', 2, Uint8List.fromList([8, 9, 10, 11]))
        // Read across chunks 0 and 1, then add a chunk forcing an eviction.
        ..readRange('a', 0, 8)
        ..put('a', 3, Uint8List.fromList([12, 13, 14, 15]));
      // Chunk 2 was the only one not touched, so it is the one that went.
      expect(cache.get('a', 2), isNull);
      expect(cache.get('a', 0), isNotNull);
      expect(cache.get('a', 1), isNotNull);
    });
  });

  group('stats', () {
    test('hit rate is zero before any lookup', () {
      expect(ChunkCache().stats.hitRate, 0);
    });

    test('hit rate reflects hits and misses', () {
      final cache = ChunkCache(maxBytes: 1024, chunkSize: 4)
        ..put('a', 0, bytes(4))
        ..get('a', 0)
        ..get('a', 1);
      expect(cache.stats.hits, 1);
      expect(cache.stats.misses, 1);
      expect(cache.stats.hitRate, 0.5);
    });
  });

  test('clear empties the cache', () {
    final cache = ChunkCache(maxBytes: 1024, chunkSize: 4)
      ..put('a', 0, bytes(4))
      ..clear();
    expect(cache.length, 0);
    expect(cache.byteCount, 0);
  });
}

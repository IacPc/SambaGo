/// A bounded LRU cache of aligned file chunks.
///
/// Section 4.4.1 asks for "a small per-file read-ahead/LRU chunk cache (8-32
/// MiB) to absorb repeated and overlapping ranges and the head/tail probes".
/// Those probes are the reason this exists: AVPlayer opens a file with
/// `Range: bytes=0-1`, then jumps to the end to find an MP4 `moov` atom, then
/// comes back to the start. Without a cache each of those is a fresh SMB
/// round trip to bytes the server has already sent.
///
/// The cache is keyed by (resource id, chunk index) and is capped in bytes,
/// never in entries, because a cap in entries would let a large chunk size
/// blow the memory budget.
library;

import 'dart:collection';
import 'dart:typed_data';

/// How many bytes a cache holds and how it is behaving, for diagnostics.
class ChunkCacheStats {
  /// Creates zeroed statistics.
  new();

  /// How many lookups found their chunk.
  int hits = 0;

  /// How many lookups had to go to the server.
  int misses = 0;

  /// How many chunks were dropped to stay within the budget.
  int evictions = 0;

  /// The hit rate so far, or 0 when nothing has been looked up.
  double get hitRate {
    final total = hits + misses;
    return total == 0 ? 0 : hits / total;
  }

  @override
  String toString() => 'ChunkCacheStats(hits: $hits, misses: $misses, '
      'evictions: $evictions, rate: ${(hitRate * 100).toStringAsFixed(1)}%)';
}

/// A byte-capped LRU cache of fixed-size, offset-aligned chunks.
class ChunkCache {
  /// Creates a cache holding at most [maxBytes], in chunks of [chunkSize].
  new({
    this.maxBytes = defaultMaxBytes,
    this.chunkSize = defaultChunkSize,
  })  : assert(maxBytes > 0, 'the cache needs a positive budget'),
        assert(chunkSize > 0, 'chunks must have a positive size');

  /// The default budget: 16 MiB, the middle of the range the spec gives.
  static const int defaultMaxBytes = 16 * 1024 * 1024;

  /// The default chunk size: 512 KiB, the floor of the spec's 512 KiB-2 MiB.
  ///
  /// A smaller chunk makes the head/tail probes cheap to cache; the bulk
  /// sequential path does not go through the cache chunk by chunk, so a large
  /// chunk buys it nothing.
  static const int defaultChunkSize = 512 * 1024;

  /// The cache's budget in bytes.
  final int maxBytes;

  /// The size every cached chunk is aligned to.
  final int chunkSize;

  /// Counters for the diagnostics screen.
  final ChunkCacheStats stats = ChunkCacheStats();

  // A LinkedHashMap preserves insertion order, so re-inserting on access
  // makes the first key the least recently used.
  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  var _bytes = 0;

  /// How many bytes the cache currently holds.
  int get byteCount => _bytes;

  /// How many chunks the cache currently holds.
  int get length => _entries.length;

  /// The chunk index that contains [offset].
  int chunkIndexOf(int offset) => offset ~/ chunkSize;

  /// The offset at which chunk [index] starts.
  int chunkStartOf(int index) => index * chunkSize;

  static String _key(String resourceId, int index) => '$resourceId#$index';

  /// The cached chunk [index] of [resourceId], or `null`.
  ///
  /// A hit moves the chunk to the most-recently-used end.
  Uint8List? get(String resourceId, int index) {
    final key = _key(resourceId, index);
    final found = _entries.remove(key);
    if (found == null) {
      stats.misses++;
      return null;
    }
    _entries[key] = found;
    stats.hits++;
    return found;
  }

  /// Stores [chunk] as chunk [index] of [resourceId].
  ///
  /// A chunk larger than the whole budget is dropped rather than stored, so
  /// a misconfigured chunk size cannot evict the entire cache on every write.
  void put(String resourceId, int index, Uint8List chunk) {
    if (chunk.isEmpty || chunk.length > maxBytes) return;
    final key = _key(resourceId, index);
    final previous = _entries.remove(key);
    if (previous != null) _bytes -= previous.length;
    _entries[key] = chunk;
    _bytes += chunk.length;
    _evictToFit();
  }

  void _evictToFit() {
    while (_bytes > maxBytes && _entries.isNotEmpty) {
      final oldest = _entries.keys.first;
      final removed = _entries.remove(oldest);
      if (removed != null) {
        _bytes -= removed.length;
        stats.evictions++;
      }
    }
  }

  /// Serves [length] bytes from [offset] of [resourceId] entirely from cache.
  ///
  /// Returns `null` when any chunk the range touches is missing, so the caller
  /// can fall back to one SMB read for the whole range rather than stitching
  /// a request per hole.
  Uint8List? readRange(String resourceId, int offset, int length) {
    if (length <= 0) return null;
    final firstIndex = chunkIndexOf(offset);
    final lastIndex = chunkIndexOf(offset + length - 1);
    final pieces = <Uint8List>[];
    for (var index = firstIndex; index <= lastIndex; index++) {
      final chunk = _entries[_key(resourceId, index)];
      if (chunk == null) {
        stats.misses++;
        return null;
      }
      final chunkStart = chunkStartOf(index);
      final from = index == firstIndex ? offset - chunkStart : 0;
      final to = index == lastIndex
          ? (offset + length) - chunkStart
          : chunk.length;
      if (to > chunk.length) {
        // The cached chunk is short (end of file) and does not cover the
        // range, so this is not a hit after all.
        stats.misses++;
        return null;
      }
      pieces.add(Uint8List.sublistView(chunk, from, to));
    }
    // Touch every chunk the range used so a repeated probe keeps them warm.
    for (var index = firstIndex; index <= lastIndex; index++) {
      final key = _key(resourceId, index);
      final chunk = _entries.remove(key);
      if (chunk != null) _entries[key] = chunk;
    }
    stats.hits++;
    if (pieces.length == 1) return pieces.single;
    final result = Uint8List(length);
    var written = 0;
    for (final piece in pieces) {
      result.setRange(written, written + piece.length, piece);
      written += piece.length;
    }
    return result;
  }

  /// Drops every chunk belonging to [resourceId].
  void evictResource(String resourceId) {
    final prefix = '$resourceId#';
    final doomed =
        _entries.keys.where((k) => k.startsWith(prefix)).toList();
    for (final key in doomed) {
      final removed = _entries.remove(key);
      if (removed != null) _bytes -= removed.length;
    }
  }

  /// Drops everything.
  void clear() {
    _entries.clear();
    _bytes = 0;
  }
}

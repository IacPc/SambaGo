// Section 4.2 requires a per-path listing cache with a TTL, invalidated after
// a mutation. Each of those three words is load-bearing and tested here.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/browser/data/listing_cache.dart';
import 'package:samba_go/smb/smb_entry.dart';

SmbEntry entry(String name) => SmbEntry(
  name: name,
  type: SmbEntryType.file,
  size: 1,
  modified: DateTime.utc(2026),
);

ListingKey key(String path, {String pool = 'nas:445/media'}) =>
    ListingKey(poolKey: pool, path: path);

void main() {
  late DateTime now;
  ListingCache build({
    Duration ttl = const Duration(seconds: 30),
    int maxEntries = 32,
  }) => ListingCache(ttl: ttl, maxEntries: maxEntries, clock: () => now);

  setUp(() => now = DateTime.utc(2026, 6, 1, 12));

  test('returns what was put in', () {
    final cache = build()..put(key('films'), [entry('a.mp4')]);
    expect(cache.get(key('films')), hasLength(1));
  });

  test('misses for a path that was never cached', () {
    expect(build().get(key('films')), isNull);
  });

  test('keys on the share as well as the path', () {
    // Two servers can both have a `films` folder, and serving one's listing
    // for the other would be a silent, convincing lie.
    final cache = build()
      ..put(key('films', pool: 'a:445/media'), [entry('a.mp4')]);
    expect(cache.get(key('films', pool: 'b:445/media')), isNull);
  });

  test('treats NFC and NFD spellings of a path as the same directory', () {
    final cache = build()..put(key('città'), [entry('a.txt')]);
    expect(cache.get(key('città')), hasLength(1));
  });

  group('TTL', () {
    test('serves a listing inside the TTL', () {
      final cache = build()..put(key('films'), [entry('a.mp4')]);
      now = now.add(const Duration(seconds: 29));
      expect(cache.get(key('films')), isNotNull);
    });

    test('refuses a listing once the TTL has elapsed', () {
      // A share is not ours alone: another client can add a file at any
      // moment, so a listing is only ever a recent observation.
      final cache = build()..put(key('films'), [entry('a.mp4')]);
      now = now.add(const Duration(seconds: 30));
      expect(cache.get(key('films')), isNull);
    });

    test('drops a stale entry rather than leaving it to be evicted', () {
      // Otherwise a cache full of expired listings pushes out the one
      // listing still worth keeping.
      final cache = build(ttl: const Duration(seconds: 1))
        ..put(key('films'), [entry('a.mp4')]);
      now = now.add(const Duration(seconds: 5));
      expect(cache.get(key('films')), isNull);
      expect(cache.length, 0);
    });
  });

  group('bounded size', () {
    test('evicts the least recently used past maxEntries', () {
      // A listing can hold 10,000 entries, so an unbounded cache of them is
      // a leak that only shows up for the users with the biggest shares.
      final cache = build(maxEntries: 3);
      for (final path in ['a', 'b', 'c']) {
        cache.put(key(path), [entry('$path.txt')]);
      }
      cache
        // Reading 'a' makes it most recently used, so 'b' is evicted next.
        ..get(key('a'))
        ..put(key('d'), [entry('d.txt')]);

      expect(cache.length, 3);
      expect(cache.get(key('b')), isNull, reason: 'least recently used');
      expect(cache.get(key('a')), isNotNull);
      expect(cache.get(key('c')), isNotNull);
      expect(cache.get(key('d')), isNotNull);
    });

    test('re-putting a path does not grow the cache', () {
      final cache = build(maxEntries: 3)
        ..put(key('a'), [entry('1.txt')])
        ..put(key('a'), [entry('2.txt')]);
      expect(cache.length, 1);
    });
  });

  group('invalidation', () {
    test('forgets one path', () {
      final cache = build()
        ..put(key('a'), [entry('1.txt')])
        ..put(key('b'), [entry('2.txt')])
        ..invalidate(key('a'));
      expect(cache.get(key('a')), isNull);
      expect(cache.get(key('b')), isNotNull);
    });

    test('invalidateWithParent forgets the directory and its parent', () {
      // Creating a folder changes the listing of its *parent*. Invalidating
      // only the path operated on leaves the user looking at a stale parent
      // with no sign of what just happened.
      final cache = build()
        ..put(key('films'), [entry('x.mp4')])
        ..put(key('films/2026'), [entry('y.mp4')])
        ..invalidateWithParent(key('films/2026'));
      expect(cache.get(key('films/2026')), isNull);
      expect(cache.get(key('films')), isNull);
    });

    test('invalidateWithParent copes with the share root, which has none', () {
      final cache = build()..put(key(''), [entry('x.mp4')]);
      expect(() => cache.invalidateWithParent(key('')), returnsNormally);
      expect(cache.get(key('')), isNull);
    });

    test('invalidateShare forgets every path on one share only', () {
      final cache = build()
        ..put(key('a'), [entry('1.txt')])
        ..put(key('b'), [entry('2.txt')])
        ..put(key('a', pool: 'nas:445/backup'), [entry('3.txt')])
        ..invalidateShare('nas:445/media');
      expect(cache.length, 1);
      expect(cache.get(key('a', pool: 'nas:445/backup')), isNotNull);
    });

    test('clear forgets everything', () {
      final cache = build()
        ..put(key('a'), [entry('1.txt')])
        ..clear();
      expect(cache.length, 0);
    });
  });

  test('a cached listing cannot be mutated by its caller', () {
    // The cache hands the same list to every reader, so a caller that sorted
    // it in place would corrupt what the next reader sees.
    final cache = build();
    final original = [entry('a.txt')];
    cache.put(key('films'), original);
    final fetched = cache.get(key('films'))!;
    expect(() => fetched.add(entry('b.txt')), throwsUnsupportedError);
  });
}

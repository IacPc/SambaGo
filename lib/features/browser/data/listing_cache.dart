/// A short-lived cache of directory listings, keyed by share and path.
library;

import 'package:meta/meta.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Identifies one directory on one share of one server.
///
/// The server part is the pool key rather than the profile id, so that two
/// profiles pointing at the same host and share share a cache entry instead
/// of each paying for its own listing.
@immutable
final class ListingKey {
  /// Creates a key.
  const new({required this.poolKey, required this.path});

  /// `host:port/share`, as [SmbTarget.poolKey] spells it.
  final String poolKey;

  /// The directory within the share.
  final String path;

  @override
  bool operator ==(Object other) =>
      other is ListingKey &&
      other.poolKey == poolKey &&
      SmbPath.normalizeName(other.path) == SmbPath.normalizeName(path);

  @override
  int get hashCode => Object.hash(poolKey, SmbPath.normalizeName(path));

  @override
  String toString() => 'ListingKey($poolKey, <path>)';
}

/// One cached listing and when it was taken.
@immutable
final class CachedListing {
  /// Creates a cached listing.
  const new({required this.entries, required this.fetchedAt});

  /// The entries the server returned, in server order.
  final List<SmbEntry> entries;

  /// When the listing was fetched.
  final DateTime fetchedAt;

  /// Whether this listing is older than [ttl] as of [now].
  bool isStaleAt(DateTime now, Duration ttl) =>
      now.difference(fetchedAt) >= ttl;
}

/// Caches directory listings for a short time.
///
/// Section 4.2 requires "a per-path listing cache with TTL, invalidated after
/// any mutation". The TTL is what makes it honest: a share is not ours alone,
/// and another client can add a file at any moment, so a listing is only ever
/// a recent observation. Short enough that going back a level feels instant,
/// short enough that nobody is looking at minute-old data.
///
/// Going *back* is the case this exists for. Re-listing a parent the user just
/// came from is the most common request a browser makes and the one where a
/// round trip is most obvious, because the user already knows what is there.
class ListingCache {
  /// Creates a cache holding at most [maxEntries] listings for [ttl] each.
  new({
    this.ttl = const Duration(seconds: 30),
    this.maxEntries = 32,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// How long a listing may be served after it was fetched.
  final Duration ttl;

  /// How many directories to remember.
  ///
  /// Bounded because a listing can hold 10,000 entries: an unbounded cache of
  /// those is a memory leak that only shows up for the users with the biggest
  /// shares. Least-recently-used is evicted first.
  final int maxEntries;

  final DateTime Function() _clock;

  /// Insertion-ordered, which `LinkedHashMap` guarantees, so the first key is
  /// the least recently used once every read re-inserts.
  final Map<ListingKey, CachedListing> _entries = <ListingKey, CachedListing>{};

  /// How many listings are held. For diagnostics and tests.
  int get length => _entries.length;

  /// The cached entries for [key], or `null` when absent or stale.
  ///
  /// A stale entry is removed on the way out rather than left to the next
  /// eviction, so that a cache full of expired listings does not push out the
  /// one listing still worth keeping.
  List<SmbEntry>? get(ListingKey key) {
    final hit = _entries.remove(key);
    if (hit == null) return null;
    if (hit.isStaleAt(_clock(), ttl)) return null;
    // Re-inserted, which moves it to the end and makes it most-recently-used.
    _entries[key] = hit;
    return hit.entries;
  }

  /// Stores [entries] for [key].
  void put(ListingKey key, List<SmbEntry> entries) {
    _entries
      ..remove(key)
      ..[key] = CachedListing(
        entries: List.unmodifiable(entries),
        fetchedAt: _clock(),
      );
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  /// Forgets the listing for [key].
  void invalidate(ListingKey key) => _entries.remove(key);

  /// Forgets [key] and the directory that contains it.
  ///
  /// This is the shape nearly every mutation needs, and getting it wrong is
  /// invisible: creating a folder changes the listing of its *parent*, and
  /// deleting one changes both the parent's listing and whatever was cached
  /// for the folder itself. Invalidating only the path that was operated on
  /// leaves the user looking at a stale parent and no sign of what happened.
  void invalidateWithParent(ListingKey key) {
    invalidate(key);
    final parent = SmbPath.parseOrThrow(key.path).parent;
    if (parent != null) {
      invalidate(ListingKey(poolKey: key.poolKey, path: parent.libraryPath));
    }
  }

  /// Forgets every listing for the share identified by [poolKey].
  void invalidateShare(String poolKey) =>
      _entries.removeWhere((key, _) => key.poolKey == poolKey);

  /// Forgets everything.
  void clear() => _entries.clear();
}

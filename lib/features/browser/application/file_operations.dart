/// Create a folder, rename, delete: the mutations section 4.2 asks for.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/browser_providers.dart';
import 'package:samba_go/features/browser/data/listing_cache.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// What a batch delete did.
///
/// A delete of several entries is not all-or-nothing: the server may refuse
/// one of them and allow the rest, and reporting only the first failure
/// would leave the user not knowing what is still there.
final class DeleteReport {
  /// Creates a report.
  const new({required this.deleted, required this.failures});

  /// The entries that are gone.
  final List<String> deleted;

  /// The entries that are not, and why, keyed by name.
  final Map<String, Failure> failures;

  /// Whether every entry was deleted.
  bool get isComplete => failures.isEmpty;

  /// How many were attempted.
  int get attempted => deleted.length + failures.length;
}

/// Mutates a directory, and keeps the listing cache honest about it.
///
/// Every method invalidates the cache for the directory it changed before
/// returning, which is section 4.2's "per-path listing cache with TTL,
/// invalidated after any mutation". Doing it here rather than at each call
/// site is deliberate: a caller that forgets leaves the browser showing a
/// file the user just deleted, and that bug is invisible until someone looks.
final class FileOperations {
  /// Creates operations over [session] for one share.
  new({required this.session, required this.cache, required this.poolKey});

  /// The session, already bound to the share.
  final SmbRepository session;

  /// The listing cache to invalidate.
  final ListingCache cache;

  /// Identifies the share's entries in [cache].
  final String poolKey;

  static final _log = Logger('browser.operations');

  /// Creates a folder named [name] inside [location].
  ///
  /// [name] is validated before any request is made, so an illegal character
  /// is reported as such rather than as whatever the server says about it.
  Future<Result<SmbPath>> createFolder(
    BrowseLocation location,
    String name,
  ) async {
    final trimmed = name.trim();
    final child = location.path.child(trimmed);
    if (child case Err(:final failure)) return Err(failure);
    final path = (child as Ok<SmbPath>).value;

    // Checked first so that "a folder called that already exists" is what the
    // user is told, rather than a bare `alreadyExists` from a server that may
    // phrase it as access denied.
    final existing = await session.exists(path);
    if (existing case Ok(value: true)) {
      return Err(_alreadyHere);
    }

    final made = await session.mkdir(path);
    if (made case Err(:final failure)) return Err(failure);
    _invalidate(location.path);
    _log.info('created a folder');
    return Ok(path);
  }

  /// Renames [entry] in [location] to [name].
  Future<Result<SmbPath>> rename(
    BrowseLocation location,
    SmbEntry entry,
    String name,
  ) async {
    // `SmbEntry.name` is relative to the directory it was listed in, so the
    // full path is built here rather than carried on the entry.
    final from = location.path.child(entry.name);
    if (from case Err(:final failure)) return Err(failure);
    final source = (from as Ok<SmbPath>).value;

    final trimmed = name.trim();
    if (trimmed == entry.name) return Ok(source);

    final child = location.path.child(trimmed);
    if (child case Err(:final failure)) return Err(failure);
    final target = (child as Ok<SmbPath>).value;

    // A rename onto an existing name would overwrite it when the server
    // allows it, which is not what a rename dialog implies.
    //
    // `SmbPath.parse` normalises Unicode, so this also catches the case
    // where the user typed the same name in a different normal form. It does
    // *not* catch a case-only change on a case-insensitive server, which is
    // the one rename a user is most likely to want; that is passed through
    // for the server to accept or refuse.
    if (!SmbPath.sameName(trimmed, entry.name)) {
      final existing = await session.exists(target);
      if (existing case Ok(value: true)) return Err(_alreadyHere);
    }

    final done = await session.rename(source, target);
    if (done case Err(:final failure)) return Err(failure);
    // Both: a renamed folder changes its own listing's identity as well as
    // its parent's.
    cache.invalidateWithParent(_key(source));
    _invalidate(location.path);
    _log.info('renamed an entry');
    return Ok(target);
  }

  /// Deletes [entries] from [location], continuing past a failure.
  ///
  /// A directory is deleted with its contents. The caller is expected to have
  /// confirmed first; section 4.2 requires the confirmation, and this is not
  /// the place to enforce it because a batch of one is no different.
  Future<DeleteReport> delete(
    BrowseLocation location,
    List<SmbEntry> entries,
  ) async {
    final deleted = <String>[];
    final failures = <String, Failure>{};

    for (final entry in entries) {
      final child = location.path.child(entry.name);
      if (child case Err(:final failure)) {
        failures[entry.name] = failure;
        continue;
      }
      final path = (child as Ok<SmbPath>).value;
      final result = await session.delete(path, recursive: entry.isDirectory);
      switch (result) {
        case Ok():
          deleted.add(entry.name);
          cache.invalidateWithParent(_key(path));
        case Err(:final failure):
          failures[entry.name] = failure;
      }
    }

    // Once, after the batch, rather than per entry: the parent's listing is
    // the same entry however many children were removed.
    _invalidate(location.path);
    _log.info('deleted ${deleted.length} of ${entries.length}');
    return DeleteReport(deleted: deleted, failures: failures);
  }

  void _invalidate(SmbPath path) => cache.invalidate(_key(path));

  /// Reported for a name already taken, rather than whatever the server
  /// phrases it as -- Samba answers a `mkdir` onto a file with access denied.
  static final _alreadyHere = SmbFailure.of(
    SmbFailureKind.alreadyExists,
    technicalDetail: 'checked before the request was made',
  );

  ListingKey _key(SmbPath path) =>
      ListingKey(poolKey: poolKey, path: path.libraryPath);
}

/// Builds [FileOperations] for [location] from the live providers.
///
/// Not a provider. A `FutureProvider` family read with `ref.read(...future)`
/// and listened to by nobody is disposed before it resolves, so the await
/// never returns and the action silently does nothing -- which is exactly how
/// this was first written, and what the browser's widget tests caught. The
/// pieces here all come from providers that outlive the call.
Future<Result<FileOperations>> fileOperationsFor(
  WidgetRef ref,
  BrowseLocation location,
) async {
  final repository = ref.read(serverRepositoryProvider);
  final profile = await repository.load(location.profileId);
  if (profile == null) return const Err(MissingServerFailure());

  final password = profile.useGuest
      ? null
      : await repository.passwordFor(location.profileId);
  final target = profile.target(share: location.share, password: password);
  return Ok(
    FileOperations(
      session: ref.read(smbSessionManagerProvider).sessionFor(target),
      cache: ref.read(listingCacheProvider),
      poolKey: target.poolKey,
    ),
  );
}

/// State for the share list and the directory browser.
library;

import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/data/listing_cache.dart';
import 'package:samba_go/features/browser/domain/entry_view.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/settings/application/settings_controller.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_repository.dart';

part 'browser_providers.g.dart';

/// Thrown when a provider needs a saved server that is no longer there.
///
/// Reachable in normal use: a deep link can name a deleted profile, and a
/// browse screen can still be on the navigation stack when its server is
/// removed from another route.
final class MissingServerFailure extends Failure {
  /// Creates the failure.
  const new() : super(message: "That server isn't saved any more");
}

/// The shares on a server, or a failure explaining why they cannot be listed.
///
/// A [Result] rather than a thrown error, because "enumeration is denied" is
/// not an exception in this app: section 4.2 requires that the user then be
/// allowed to type a share name, so the UI needs the failure as data in order
/// to offer that.
@riverpod
Future<Result<List<SmbShare>>> shareList(Ref ref, String profileId) async {
  final repository = ref.watch(serverRepositoryProvider);
  final profile = await repository.load(profileId);
  if (profile == null) return const Err(MissingServerFailure());

  final password = profile.useGuest
      ? null
      : await repository.passwordFor(profileId);
  final sessions = ref.watch(smbSessionManagerProvider);
  final probe = profile.probeTarget(password: password);
  // Share enumeration does not attach to a share, so it does not get a
  // session of its own; it borrows any session for this server. The target it
  // is handed carries the host, port and credentials, which is all the
  // library's share-listing call uses.
  return await sessions.sessionFor(probe).listShares(probe);
}

/// The shares worth showing, after the `$` filter the profile asks for.
@riverpod
Future<Result<List<SmbShare>>> visibleShareList(
  Ref ref,
  String profileId,
) async {
  final shares = await ref.watch(shareListProvider(profileId).future);
  final profile = await ref.watch(serverProfileProvider(profileId).future);
  return shares.map((all) {
    final showAdmin = profile?.showAdministrativeShares ?? false;
    return all
        .where((s) => s.isBrowsable)
        .where((s) => showAdmin || !s.isAdministrative)
        .toList();
  });
}

/// The raw listing for one directory, served from cache when it is fresh.
///
/// "Raw" means in the server's own order, unsorted and unfiltered. The view
/// options are applied downstream so that changing a sort does not discard
/// the listing and re-fetch it.
@riverpod
Future<Result<List<SmbEntry>>> directoryListing(
  Ref ref,
  BrowseLocation location,
) async {
  final repository = ref.watch(serverRepositoryProvider);
  final profile = await repository.load(location.profileId);
  if (profile == null) return const Err(MissingServerFailure());

  final password = profile.useGuest
      ? null
      : await repository.passwordFor(location.profileId);
  final target = profile.target(share: location.share, password: password);
  final cache = ref.watch(listingCacheProvider);
  final key = ListingKey(
    poolKey: target.poolKey,
    path: location.path.libraryPath,
  );

  final cached = cache.get(key);
  if (cached != null) return Ok(cached);

  // The session is already bound to this share, so the path is resolved
  // against it; `listDirectory` takes the path alone for that reason.
  final session = ref.watch(smbSessionManagerProvider).sessionFor(target);
  final result = await session.listDirectory(location.path);
  if (result case Ok(:final value)) {
    cache.put(key, value);
  }
  return result;
}

/// How the user wants listings presented, app-wide.
///
/// App-wide rather than per directory: a user who switches to "sort by date,
/// newest first" means it as a preference, and having it reset on every
/// navigation would read as a bug. Section 8 lists "show hidden files" among
/// the settings, which is the same choice made explicit.
@Riverpod(keepAlive: true)
class EntryViewOptionsController extends _$EntryViewOptionsController {
  @override
  EntryViewOptions build() {
    // `showHidden` is the one option here that is also a *setting* (section
    // 8), so it is seeded from the store and written back. The rest are
    // session state by design: a sort order or a filter is not something a
    // user expects to find in a settings screen.
    final settings = ref.watch(settingsControllerProvider).value;
    return EntryViewOptions(showHidden: settings?.showHiddenFiles ?? false);
  }

  /// Sorts by [field], flipping the direction when it is already the field.
  ///
  /// Tapping the current sort field to reverse it is the convention every file
  /// manager uses, and it is why this is one action rather than two.
  void sortBy(EntrySortField field) {
    state = state.sortField == field
        ? state.copyWith(direction: state.direction.flipped)
        : state.copyWith(sortField: field, direction: SortDirection.ascending);
  }

  /// Shows or hides entries the server marked hidden.
  ///
  /// Persisted, because it is a setting. The state is set here as well as
  /// written, so the list updates on the same frame as the switch rather than
  /// waiting for the store and the rebuild.
  void setShowHidden(bool value) {
    state = state.copyWith(showHidden: value);
    unawaited(
      ref.read(settingsControllerProvider.notifier).setShowHiddenFiles(value),
    );
  }

  /// Sets the name filter; empty clears it.
  void setFilter(String value) => state = state.copyWith(filter: value);

  /// Switches between list and grid.
  void toggleViewMode() =>
      state = state.copyWith(viewMode: state.viewMode.flipped);

  /// Groups folders above files, or does not.
  void setFoldersFirst(bool value) =>
      state = state.copyWith(foldersFirst: value);
}

/// The listing for [location] as it should appear on screen.
///
/// Sorting and filtering happen here rather than in the widget so that a
/// 10,000-entry folder is processed once per change instead of once per
/// rebuild, and so the work can move off the UI isolate (section 4.2).
@riverpod
Future<Result<List<SmbEntry>>> visibleListing(
  Ref ref,
  BrowseLocation location,
) async {
  final listing = await ref.watch(directoryListingProvider(location).future);
  final options = ref.watch(entryViewOptionsControllerProvider);
  return switch (listing) {
    Err(:final failure) => Err(failure),
    Ok(:final value) => Ok(await EntryView.applyAsync(value, options)),
  };
}

/// Re-fetches [location] from the server, bypassing the cache.
///
/// This is what pull-to-refresh does. Invalidating the cache entry first
/// matters: without it the provider would re-run and find the same fresh
/// cache entry, so the spinner would appear and nothing would change.
///
/// The widget only *reads* this provider's future, which is not a listener, so
/// an auto-dispose provider is disposed while it is still awaiting the profile
/// and every `ref` use after that await threw `UnmountedRefException` (QD-11).
/// [Ref.keepAlive] holds it until the work is done.
@riverpod
Future<void> refreshListing(Ref ref, BrowseLocation location) async {
  final link = ref.keepAlive();
  try {
    final repository = ref.read(serverRepositoryProvider);
    final cache = ref.read(listingCacheProvider);
    final profile = await repository.load(location.profileId);
    if (profile == null) return;
    final target = profile.target(share: location.share);
    cache.invalidate(
      ListingKey(poolKey: target.poolKey, path: location.path.libraryPath),
    );
    ref.invalidate(directoryListingProvider(location));
  } finally {
    link.close();
  }
}

/// A session bound to this folder's share, and the pool key naming it.
///
/// Exists for thumbnails. The grid needs a session per tile, and resolving one
/// per tile would load the profile and read the keychain sixty times for one
/// folder. Keyed on the location, so it is resolved once and shared.
typedef FolderAccess = ({SmbRepository session, String poolKey});

/// The session for [location], or null when the profile has gone.
@riverpod
Future<FolderAccess?> folderAccess(Ref ref, BrowseLocation location) async {
  final repository = ref.watch(serverRepositoryProvider);
  final profile = await repository.load(location.profileId);
  if (profile == null) return null;

  final password = profile.useGuest
      ? null
      : await repository.passwordFor(location.profileId);
  final target = profile.target(share: location.share, password: password);
  return (
    session: ref.watch(smbSessionManagerProvider).sessionFor(target),
    poolKey: target.poolKey,
  );
}

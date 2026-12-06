/// The app's dependency graph.
///
/// Section 9 asks for DI through Riverpod and no singletons with hidden state,
/// so every long-lived object the app needs is reached through a provider and
/// can be overridden in a test.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/features/browser/data/listing_cache.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/smb/smb_session_manager.dart';

part 'providers.g.dart';

/// The local database, open for the life of the app.
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
}

/// Platform secure storage for SMB passwords.
@Riverpod(keepAlive: true)
CredentialStore credentialStore(Ref ref) => SecureCredentialStore();

/// Saved servers.
@Riverpod(keepAlive: true)
ServerRepository serverRepository(Ref ref) => DriftServerRepository(
  database: ref.watch(appDatabaseProvider),
  credentialStore: ref.watch(credentialStoreProvider),
);

/// Live SMB sessions, one per (server, share).
@Riverpod(keepAlive: true)
SmbSessionManager smbSessionManager(Ref ref) {
  final manager = SmbSessionManager()..startWatchingNetwork();
  ref.onDispose(manager.dispose);
  return manager;
}

/// Recently fetched directory listings.
@Riverpod(keepAlive: true)
ListingCache listingCache(Ref ref) {
  final cache = ListingCache();
  ref.onDispose(cache.clear);
  return cache;
}

/// The user's saved servers, in their order, kept current.
@riverpod
Stream<List<ServerProfile>> serverList(Ref ref) =>
    ref.watch(serverRepositoryProvider).watchAll();

/// One saved server by id, or `null` when it does not exist.
@riverpod
Future<ServerProfile?> serverProfile(Ref ref, String id) =>
    ref.watch(serverRepositoryProvider).load(id);

/// Whether a password is stored for the server with this id.
///
/// The form uses this to decide between "Password" and "Password (saved)"
/// without ever reading the password itself -- there is no reason for the UI
/// to hold a credential it only needs to know the existence of.
@riverpod
Future<bool> hasStoredPassword(Ref ref, String id) =>
    ref.watch(serverRepositoryProvider).hasPassword(id);

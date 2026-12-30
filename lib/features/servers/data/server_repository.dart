/// Persistence for saved servers: rows in drift, passwords in secure storage.
library;

import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/secret_service.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Reads and writes the user's saved servers.
///
/// Two stores back one concept, and this class is the only place that knows
/// it: the profile's fields live in a database row, its password lives in the
/// Keychain or Keystore under the profile's id. Nothing above this layer has
/// to remember to keep the two in step -- in particular, [delete] removes
/// both, so deleting a server cannot leave an orphaned credential behind.
abstract interface class ServerRepository {
  /// The saved servers, in the user's order, re-emitted on every change.
  Stream<List<ServerProfile>> watchAll();

  /// The saved servers, in the user's order.
  Future<List<ServerProfile>> loadAll();

  /// One saved server by [id], or `null` when there is none.
  Future<ServerProfile?> load(String id);

  /// Inserts or updates [profile].
  ///
  /// When [password] is given it replaces any stored password. When it is
  /// `null` the stored password is left alone, which is what an edit that did
  /// not touch the password field must do -- the form never receives the
  /// existing password, so it cannot send it back.
  ///
  /// Pass [clearPassword] to remove the stored password, for a profile that
  /// has been switched to guest.
  Future<void> save(
    ServerProfile profile, {
    String? password,
    bool clearPassword = false,
  });

  /// Deletes the profile with [id] and its stored password.
  Future<void> delete(String id);

  /// Rewrites the user's ordering to match [idsInOrder].
  Future<void> reorder(List<String> idsInOrder);

  /// The stored password for [id], or `null` when there is none.
  Future<String?> passwordFor(String id);

  /// Whether a password is stored for [id].
  Future<bool> hasPassword(String id);

  /// Uses [password] for [id] until the app closes, without saving it.
  ///
  /// For a session with no keyring, where "ask each time" is the contract. A
  /// password remembered this way is returned by [passwordFor] but is not a
  /// stored one, so [hasPassword] stays false.
  Future<void> rememberForSession(String id, String password);

  /// An id for a brand-new profile.
  String newId();
}

/// The drift-backed [ServerRepository].
final class DriftServerRepository implements ServerRepository {
  /// Creates a repository over [database] and [credentialStore].
  new({
    required AppDatabase database,
    required CredentialStore credentialStore,
    Random? random,
  }) : _db = database,
       _credentials = credentialStore,
       _random = random ?? Random.secure();

  final AppDatabase _db;
  final CredentialStore _credentials;
  final Random _random;

  static final Logger _log = Logger('servers.repository');

  @override
  String newId() {
    // 128 bits of randomness, hex-encoded. Not a UUID: there is no need for
    // one, and the id doubles as a secure-storage key, where a plain
    // `[0-9a-f]` string avoids any question about which characters a platform
    // keystore accepts.
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  Stream<List<ServerProfile>> watchAll() => (_db.select(
    _db.serverRows,
  )..orderBy([_orderBy])).watch().map((rows) => rows.map(_toProfile).toList());

  @override
  Future<List<ServerProfile>> loadAll() async {
    final rows = await (_db.select(_db.serverRows)..orderBy([_orderBy])).get();
    return rows.map(_toProfile).toList();
  }

  @override
  Future<ServerProfile?> load(String id) async {
    final row = await (_db.select(
      _db.serverRows,
    )..where((r) => r.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toProfile(row);
  }

  @override
  Future<void> save(
    ServerProfile profile, {
    String? password,
    bool clearPassword = false,
  }) async {
    // The row goes in first. If writing the credential then fails, the user
    // has a saved server that asks for its password again -- recoverable, and
    // visible. The other order risks a password in the keystore under an id
    // no row refers to, which nothing would ever clean up.
    await _db.into(_db.serverRows).insertOnConflictUpdate(_toRow(profile));

    if (clearPassword) {
      await _credentials.delete(profile.id);
    } else if (password != null) {
      await _credentials.write(profile.id, password);
    }
    _log.info('saved server ${profile.id} (${profile.host.length} char host)');
  }

  @override
  Future<void> delete(String id) async {
    await (_db.delete(_db.serverRows)..where((r) => r.id.equals(id))).go();
    // Always attempted, even when the row was already gone: an earlier
    // half-finished delete is exactly the case that leaves a credential with
    // no row, and this is the only code that would ever notice.
    await _credentials.delete(id);
    _log.info('deleted server $id');
  }

  @override
  Future<void> reorder(List<String> idsInOrder) => _db.transaction(() async {
    for (var i = 0; i < idsInOrder.length; i++) {
      await (_db.update(_db.serverRows)
            ..where((r) => r.id.equals(idsInOrder[i])))
          .write(ServerRowsCompanion(sortOrder: Value(i)));
    }
  });

  @override
  Future<String?> passwordFor(String id) => _credentials.read(id);

  @override
  Future<void> rememberForSession(String id, String password) async {
    final store = _credentials;
    if (store is UnavailableCredentialStore) {
      store.remember(id, password);
    } else {
      // With a keyring there is nothing to ask about, but a caller that does
      // ask gets the safe behaviour: it is saved where passwords are saved.
      await store.write(id, password);
    }
  }

  @override
  Future<bool> hasPassword(String id) => _credentials.has(id);

  /// User order first, then name, so the list is never arbitrary.
  ///
  /// Two profiles can share a `sortOrder` -- every new row starts at 0 until
  /// the user drags something -- and without a tiebreaker their relative
  /// positions would be whatever SQLite happened to return, which can change
  /// between queries and makes a list appear to shuffle itself.
  OrderClauseGenerator<ServerRows> get _orderBy =>
      (r) => OrderingTerm(expression: r.sortOrder);

  static ServerProfile _toProfile(ServerRow row) => ServerProfile(
    id: row.id,
    displayName: row.displayName,
    host: row.host,
    port: row.port,
    domain: row.domain,
    username: row.username,
    useGuest: row.useGuest,
    defaultShare: row.defaultShare,
    minimumDialect: _dialectFromWire(row.minimumDialect),
    signing: row.signing,
    encryption: row.encryption,
    showAdministrativeShares: row.showAdministrativeShares,
    sortOrder: row.sortOrder,
  );

  static ServerRow _toRow(ServerProfile p) => ServerRow(
    id: p.id,
    displayName: p.displayName,
    host: p.host,
    port: p.port,
    domain: p.domain,
    username: p.username,
    useGuest: p.useGuest,
    defaultShare: p.defaultShare,
    minimumDialect: p.minimumDialect.wireName,
    signing: p.signing,
    encryption: p.encryption,
    showAdministrativeShares: p.showAdministrativeShares,
    sortOrder: p.sortOrder,
  );

  /// Reads a dialect back from its stored wire name.
  ///
  /// An unrecognised value falls back to the default rather than throwing. A
  /// row written by a future version with a dialect this build does not know
  /// should leave the user with a usable server, not an unopenable list.
  static SmbDialect _dialectFromWire(String wireName) => SmbDialect.values
      .firstWhere((d) => d.wireName == wireName, orElse: () => SmbDialect.smb2);
}

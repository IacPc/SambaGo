// Section 12 requires an automated test proving no credential or streaming
// token reaches the logs. The unit tests in core/logging_redaction_test.dart
// prove the scrubber works on a string handed to it; this file drives the
// actual M1 code paths with a live log installed and reads the export
// afterwards.
//
// There are three independent defences, and these tests deliberately pin
// different ones. Verified by sabotage -- removing the `register` call from
// the store below fails only the last test in this file:
//
//  1. The code does not log the password at all. Tests 1, 2, 3 and 5 pass
//     even with redaction disabled, which is the point: they would catch a
//     future `log.info('password: $password')` regardless of the registry.
//  2. `SmbTarget.toString` redacts its own password field, so the common
//     accident of interpolating a whole target is safe. Test 4.
//  3. The registry scrubs a secret out of any message that does carry it,
//     which is the last resort for code paths nobody anticipated. Test 6.
//
// A reader should not take tests 1-3 and 5 as evidence the scrubber works;
// they are evidence that it is not needed on those paths.
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_session_manager.dart';

/// A credential store that keeps secrets in memory but registers them for
/// redaction exactly as the real one does.
class RegisteringCredentialStore implements CredentialStore {
  final Map<String, String> _store = {};

  @override
  Future<String?> read(String profileId) async => _store[profileId];

  @override
  Future<void> write(String profileId, String password) async {
    _store[profileId] = password;
    secretRegistry.register(password);
  }

  @override
  Future<void> delete(String profileId) async {
    final removed = _store.remove(profileId);
    if (removed != null) secretRegistry.unregister(removed);
  }

  @override
  Future<bool> has(String profileId) async => _store.containsKey(profileId);
}

void main() {
  // Chosen to be long enough to clear `minimumSecretLength` and distinctive
  // enough that a substring match cannot be a coincidence.
  const password = 'Tr0ub4dor&3-correct-horse';
  const username = 'alice.brennan';
  const host = 'nas.internal.example.com';

  late AppLog log;
  late AppDatabase db;
  late ServerRepository repository;
  late RegisteringCredentialStore credentials;

  setUp(() {
    secretRegistry.clear();
    log = AppLog()..install(verbosity: LogVerbosity.verbose);
    db = AppDatabase.memory();
    credentials = RegisteringCredentialStore();
    repository = DriftServerRepository(
      database: db,
      credentialStore: credentials,
    );
  });

  tearDown(() async {
    await log.dispose();
    await db.close();
    secretRegistry.clear();
  });

  /// Everything the log would hand to a bug report.
  String exported() => log.exportAsText();

  test('saving a server never writes its password to the log', () async {
    final profile = ServerProfile(
      id: repository.newId(),
      displayName: 'Media NAS',
      host: host,
      username: username,
    );
    await repository.save(profile, password: password);

    expect(exported(), isNot(contains(password)));
  });

  test('a full browse never writes the password to the log', () async {
    // The path a user actually takes: save, connect, enumerate, list.
    final profile = ServerProfile(
      id: repository.newId(),
      displayName: 'Media NAS',
      host: host,
      username: username,
    );
    await repository.save(profile, password: password);

    final manager = SmbSessionManager(factory: (_) => FakeSmbRepository());
    addTearDown(manager.dispose);
    final stored = await repository.passwordFor(profile.id);
    final target = profile.target(share: 'media', password: stored);

    final session = manager.sessionFor(target);
    await session.listShares(target);
    await session.listDirectory(SmbPath.root);

    final text = exported();
    expect(text, isNot(contains(password)));
    // Also check the account name and host are not spelled out in full:
    // together they are half a credential and all of a reconnaissance hint.
    expect(text, isNot(contains(username)));
    expect(text, isNot(contains(host)));
  });

  test('a failed connection does not log the password it tried', () async {
    // The tempting place to leak one: an error path assembling a message out
    // of everything it knows.
    final profile = ServerProfile(
      id: repository.newId(),
      displayName: 'Media NAS',
      host: host,
      username: username,
    );
    await repository.save(profile, password: password);

    final manager = SmbSessionManager(factory: (_) => FakeSmbRepository());
    addTearDown(manager.dispose);
    final target = profile.target(share: 'nope', password: password);
    final session = manager.sessionFor(target);
    await session.listDirectory(SmbPath.parseOrThrow('missing/file.txt'));

    expect(exported(), isNot(contains(password)));
  });

  test('a target prints without its password even when interpolated', () async {
    final profile = ServerProfile(
      id: repository.newId(),
      displayName: 'Media NAS',
      host: host,
      username: username,
    );
    await repository.save(profile, password: password);
    final target = profile.target(share: 'media', password: password);

    // `$target` in a log message is the realistic accident.
    Logger('leak-test').info('connecting to $target');

    expect(exported(), isNot(contains(password)));
    expect(exported(), contains('connecting to'));
  });

  test('deleting a server stops registering its password', () async {
    final id = repository.newId();
    await repository.save(
      ServerProfile(id: id, displayName: 'N', host: host),
      password: password,
    );
    await repository.delete(id);

    // The secret is gone from the keystore, so it is no longer scrubbed --
    // which is correct, and is why nothing may log it after a delete either.
    expect(await credentials.has(id), isFalse);
    expect(exported(), isNot(contains(password)));
  });

  test('the diagnostics export is free of the password', () async {
    // "Export diagnostics" is the one place a log leaves the device.
    final id = repository.newId();
    await repository.save(
      ServerProfile(
        id: id,
        displayName: 'Media NAS',
        host: host,
        username: username,
      ),
      password: password,
    );
    Logger('leak-test')
        .severe('auth failed', Exception('bad password: $password'));

    final text = exported();
    expect(text, isNot(contains(password)));
    // Positive proof that the secret was *substituted* rather than the whole
    // record dropped: an empty log would satisfy the assertion above.
    expect(text, contains(SecretRegistry.redactedMarker));
    expect(text, contains('auth failed'), reason: 'still useful to a reader');
  });
}

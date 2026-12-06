// Two stores back one concept: the profile's fields in drift, its password in
// secure storage. The repository is the only place that knows that, so these
// tests are mostly about the two never drifting apart.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// An in-memory [CredentialStore], so the tests need no platform channel.
class FakeCredentialStore implements CredentialStore {
  final Map<String, String> entries = {};
  int deleteCalls = 0;

  @override
  Future<String?> read(String profileId) async => entries[profileId];

  @override
  Future<void> write(String profileId, String password) async {
    entries[profileId] = password;
  }

  @override
  Future<void> delete(String profileId) async {
    deleteCalls++;
    entries.remove(profileId);
  }

  @override
  Future<bool> has(String profileId) async => entries.containsKey(profileId);
}

void main() {
  late AppDatabase db;
  late FakeCredentialStore credentials;
  late DriftServerRepository repository;

  setUp(() {
    db = AppDatabase.memory();
    credentials = FakeCredentialStore();
    repository = DriftServerRepository(
      database: db,
      credentialStore: credentials,
      random: Random(1),
    );
  });

  tearDown(() => db.close());

  ServerProfile profile(String id, {String host = 'nas.local'}) =>
      ServerProfile(
        id: id,
        displayName: 'NAS $id',
        host: host,
        username: 'alice',
      );

  group('newId', () {
    test('is hex, so no keystore can object to the characters', () {
      // The id doubles as a secure-storage key.
      expect(repository.newId(), matches(RegExp(r'^[0-9a-f]{32}$')));
    });

    test('does not repeat', () {
      final ids = {for (var i = 0; i < 100; i++) repository.newId()};
      expect(ids, hasLength(100));
    });
  });

  group('save and load', () {
    test('round-trips every field', () async {
      const original = ServerProfile(
        id: 'p1',
        displayName: 'Media NAS',
        host: 'nas.local',
        port: 1445,
        domain: 'WORKGROUP',
        username: 'alice',
        defaultShare: 'media',
        minimumDialect: SmbDialect.smb3,
        encryption: true,
        showAdministrativeShares: true,
        sortOrder: 3,
      );
      await repository.save(original, password: 'pw');
      expect(await repository.load('p1'), original);
    });

    test('stores the password out of the database', () async {
      await repository.save(profile('p1'), password: 'hunter2');
      expect(credentials.entries['p1'], 'hunter2');
      // Section 5: there is no password column, and there never will be.
      final columns = db.serverRows.$columns.map((c) => c.name).toList();
      expect(columns, isNot(contains('password')));
      expect(columns.where((c) => c.contains('pass')), isEmpty);
    });

    test('updates an existing profile rather than duplicating it', () async {
      await repository.save(profile('p1'));
      await repository.save(profile('p1', host: 'other.local'));
      final all = await repository.loadAll();
      expect(all, hasLength(1));
      expect(all.single.host, 'other.local');
    });

    test('leaves the stored password alone when none is supplied', () async {
      // The form never receives the existing password, so it cannot send it
      // back; an edit that did not touch the field must not wipe it.
      await repository.save(profile('p1'), password: 'hunter2');
      await repository.save(profile('p1', host: 'renamed.local'));
      expect(credentials.entries['p1'], 'hunter2');
    });

    test('clears the password when asked', () async {
      // Switching a profile to guest leaves a credential nothing will use.
      await repository.save(profile('p1'), password: 'hunter2');
      await repository.save(profile('p1'), clearPassword: true);
      expect(credentials.entries, isEmpty);
    });

    test('returns null for an id that was never saved', () async {
      expect(await repository.load('nope'), isNull);
    });
  });

  group('delete', () {
    test('removes the row and the password together', () async {
      await repository.save(profile('p1'), password: 'hunter2');
      await repository.delete('p1');
      expect(await repository.load('p1'), isNull);
      expect(credentials.entries, isEmpty);
    });

    test('still clears the password when the row is already gone', () async {
      // An earlier half-finished delete is exactly the case that leaves a
      // credential with no row, and this is the only code that would notice.
      credentials.entries['orphan'] = 'hunter2';
      await repository.delete('orphan');
      expect(credentials.entries, isEmpty);
    });

    test('does not touch another profile', () async {
      await repository.save(profile('p1'), password: 'a');
      await repository.save(profile('p2'), password: 'b');
      await repository.delete('p1');
      expect(credentials.entries.keys, ['p2']);
      expect(await repository.loadAll(), hasLength(1));
    });
  });

  group('ordering', () {
    test('loads in the user order', () async {
      await repository.save(profile('a').copyWith(sortOrder: 2));
      await repository.save(profile('b').copyWith(sortOrder: 0));
      await repository.save(profile('c').copyWith(sortOrder: 1));
      final ids = (await repository.loadAll()).map((p) => p.id).toList();
      expect(ids, ['b', 'c', 'a']);
    });

    test('reorder rewrites every position', () async {
      for (final id in ['a', 'b', 'c']) {
        await repository.save(profile(id));
      }
      await repository.reorder(['c', 'a', 'b']);
      final ids = (await repository.loadAll()).map((p) => p.id).toList();
      expect(ids, ['c', 'a', 'b']);
    });

    test('ignores an id that is not saved', () async {
      await repository.save(profile('a'));
      await expectLater(repository.reorder(['ghost', 'a']), completes);
      expect(await repository.loadAll(), hasLength(1));
    });
  });

  group('watchAll', () {
    test('re-emits when a profile is saved', () async {
      final emissions = <int>[];
      final sub = repository.watchAll().listen((l) => emissions.add(l.length));
      await pumpEventQueue();
      await repository.save(profile('p1'));
      await pumpEventQueue();
      await repository.save(profile('p2'));
      await pumpEventQueue();
      await sub.cancel();
      expect(emissions, containsAllInOrder([0, 1, 2]));
    });
  });

  group('password access', () {
    test('reads through to the credential store', () async {
      await repository.save(profile('p1'), password: 'hunter2');
      expect(await repository.passwordFor('p1'), 'hunter2');
      expect(await repository.hasPassword('p1'), isTrue);
      expect(await repository.hasPassword('p2'), isFalse);
    });

    test('reports no password when the row survived a backup but the '
        'credential did not', () async {
      // This is the state after an Android cloud restore, and it is reachable
      // by design: the profile table is backed up so a user keeps their
      // server list, while secure storage is excluded from both cloud backup
      // and device transfer (see the manifest's dataExtractionRules), because
      // the Keystore key that encrypted it is not backed up either.
      //
      // The profile must therefore come back usable and passwordless, so the
      // form asks for the password again rather than showing "password
      // saved" over a credential that no longer exists.
      await repository.save(profile('p1'), password: 'hunter2');
      await credentials.delete('p1');

      expect(await repository.load('p1'), isNotNull);
      expect(await repository.hasPassword('p1'), isFalse);
      expect(await repository.passwordFor('p1'), isNull);
    });
  });

  group('stored dialect', () {
    test('survives a value this build does not recognise', () async {
      // A row written by a future version should leave the user with a usable
      // server, not a list that will not open.
      await repository.save(profile('p1'));
      await db.customStatement(
        "UPDATE server_rows SET minimum_dialect = 'SMB 9' WHERE id = 'p1'",
      );
      final loaded = await repository.load('p1');
      expect(loaded?.minimumDialect, SmbDialect.smb2);
    });

    test('is stored as the wire name, not the enum index', () async {
      // An index is a promise about declaration order that a later edit
      // would quietly break.
      await repository.save(
        profile('p1').copyWith(minimumDialect: SmbDialect.smb3),
      );
      final rows = await db
          .customSelect('SELECT minimum_dialect FROM server_rows')
          .get();
      expect(rows.single.data.values.single, SmbDialect.smb3.wireName);
    });
  });
}

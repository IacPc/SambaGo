// Migration tests for the app database (plan 5.2, ticket MIG-1).
//
// Until this file existed, three schema bumps had shipped with no test that an
// existing install's rows survive them. The harness is drift's own:
//
//  * `drift_schemas/drift_schema_vN.json` is a dump of the schema at version N,
//    committed, so an old schema outlives the code that wrote it.
//  * `test/core/db/generated/` is generated from those dumps and lets a test
//    open a database *as it was at version N*.
//
// When `schemaVersion` is bumped, run both of these from a checkout where
// `AppDatabase` is at the new version, then add the new version's data to
// `_seed` below:
//
//     dart run drift_dev schema dump lib/core/db/app_database.dart drift_schemas/
//     dart run drift_dev schema generate drift_schemas/ test/core/db/generated/
//
// Forgetting fails the guard group at the bottom, which is the point.
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/db/app_database.dart';

import 'generated/schema.dart';

/// The schema version the code under test is at.
final int _current = AppDatabase.memory().schemaVersion;

/// The first version that has a table of each kind, so the seed knows what to
/// insert: servers from v1, transfers from v2, the `conflict` column from v3,
/// resume positions from v4.
const _transfersSince = 2;
const _conflictSince = 3;
const _resumeSince = 4;

/// Inserts one row into every table that exists at [version], through raw SQL
/// so the statement is tied to the old schema rather than to today's classes.
Future<void> _seed(GeneratedDatabase db, int version) async {
  await db.customStatement(
    'INSERT INTO server_rows (id, display_name, host, port, username, '
    'use_guest, minimum_dialect, signing, encryption, '
    "show_administrative_shares, sort_order) VALUES ('srv-1', 'Nas', "
    "'nas.local', 4450, 'alice', 0, 'smb3', 1, 1, 1, 7)",
  );
  if (version >= _transfersSince) {
    final columns = [
      'id',
      'direction',
      'server_id',
      'share',
      'remote_path',
      'file_name',
      'total_bytes',
      'bytes_done',
      'state',
      'queue_position',
      if (version >= _conflictSince) 'conflict',
      'created_at',
    ];
    final values = [
      "'tr-1'",
      "'download'",
      "'srv-1'",
      "'media'",
      "'films/big.mkv'",
      "'big.mkv'",
      '5368709120',
      '1073741824',
      "'paused'",
      '3',
      if (version >= _conflictSince) "'keepBoth'",
      '1700000000',
    ];
    await db.customStatement(
      'INSERT INTO transfer_rows (${columns.join(', ')}) '
      'VALUES (${values.join(', ')})',
    );
  }
  if (version >= _resumeSince) {
    await db.customStatement(
      'INSERT INTO resume_rows (server_id, share, path, position_millis, '
      "updated_at) VALUES ('srv-1', 'media', 'films/big.mkv', 61000, "
      '1700000100)',
    );
  }
}

void main() {
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('the current schema', () {
    test('matches the committed dump for its own version', () async {
      // Nothing migrates: a database created at the dump's version is opened
      // by today's AppDatabase and its structure compared. This is what fails
      // when a table or column changes without a version bump.
      final schema = await verifier.schemaAt(_current);
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, _current);
    });
  });

  group('upgrading an install that has data in every table', () {
    for (var from = 1; from < _current; from++) {
      test('v$from -> v$_current keeps every row', () async {
        final schema = await verifier.schemaAt(from);
        final old = schema.newConnection();
        final oldDb = GeneratedHelper().databaseForVersion(old, from);
        await _seed(oldDb, from);
        await oldDb.close();

        final db = AppDatabase(schema.newConnection());
        addTearDown(db.close);
        await verifier.migrateAndValidate(db, _current);

        final servers = await db.select(db.serverRows).get();
        expect(servers, hasLength(1));
        expect(servers.single.id, 'srv-1');
        expect(servers.single.host, 'nas.local');
        expect(servers.single.port, 4450);
        expect(servers.single.username, 'alice');
        expect(servers.single.encryption, isTrue);
        expect(servers.single.sortOrder, 7);

        final transfers = await db.select(db.transferRows).get();
        if (from >= _transfersSince) {
          expect(transfers, hasLength(1));
          final row = transfers.single;
          expect(row.id, 'tr-1');
          expect(row.serverId, 'srv-1');
          expect(row.remotePath, 'films/big.mkv');
          expect(row.totalBytes, 5368709120);
          expect(row.bytesDone, 1073741824);
          expect(row.state, 'paused');
          expect(row.queuePosition, 3);
          // A row written before the conflict column existed reads back as
          // `fail` (the column default); one written after keeps its value.
          expect(row.conflict, from >= _conflictSince ? 'keepBoth' : 'fail');
        } else {
          expect(transfers, isEmpty);
        }

        final resumes = await db.select(db.resumeRows).get();
        if (from >= _resumeSince) {
          expect(resumes, hasLength(1));
          expect(resumes.single.path, 'films/big.mkv');
          expect(resumes.single.positionMillis, 61000);
        } else {
          expect(resumes, isEmpty);
        }
      });
    }

    test('the migrated database still enforces its foreign keys', () async {
      // `beforeOpen` turns foreign keys on per connection. A migration that
      // rebuilt a table could lose the constraint without any row changing,
      // so check the cascade rather than the rows.
      final schema = await verifier.schemaAt(_transfersSince);
      final oldDb = GeneratedHelper().databaseForVersion(
        schema.newConnection(),
        _transfersSince,
      );
      await _seed(oldDb, _transfersSince);
      await oldDb.close();

      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, _current);

      await db.delete(db.serverRows).go();
      expect(await db.select(db.transferRows).get(), isEmpty);
    });
  });

  group('the migration guard', () {
    // These do not test behaviour; they fail the build when `schemaVersion`
    // is bumped and the dump, the generated helper or the seed was not.
    test('has a committed dump for every version up to schemaVersion', () {
      for (var v = 1; v <= _current; v++) {
        expect(
          File('drift_schemas/drift_schema_v$v.json').existsSync(),
          isTrue,
          reason:
              'schemaVersion is $_current but the dump for v$v is missing '
              '(drift_schemas/drift_schema_v$v.json). Run: dart run drift_dev '
              'schema dump lib/core/db/app_database.dart drift_schemas/ '
              '(from a checkout at that version).',
        );
      }
    });

    test('has generated schema helpers for every version', () {
      expect(
        GeneratedHelper.versions,
        List<int>.generate(_current, (i) => i + 1),
        reason:
            'test/core/db/generated/ is stale. Run: dart run drift_dev '
            'schema generate drift_schemas/ test/core/db/generated/',
      );
    });

    test('has no dump for a version the code has not reached', () {
      expect(
        File('drift_schemas/drift_schema_v${_current + 1}.json').existsSync(),
        isFalse,
        reason:
            'a dump for a future version means schemaVersion was not bumped',
      );
    });

    test('seeds the newest table this test knows about', () {
      // `_seed` and the `_since` constants must be extended when a version
      // adds a table or column, or the new data goes untested.
      expect(
        _current,
        _resumeSince,
        reason:
            'schemaVersion moved past $_resumeSince: extend _seed and the '
            'assertions above for the new version.',
      );
    });
  });
}

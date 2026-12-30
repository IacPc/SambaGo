/// The local database: saved servers and the transfer queue.
library;

import 'dart:io' show File;

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/smb_repository.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

part 'app_database.g.dart';

/// Saved server profiles.
///
/// There is no password column, and there never will be one: section 5 allows
/// credentials in the Keychain or the Android Keystore only. `CredentialStore`
/// holds them, keyed by [ServerRows.id].
@TableIndex(name: 'server_rows_sort_order', columns: {#sortOrder})
class ServerRows extends Table {
  /// A stable identifier, also the secure-storage key for the password.
  ///
  /// Deliberately not an auto-increment integer. The id is the name of a
  /// Keystore entry, so it has to survive export, re-import and any future
  /// re-numbering of rows; a row id that a database could reassign would
  /// eventually point at someone else's password.
  TextColumn get id => text()();

  /// The user's label for this server.
  TextColumn get displayName => text().withDefault(const Constant(''))();

  /// Hostname, `.local` name, or IPv4/IPv6 literal.
  TextColumn get host => text()();

  /// TCP port; 445 unless the user changed it.
  IntColumn get port =>
      integer().withDefault(const Constant(SmbTarget.defaultPort))();

  /// NTLM domain or workgroup, when the server wants one.
  TextColumn get domain => text().nullable()();

  /// The account to authenticate as. Null for a guest profile.
  TextColumn get username => text().nullable()();

  /// Whether to connect anonymously.
  BoolColumn get useGuest => boolean().withDefault(const Constant(false))();

  /// The share to open on connecting, when the user named one.
  TextColumn get defaultShare => text().nullable()();

  /// The lowest SMB dialect this profile will accept, by [SmbDialect.wireName].
  ///
  /// Stored as the wire name rather than the enum's index, because an index is
  /// a promise about declaration order that a later edit would quietly break.
  TextColumn get minimumDialect =>
      text().withDefault(Constant(SmbDialect.smb2.wireName))();

  /// Whether to require SMB signing. On by default, per section 5.
  BoolColumn get signing => boolean().withDefault(const Constant(true))();

  /// Whether to require SMB3 encryption.
  BoolColumn get encryption => boolean().withDefault(const Constant(false))();

  /// Whether to show `$` administrative shares in the share list.
  BoolColumn get showAdministrativeShares =>
      boolean().withDefault(const Constant(false))();

  /// The user's chosen position in the list.
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// The transfer queue.
///
/// Section 4.3 requires this to survive process death, which is the whole
/// reason it is a table and not a list in memory: the acceptance test is that
/// killing the app mid-download and relaunching resumes from the offset.
///
/// Rows are kept after they complete so the user can see what happened, and
/// so a repeat download can tell it is a repeat.
@TableIndex(name: 'transfer_rows_state', columns: {#state})
@TableIndex(name: 'transfer_rows_queue_position', columns: {#queuePosition})
class TransferRows extends Table {
  /// A random identifier, generated when the item is enqueued.
  TextColumn get id => text()();

  /// `download` or `upload`, by [TransferDirection.wireName].
  TextColumn get direction => text()();

  /// The server this transfer belongs to.
  ///
  /// A real foreign key, so deleting a server cannot leave transfers
  /// pointing at credentials and a host that no longer exist. `PRAGMA
  /// foreign_keys` is set on every open for exactly this.
  TextColumn get serverId =>
      text().references(ServerRows, #id, onDelete: KeyAction.cascade)();

  /// The share the remote path lives in.
  TextColumn get share => text()();

  /// The path within [share], with no leading separator.
  TextColumn get remotePath => text()();

  /// Where the finished bytes go.
  ///
  /// A filesystem path on iOS, and on Android either a path or the
  /// `content://` URI that MediaStore or SAF handed back. Null until the
  /// destination has been resolved.
  TextColumn get localTarget => text().nullable()();

  /// The name the finished file should have.
  TextColumn get fileName => text()();

  /// The remote size in bytes, or null before the file has been stat'ed.
  ///
  /// 64-bit, because section 4.3's acceptance test is a 5 GB file and
  /// SQLite's INTEGER is already 64-bit.
  IntColumn get totalBytes => integer().nullable()();

  /// The remote file's last-modified time, in UTC.
  ///
  /// Stored with the size because the pair is what validates a resume: if
  /// either moved while the app was dead, the partial bytes describe a file
  /// that no longer exists and the transfer restarts.
  DateTimeColumn get remoteModified => dateTime().nullable()();

  /// How many bytes have been transferred and flushed.
  ///
  /// Only ever advanced after the bytes are on disk. A count ahead of the
  /// file would resume from an offset whose bytes were never written, and
  /// produce a corrupt file that passes a size check.
  IntColumn get bytesDone => integer().withDefault(const Constant(0))();

  /// The state, by [TransferState.wireName].
  TextColumn get state =>
      text().withDefault(Constant(TransferState.queued.wireName))();

  /// The failure kind, by `SmbFailureKind.name`, when the item failed.
  ///
  /// The kind and not the message. `FailureMessages` turns a kind into words
  /// in the user's language at display time, so persisting the message would
  /// store English text and then show it to an Italian user -- a queue that
  /// changes language depending on when each item failed.
  TextColumn get failureKind => text().nullable()();

  /// The NT status the server returned, when it gave one.
  TextColumn get failureNtStatus => text().nullable()();

  /// Any extra detail worth keeping for a bug report. Already redacted.
  TextColumn get failureDetail => text().nullable()();

  /// The user's position in the queue; lower runs first.
  IntColumn get queuePosition => integer().withDefault(const Constant(0))();

  /// `ConflictPolicy.wireName`: what to do if an upload's target exists.
  ///
  /// Stored because the user answers the conflict dialog once and the upload
  /// it applies to may not start for minutes, or until after a restart.
  /// Defaults to `fail`, which is how a collision is reported back rather
  /// than guessed at.
  TextColumn get conflict => text().withDefault(const Constant('fail'))();

  /// When the item was enqueued.
  DateTimeColumn get createdAt => dateTime()();

  /// When it first began moving bytes.
  DateTimeColumn get startedAt => dateTime().nullable()();

  /// When it reached a terminal state.
  DateTimeColumn get finishedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Where the user stopped watching a file (section 4.4.2's resume SHOULD).
///
/// Keyed by (server, share, path) rather than by a listing id, because the
/// user comes back days later through a fresh browse and the id is gone.
///
/// Not a foreign key on [ServerRows], unlike [TransferRows]: a position is
/// harmless state that should survive a server being removed and re-added
/// with the same id, and cascading a delete here would lose a watch history
/// for an edit to a hostname. The row is dead weight at worst, and "clear
/// watch history" in settings removes it.
class ResumeRows extends Table {
  /// The server profile's id.
  TextColumn get serverId => text()();

  /// The share the file is on.
  TextColumn get share => text()();

  /// The share-relative path, as `SmbPath.libraryPath` spells it.
  TextColumn get path => text()();

  /// How far in the player had got, in milliseconds.
  IntColumn get positionMillis => integer()();

  /// When it was last written, for a future prune.
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {serverId, share, path};
}

/// The app's drift database.
@DriftDatabase(tables: [ServerRows, TransferRows, ResumeRows])
class AppDatabase extends _$AppDatabase {
  /// Opens the database over [e].
  new(super.e);

  /// Opens the real on-disk database in the app's support directory.
  ///
  /// The support directory rather than documents: these rows are app state,
  /// not user files, and on iOS the documents directory is visible to the
  /// user through file sharing.
  factory open() => AppDatabase(
    LazyDatabase(() async {
      final dir = await getApplicationSupportDirectory();
      return NativeDatabase.createInBackground(
        File(p.join(dir.path, 'sambago.sqlite')),
      );
    }),
  );

  /// Opens a throwaway in-memory database, for tests.
  factory memory() => AppDatabase(NativeDatabase.memory());

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      // 1 -> 2 adds the transfer queue. Additive, so there is nothing to
      // rewrite; an existing install keeps its servers and gains an empty
      // queue.
      //
      // `createTable` builds the table as it is declared *today*, so a
      // database coming from version 1 already has every column that later
      // steps add. Each later step on this table is therefore guarded by
      // `from >= 2`; without that, v1 -> v3 or later failed with "duplicate
      // column name: conflict" (found by test/core/db/migration_test.dart).
      //
      // `createTable` does not create the table's `@TableIndex` indexes
      // either; they are separate schema entities, so they are created here.
      if (from < 2) {
        await m.createTable(transferRows);
        await m.createIndex(transferRowsState);
        await m.createIndex(transferRowsQueuePosition);
      }
      // 2 -> 3 adds the upload conflict policy. Also additive: the column
      // has a default, so rows written before M3 read back as `fail`, which
      // is the right answer for a download (it never consults the column)
      // and the only safe one for an upload queued by a build that could not
      // have asked the question.
      if (from >= 2 && from < 3) {
        await m.addColumn(transferRows, transferRows.conflict);
      }
      // 3 -> 4 adds remembered playback positions. A new table, so an
      // existing install simply starts with no watch history.
      if (from < 4) {
        await m.createTable(resumeRows);
      }
    },
    beforeOpen: (details) async {
      // Enforced per connection rather than per schema: SQLite defaults
      // foreign keys *off* and the setting does not persist in the file, so
      // it has to be set every time the database is opened. There are no
      // references yet, but M2's transfer queue points at these rows and the
      // pragma has to already be in place when it does. TransferRows
      // references ServerRows with ON DELETE CASCADE and relies on it.
      await customStatement('PRAGMA foreign_keys = ON');

      // Two connections open this file at once: the UI isolate's, and the
      // transfer foreground service's, which is a separate Flutter engine
      // with no way to share the first (section 3.3). The defaults do not
      // survive that.
      //
      // WAL lets the service write progress while the UI reads the queue,
      // instead of the rollback journal's one-at-a-time locking. The busy
      // timeout covers the moments WAL still serialises -- a checkpoint, or
      // two writers -- where the default is to fail the statement
      // immediately rather than wait at all.
      await customStatement('PRAGMA journal_mode = WAL');
      await customStatement('PRAGMA busy_timeout = 5000');
    },
  );

  /// Whether sqlite3 could be loaded at all, with its version.
  ///
  /// `sqlite3` ships its own prebuilt library, so a failure here means the
  /// native asset did not make it into the bundle -- which is a packaging
  /// problem, not a database one, and worth distinguishing in diagnostics.
  static String get sqliteVersion => sqlite3.version.libVersion;
}

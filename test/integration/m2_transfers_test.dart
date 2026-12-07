@Tags(['integration'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/download_worker.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Section 4.3's download acceptance tests, against the real Samba matrix.
///
/// These are the claims the unit tests cannot make, because they turn on what
/// a real server does with a real offset read: that a resume appends at the
/// right place, that a changed file restarts rather than being corrupted, and
/// that an offset past 4 GiB works at all.
///
/// Skips cleanly when the matrix is not running, per section 10.2. Start it
/// with `./test_server/up.sh`.
void main() {
  final host = Platform.environment['SMB_TEST_HOST'] ?? '127.0.0.1';
  const port = 1445;

  /// A 1 MiB file whose bytes depend on their position, so a wrong offset
  /// produces a file of the right *length* and the wrong contents -- the one
  /// corruption a size check cannot catch.
  const patternFile = 'pattern-1MiB.bin';
  const patternBytes = 1024 * 1024;

  /// 5 GiB sparse, with 'ENDOFSPARSEFILE1' in its final 16 bytes.
  const sparseFile = 'large/sparse-5GiB.bin';
  const sparseBytes = 5 * 1024 * 1024 * 1024;
  const sparseMarker = 'ENDOFSPARSEFILE1';

  var available = false;
  var noServer = 'the Samba test matrix is not running';
  late Directory root;
  late Directory parts;
  late Directory out;

  setUpAll(() async {
    available = await _reachable(host, port);
    if (!available) {
      noServer =
          'the Samba test matrix is not running on $host:$port; '
          'start it with ./test_server/up.sh';
    }
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('m2_transfers');
    parts = Directory('${root.path}/parts')..createSync();
    out = Directory('${root.path}/out')..createSync();
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  SmbTarget target() =>
      SmbTarget(host: host, share: 'public', port: port, useGuest: true);

  TransferItem anItem({
    String id = 't1',
    String remotePath = patternFile,
    String fileName = patternFile,
  }) => TransferItem(
    id: id,
    direction: TransferDirection.download,
    serverId: 's1',
    share: 'public',
    remotePath: remotePath,
    fileName: fileName,
    createdAt: DateTime.now().toUtc(),
  );

  DownloadWorker workerOver(SmbRepository session) => DownloadWorker(
    session: session,
    destination: DirectoryDestination(directory: out),
    partDirectory: parts,
  );

  /// The file's real bytes, read straight through the library.
  ///
  /// `readAll` rather than `download`, which writes to a file and returns a
  /// count: what these tests compare against is the content.
  Future<Uint8List> remoteBytes(SmbRepository session, String path) async {
    final parsed = _expectOk(SmbPath.parse(path));
    // The type argument is written out: inferred from the return context it
    // becomes `FutureOr<Uint8List>`, which the analyzer then reads as a
    // future returned without an await.
    return _expectOk<Uint8List>(await session.readAll(parsed));
  }

  group('a download', () {
    test('lands byte-identical to the file on the server', () async {
      final session = DartSmb2Repository(target: target());
      addTearDown(session.disconnect);

      final expected = await remoteBytes(session, patternFile);
      final outcome = _expectOk(await workerOver(session).run(anItem()));

      expect(outcome.decision, ResumeDecision.fresh);
      expect(outcome.item.state, TransferState.completed);
      expect(outcome.item.bytesDone, patternBytes);

      final published = File(outcome.published!.location);
      expect(published.existsSync(), isTrue);
      expect(published.readAsBytesSync(), equals(expected));
      // Section 4.3: no partial file is left behind.
      expect(DownloadWorker.partFileIn(parts, 't1').existsSync(), isFalse);
    }, skip: available ? null : noServer);

    test('resumes at the right offset, not merely the right length', () async {
      final session = DartSmb2Repository(target: target());
      addTearDown(session.disconnect);

      final expected = await remoteBytes(session, patternFile);
      // Half a file already on disk, as an interrupted download would leave.
      const half = patternBytes ~/ 2;
      DownloadWorker.partFileIn(parts, 't1')
        ..createSync()
        ..writeAsBytesSync(expected.sublist(0, half));

      final outcome = _expectOk(await workerOver(session).run(anItem()));

      expect(outcome.decision, ResumeDecision.resumed);
      // The assertion that matters. An append at the wrong offset gives a
      // file of exactly the right size and the wrong bytes throughout.
      expect(
        File(outcome.published!.location).readAsBytesSync(),
        equals(expected),
      );
    }, skip: available ? null : noServer);

    test(
      'restarts rather than appending when the part file is wrong',
      () async {
        final session = DartSmb2Repository(target: target());
        addTearDown(session.disconnect);

        final expected = await remoteBytes(session, patternFile);
        // The right length for a *different* file: the item claims a size that
        // does not match what the server reports.
        DownloadWorker.partFileIn(parts, 't1')
          ..createSync()
          ..writeAsBytesSync(Uint8List(1024));

        final outcome = _expectOk(
          await workerOver(session).run(
            anItem().copyWith(
              totalBytes: 999,
              remoteModified: DateTime.utc(2000),
            ),
          ),
        );

        expect(outcome.decision, ResumeDecision.restarted);
        expect(outcome.restartReason, RestartReason.sizeChanged);
        expect(
          File(outcome.published!.location).readAsBytesSync(),
          equals(expected),
        );
      },
      skip: available ? null : noServer,
    );

    test('an interrupted download resumes from where it stopped', () async {
      final session = DartSmb2Repository(target: target());
      addTearDown(session.disconnect);

      final expected = await remoteBytes(session, patternFile);

      // Cancelled part-way, which is what process death looks like to the
      // worker: the `.part` file survives and the attempt returns a failure.
      final cancel = CancelToken();
      final first = await workerOver(session).run(
        anItem(),
        cancel: cancel,
        onProgress: (bytesDone, total, rate) {
          if (bytesDone > 0) cancel.cancel();
        },
      );
      expect(first, isA<Err<DownloadOutcome>>());

      final partial = DownloadWorker.partFileIn(parts, 't1');
      final stoppedAt = partial.existsSync() ? partial.lengthSync() : 0;

      // Section 4.3's acceptance test: relaunch, and it continues.
      final second = _expectOk(await workerOver(session).run(anItem()));

      expect(
        File(second.published!.location).readAsBytesSync(),
        equals(expected),
        reason: 'stopped at $stoppedAt bytes and resumed from there',
      );
    }, skip: available ? null : noServer);
  });

  group('64-bit offsets', () {
    test('a resume past 4 GiB reads the right final bytes', () async {
      final session = DartSmb2Repository(target: target());
      addTearDown(session.disconnect);

      // A sparse local file standing in for 5 GiB already fetched, so the
      // resume has only the last 16 bytes left to read. This is what makes
      // the test affordable: it proves the offset arithmetic without moving
      // 5 GiB over the wire or holding it on disk.
      const resumeAt = sparseBytes - 16;
      final partial = DownloadWorker.partFileIn(parts, 't2');
      partial.openSync(mode: FileMode.write)
        ..truncateSync(resumeAt)
        ..closeSync();
      expect(partial.lengthSync(), resumeAt);

      final outcome = _expectOk(
        await workerOver(
          session,
        ).run(anItem(id: 't2', remotePath: sparseFile, fileName: 'sparse.bin')),
      );

      expect(outcome.decision, ResumeDecision.resumed);
      expect(outcome.item.bytesDone, sparseBytes);

      final published = File(outcome.published!.location);
      expect(published.lengthSync(), sparseBytes);
      // The marker the dataset puts in the final 16 bytes. Reading it back
      // means the offset really was 5 GiB and not that modulo 2^32.
      final tail = published.openSync();
      final bytes = (tail..setPositionSync(resumeAt)).readSync(16);
      tail.closeSync();
      expect(String.fromCharCodes(bytes), sparseMarker);
    }, skip: available ? null : noServer);
  });

  group('the queue', () {
    test(
      'runs two downloads to completion through the real scheduler',
      () async {
        final db = AppDatabase.memory();
        addTearDown(db.close);
        final credentials = _GuestCredentials();
        final servers = DriftServerRepository(
          database: db,
          credentialStore: credentials,
        );
        await servers.save(
          ServerProfile(
            id: 's1',
            displayName: 'test matrix',
            host: host,
            port: port,
            useGuest: true,
          ),
        );
        final transfers = DriftTransferRepository(database: db);
        final queue = TransferQueue(
          repository: transfers,
          sessions: SmbTransferSessions(
            servers: servers,
            credentials: credentials,
          ),
          partDirectory: parts,
          destination: () => DirectoryDestination(directory: out),
        );
        addTearDown(queue.dispose);

        await queue.start();
        await queue.enqueueDownload(
          serverId: 's1',
          share: 'public',
          remotePath: patternFile,
          fileName: 'one.bin',
        );
        await queue.enqueueDownload(
          serverId: 's1',
          share: 'public',
          remotePath: patternFile,
          fileName: 'two.bin',
        );

        await _until(() async {
          final items = await transfers.loadAll();
          return items.length == 2 &&
              items.every((i) => i.state == TransferState.completed);
        });

        final items = await transfers.loadAll();
        expect(
          items.map((i) => i.state),
          everyElement(TransferState.completed),
        );
        expect(items.map((i) => i.bytesDone), everyElement(patternBytes));
        // Two different names, so neither overwrote the other.
        expect(out.listSync().map((e) => e.path.split('/').last).toSet(), {
          'one.bin',
          'two.bin',
        });
      },
      skip: available ? null : noServer,
    );
  });
}

/// A credential store for a guest server, which needs none.
class _GuestCredentials implements CredentialStore {
  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> delete(String key) async {}

  @override
  Future<bool> has(String profileId) async => false;
}

/// Waits for [condition], or fails the test.
///
/// The queue is driven by its own callbacks rather than by the test, so there
/// is nothing to await: polling is the honest way to wait for it.
Future<void> _until(
  Future<bool> Function() condition, {
  Duration timeout = const Duration(seconds: 60),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (await condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  fail('timed out after ${timeout.inSeconds}s waiting for the queue');
}

Future<bool> _reachable(String host, int port) async {
  try {
    final socket = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 2),
    );
    socket.destroy();
    return true;
  } on Object {
    return false;
  }
}

T _expectOk<T>(Result<T> result) {
  switch (result) {
    case Ok(:final value):
      return value;
    case Err(:final failure):
      final detail = failure.technicalDetail;
      fail(
        'expected Ok but got ${failure.runtimeType}: ${failure.message}'
        '${detail == null ? '' : ' ($detail)'}',
      );
  }
}

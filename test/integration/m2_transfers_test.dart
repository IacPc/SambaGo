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
import 'package:samba_go/features/transfers/application/transfer_worker.dart';
import 'package:samba_go/features/transfers/application/upload_source.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../support/fake_connectivity.dart';
import 'matrix.dart';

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
  // The queue subscribes to connectivity, and cancelling that subscription
  // goes through a platform channel even when the stream is a fake's -- so the
  // binding has to exist before any queue is disposed.
  TestWidgetsFlutterBinding.ensureInitialized();

  /// A 1 MiB file whose bytes depend on their position, so a wrong offset
  /// produces a file of the right *length* and the wrong contents -- the one
  /// corruption a size check cannot catch.
  const patternFile = 'pattern-1MiB.bin';
  const patternBytes = 1024 * 1024;

  /// The same pattern at 32 MiB. Needed where a download has to be cancelled
  /// part-way: 1 MiB over loopback can arrive inside a single SMB chunk, so a
  /// cancel fired from the first progress report lands after the file is
  /// already whole and the test proves nothing.
  const bigPatternFile = 'pattern-32MiB.bin';

  /// 5 GiB sparse, with 'ENDOFSPARSEFILE1' in its final 16 bytes.
  const sparseFile = 'large/sparse-5GiB.bin';
  const sparseBytes = 5 * 1024 * 1024 * 1024;
  const sparseMarker = 'ENDOFSPARSEFILE1';

  late Directory root;
  late Directory parts;
  late Directory out;

  setUp(() {
    root = Directory.systemTemp.createTempSync('m2_transfers');
    parts = Directory('${root.path}/parts')..createSync();
    out = Directory('${root.path}/out')..createSync();
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  SmbTarget target() => SmbTarget(
    host: matrixHost,
    share: 'public',
    port: matrixPort,
    useGuest: true,
  );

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
    final parsed = expectOk(SmbPath.parse(path));
    // The type argument is written out: inferred from the return context it
    // becomes `FutureOr<Uint8List>`, which the analyzer then reads as a
    // future returned without an await.
    return expectOk<Uint8List>(await session.readAll(parsed));
  }

  group('a download', () {
    matrixTest('lands byte-identical to the file on the server', () async {
      final session = DartSmb2Repository(target: target());
      addTearDown(session.disconnect);

      final expected = await remoteBytes(session, patternFile);
      final outcome = expectOk(await workerOver(session).run(anItem()));

      expect(outcome.decision, ResumeDecision.fresh);
      expect(outcome.item.state, TransferState.completed);
      expect(outcome.item.bytesDone, patternBytes);

      final published = File(outcome.published!.location);
      expect(published.existsSync(), isTrue);
      expect(published.readAsBytesSync(), equals(expected));
      // Section 4.3: no partial file is left behind.
      expect(DownloadWorker.partFileIn(parts, 't1').existsSync(), isFalse);
    });

    matrixTest(
      'resumes at the right offset, not merely the right length',
      () async {
        final session = DartSmb2Repository(target: target());
        addTearDown(session.disconnect);

        final expected = await remoteBytes(session, patternFile);
        // Half a file already on disk, as an interrupted download would leave.
        const half = patternBytes ~/ 2;
        DownloadWorker.partFileIn(parts, 't1')
          ..createSync()
          ..writeAsBytesSync(expected.sublist(0, half));

        final outcome = expectOk(await workerOver(session).run(anItem()));

        expect(outcome.decision, ResumeDecision.resumed);
        // The assertion that matters. An append at the wrong offset gives a
        // file of exactly the right size and the wrong bytes throughout.
        expect(
          File(outcome.published!.location).readAsBytesSync(),
          equals(expected),
        );
      },
    );

    matrixTest(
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

        final outcome = expectOk(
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
    );

    matrixTest(
      'an interrupted download resumes from where it stopped',
      () async {
        final session = DartSmb2Repository(target: target());
        addTearDown(session.disconnect);

        final expected = await remoteBytes(session, bigPatternFile);

        // Cancelled part-way, which is what process death looks like to the
        // worker: the `.part` file survives and the attempt returns a failure.
        // `progressInterval: Duration.zero` so every chunk reports, rather than
        // one report every 250 ms by which time a fast link is finished.
        final cancel = CancelToken();
        final first =
            await DownloadWorker(
              session: session,
              destination: DirectoryDestination(directory: out),
              partDirectory: parts,
              progressInterval: Duration.zero,
            ).run(
              anItem(remotePath: bigPatternFile),
              cancel: cancel,
              onProgress: (bytesDone, total, rate) {
                if (bytesDone > 0) cancel.cancel();
              },
            );
        expect(first, isA<Err<TransferOutcome>>());

        final partial = DownloadWorker.partFileIn(parts, 't1');
        final stoppedAt = partial.existsSync() ? partial.lengthSync() : 0;
        expect(
          stoppedAt,
          allOf(greaterThan(0), lessThan(expected.length)),
          reason: 'the cancel has to land mid-file for this to test a resume',
        );

        // Section 4.3's acceptance test: relaunch, and it continues.
        final second = expectOk(
          await workerOver(session).run(anItem(remotePath: bigPatternFile)),
        );

        expect(
          File(second.published!.location).readAsBytesSync(),
          equals(expected),
          reason: 'stopped at $stoppedAt bytes and resumed from there',
        );
      },
    );
  });

  group('64-bit offsets', () {
    matrixTest('a resume past 4 GiB reads the right final bytes', () async {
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

      final outcome = expectOk(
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
    });
  });

  group('the queue', () {
    matrixTest(
      'runs two downloads to completion through the real scheduler',
      () async {
        final db = AppDatabase.memory();
        addTearDown(db.close);
        final connectivity = FakeConnectivity();
        addTearDown(connectivity.dispose);
        final credentials = _GuestCredentials();
        final servers = DriftServerRepository(
          database: db,
          credentialStore: credentials,
        );
        await servers.save(
          ServerProfile(
            id: 's1',
            displayName: 'test matrix',
            host: matrixHost,
            port: matrixPort,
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
          uploadSource: PlatformUploadSource(stagingDirectory: parts),
          destination: () => DirectoryDestination(directory: out),
          // The real plugin needs a running platform; what this test is about
          // is the scheduler, so connectivity is a fake that says "wifi".
          connectivity: connectivity,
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

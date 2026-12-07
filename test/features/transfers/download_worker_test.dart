// Section 4.3's resume rules, which are the part of the transfer code where a
// bug produces a file that is the right size and wrong inside -- the one
// failure a size check cannot catch. These tests assert on the *bytes*, not
// just the byte count.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/download_worker.dart';
import 'package:samba_go/features/transfers/application/transfer_worker.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';

void main() {
  late Directory root;
  late Directory partDir;
  late Directory outDir;
  late FakeSmbRepository smb;
  late DownloadWorker worker;

  /// A file whose byte at position i is i % 251, so a wrong offset shows up
  /// as wrong *content* rather than as a wrong length.
  Uint8List pattern(int size, {int from = 0}) =>
      Uint8List.fromList([for (var i = 0; i < size; i++) (from + i) % 251]);

  setUp(() {
    root = Directory.systemTemp.createTempSync('sambago_dl_test');
    partDir = Directory('${root.path}/parts')..createSync();
    outDir = Directory('${root.path}/out')..createSync();
    // A small chunk size, because the fake checks its injected fault and
    // its cancel token once per chunk: with the 64 KiB default, a test file
    // smaller than one chunk is delivered whole and neither is ever seen.
    smb = FakeSmbRepository(chunkSize: 1024);
    worker = DownloadWorker(
      session: smb,
      destination: DirectoryDestination(directory: outDir),
      partDirectory: partDir,
      // Small, so a test can exercise a flush boundary without a big file.
      flushEvery: 1024,
      progressInterval: Duration.zero,
    );
  });

  tearDown(() => root.deleteSync(recursive: true));

  TransferItem item({
    String id = 't1',
    String remotePath = 'movie.mp4',
    String fileName = 'movie.mp4',
    int? totalBytes,
    DateTime? remoteModified,
    int bytesDone = 0,
  }) => TransferItem(
    id: id,
    direction: TransferDirection.download,
    serverId: 's1',
    share: 'media',
    remotePath: remotePath,
    fileName: fileName,
    totalBytes: totalBytes,
    remoteModified: remoteModified,
    bytesDone: bytesDone,
    createdAt: DateTime.utc(2026),
  );

  File published(String name) => File('${outDir.path}/$name');

  group('a clean download', () {
    test('writes every byte and publishes it', () async {
      final bytes = pattern(8000);
      smb.addNode('movie.mp4', FakeNode.file(bytes: bytes));

      final result = await worker.run(item());

      expect(result, isA<Ok<TransferOutcome>>());
      final outcome = (result as Ok<TransferOutcome>).value;
      expect(outcome.decision, ResumeDecision.fresh);
      expect(outcome.item.state, TransferState.completed);
      expect(outcome.item.bytesDone, 8000);
      expect(published('movie.mp4').readAsBytesSync(), bytes);
    });

    test('leaves no .part file behind', () async {
      smb.addNode('movie.mp4', FakeNode.file(bytes: pattern(2000)));
      await worker.run(item());
      expect(partDir.listSync(), isEmpty);
    });

    test('records the remote size and mtime on the item', () async {
      final when = DateTime.utc(2026, 3, 4, 5, 6, 7);
      smb.addNode(
        'movie.mp4',
        FakeNode.file(bytes: pattern(500), modified: when),
      );
      final outcome = (await worker.run(item()) as Ok<TransferOutcome>).value;
      expect(outcome.item.totalBytes, 500);
      expect(outcome.item.remoteModified, when);
    });

    test('handles a zero-byte file', () async {
      // An empty file is a real thing to download, and the obvious
      // implementation asks for a read at EOF, which some servers refuse.
      smb.addNode('empty.txt', FakeNode.file(bytes: Uint8List(0)));
      final result = await worker.run(
        item(remotePath: 'empty.txt', fileName: 'empty.txt'),
      );
      expect(result, isA<Ok<TransferOutcome>>());
      expect(published('empty.txt').existsSync(), isTrue);
      expect(published('empty.txt').lengthSync(), 0);
    });

    test('reports progress that ends at the total', () async {
      smb.addNode('movie.mp4', FakeNode.file(bytes: pattern(5000)));
      final seen = <int>[];
      await worker.run(
        item(),
        onProgress: (done, total, rate) {
          seen.add(done);
          expect(total, 5000);
        },
      );
      expect(seen, isNotEmpty);
      expect(seen.last, 5000);
      expect(seen, equals(seen.toList()..sort()), reason: 'never goes back');
    });
  });

  group('resuming', () {
    test(
      'continues from the partial file and produces the whole file',
      () async {
        final bytes = pattern(8000);
        smb.addNode('movie.mp4', FakeNode.file(bytes: bytes));
        // A partial file holding the first 3000 correct bytes.
        File('${partDir.path}/t1.part')
            .writeAsBytesSync(bytes.sublist(0, 3000));

        final outcome = (await worker.run(
          item(totalBytes: 8000, remoteModified: DateTime.utc(2026)),
        ) as Ok<TransferOutcome>).value;

        expect(outcome.decision, ResumeDecision.resumed);
        // The whole point: the published bytes must equal the source, which
        // only holds if the resumed read started at exactly 3000.
        expect(published('movie.mp4').readAsBytesSync(), bytes);
      },
    );

    test('asks the server only for the bytes it is missing', () async {
      final bytes = pattern(8000);
      smb.addNode('movie.mp4', FakeNode.file(bytes: bytes));
      File('${partDir.path}/t1.part').writeAsBytesSync(bytes.sublist(0, 3000));
      smb.resetTelemetry();

      await worker.run(
        item(totalBytes: 8000, remoteModified: DateTime.utc(2026)),
      );

      // Re-fetching from zero would also produce a correct file, so content
      // alone cannot prove a resume happened. The read offset can.
      expect(smb.reads.single.offset, 3000);
    });

    test('trusts the file length over the recorded count', () async {
      // The state after a kill between the disk write and the database
      // update. The row says 1000; the file holds 3000 good bytes. Resuming
      // at 1000 would duplicate 2000 bytes and corrupt the file at the right
      // length.
      final bytes = pattern(8000);
      smb.addNode('movie.mp4', FakeNode.file(bytes: bytes));
      File('${partDir.path}/t1.part').writeAsBytesSync(bytes.sublist(0, 3000));

      await worker.run(
        item(
          totalBytes: 8000,
          remoteModified: DateTime.utc(2026),
          bytesDone: 1000,
        ),
      );

      expect(published('movie.mp4').readAsBytesSync(), bytes);
    });

    test('does nothing when the partial file is already complete', () async {
      final bytes = pattern(4000);
      smb.addNode('movie.mp4', FakeNode.file(bytes: bytes));
      File('${partDir.path}/t1.part').writeAsBytesSync(bytes);
      smb.resetTelemetry();

      final outcome = (await worker.run(
        item(totalBytes: 4000, remoteModified: DateTime.utc(2026)),
      ) as Ok<TransferOutcome>).value;

      expect(smb.reads, isEmpty, reason: 'nothing left to fetch');
      expect(outcome.item.state, TransferState.completed);
      expect(published('movie.mp4').readAsBytesSync(), bytes);
    });

    test('an empty .part file is treated as a fresh start', () async {
      smb.addNode('movie.mp4', FakeNode.file(bytes: pattern(1000)));
      File('${partDir.path}/t1.part').writeAsBytesSync(Uint8List(0));
      final outcome = (await worker.run(
        item(totalBytes: 1000, remoteModified: DateTime.utc(2026)),
      ) as Ok<TransferOutcome>).value;
      expect(outcome.decision, ResumeDecision.fresh);
    });
  });

  group('restarting', () {
    test('starts over when the remote size changed', () async {
      // The file on the server is not the file those bytes came from.
      final bytes = pattern(6000);
      smb.addNode('movie.mp4', FakeNode.file(bytes: bytes));
      File('${partDir.path}/t1.part').writeAsBytesSync(pattern(3000));

      final outcome = (await worker.run(
        item(totalBytes: 9999, remoteModified: DateTime.utc(2026)),
      ) as Ok<TransferOutcome>).value;

      expect(outcome.decision, ResumeDecision.restarted);
      expect(outcome.restartReason, RestartReason.sizeChanged);
      expect(published('movie.mp4').readAsBytesSync(), bytes);
    });

    test('starts over when the remote mtime moved', () async {
      final bytes = pattern(6000);
      smb.addNode(
        'movie.mp4',
        FakeNode.file(bytes: bytes, modified: DateTime.utc(2026, 6)),
      );
      File('${partDir.path}/t1.part').writeAsBytesSync(pattern(3000));

      final outcome = (await worker.run(
        item(totalBytes: 6000, remoteModified: DateTime.utc(2026)),
      ) as Ok<TransferOutcome>).value;

      expect(outcome.decision, ResumeDecision.restarted);
      expect(outcome.restartReason, RestartReason.modifiedTimeChanged);
      expect(published('movie.mp4').readAsBytesSync(), bytes);
    });

    test('tolerates sub-second mtime differences', () async {
      // SMB carries 100ns timestamps; SQLite and a round trip do not all
      // preserve them. Restarting a 5 GB download over digits nobody set
      // would be an expensive bug.
      final bytes = pattern(6000);
      smb.addNode(
        'movie.mp4',
        FakeNode.file(
          bytes: bytes,
          modified: DateTime.utc(2026, 6, 1, 12, 0, 0, 750),
        ),
      );
      File('${partDir.path}/t1.part').writeAsBytesSync(bytes.sublist(0, 3000));

      final outcome = (await worker.run(
        item(
          totalBytes: 6000,
          remoteModified: DateTime.utc(2026, 6, 1, 12, 0, 0, 125),
        ),
      ) as Ok<TransferOutcome>).value;

      expect(outcome.decision, ResumeDecision.resumed);
      expect(published('movie.mp4').readAsBytesSync(), bytes);
    });

    test(
      'starts over when the partial file is longer than the remote',
      () async {
        final bytes = pattern(1000);
        smb.addNode('movie.mp4', FakeNode.file(bytes: bytes));
        File('${partDir.path}/t1.part').writeAsBytesSync(pattern(5000));

        final outcome = (await worker.run(
          item(totalBytes: 1000, remoteModified: DateTime.utc(2026)),
        ) as Ok<TransferOutcome>).value;

        expect(outcome.decision, ResumeDecision.restarted);
        expect(outcome.restartReason, RestartReason.partFileUnusable);
        expect(published('movie.mp4').readAsBytesSync(), bytes);
      },
    );
  });

  group('failures', () {
    test('a missing remote file fails before touching the disk', () async {
      final result = await worker.run(item(remotePath: 'gone.mp4'));
      expect(result, isA<Err<TransferOutcome>>());
      expect(
        (result as Err<TransferOutcome>).failure,
        isA<SmbFailure>().having(
          (f) => f.kind,
          'kind',
          SmbFailureKind.notFound,
        ),
      );
      expect(partDir.listSync(), isEmpty);
    });

    test('a directory is refused rather than downloaded', () async {
      smb.addNode('folder', FakeNode.directory());
      final result = await worker.run(item(remotePath: 'folder'));
      expect(result, isA<Err<TransferOutcome>>());
      expect(
        (result as Err<TransferOutcome>).failure,
        isA<InvalidPathFailure>(),
      );
    });

    test('a mid-stream failure keeps the partial file for a retry', () async {
      // The whole reason `.part` files exist: an interrupted 5 GB download
      // must not have to start again.
      smb
        ..addNode('movie.mp4', FakeNode.file(bytes: pattern(20000)))
        ..fault = const FakeFault(afterBytes: 4096);

      final result = await worker.run(item());

      expect(result, isA<Err<TransferOutcome>>());
      final part = File('${partDir.path}/t1.part');
      expect(part.existsSync(), isTrue);
      expect(part.lengthSync(), greaterThan(0));
      expect(published('movie.mp4').existsSync(), isFalse);
    });

    test('a retry after a mid-stream failure completes the file', () async {
      final bytes = pattern(20000);
      smb
        ..addNode('movie.mp4', FakeNode.file(bytes: bytes))
        ..fault = const FakeFault(afterBytes: 4096);

      final first = await worker.run(item());
      expect(first, isA<Err<TransferOutcome>>());

      final second = await worker.run(
        item(totalBytes: 20000, remoteModified: DateTime.utc(2026)),
      );

      expect(second, isA<Ok<TransferOutcome>>());
      expect(published('movie.mp4').readAsBytesSync(), bytes);
    });

    test('a cancelled download keeps nothing published', () async {
      // A per-chunk delay so the cancellation lands mid-stream rather than
      // after a loopback-speed read has already finished.
      final slow = FakeSmbRepository(
        chunkSize: 1024,
        chunkDelay: const Duration(milliseconds: 2),
      )..addNode('movie.mp4', FakeNode.file(bytes: pattern(100000)));
      final slowWorker = DownloadWorker(
        session: slow,
        destination: DirectoryDestination(directory: outDir),
        partDirectory: partDir,
      );

      final cancel = CancelToken();
      final running = slowWorker.run(item(), cancel: cancel);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancel.cancel();
      final result = await running;

      expect(result, isA<Err<TransferOutcome>>());
      expect(published('movie.mp4').existsSync(), isFalse);
      // The partial file survives: cancelling is the user's decision to make
      // through the queue, which calls discardPartial, not something the
      // worker decides for them on its way out.
      expect(File('${partDir.path}/t1.part').existsSync(), isTrue);
    });

    test('discardPartial removes the partial file', () async {
      // Section 4.3: cancelling leaves no partial file behind.
      File('${partDir.path}/t1.part').writeAsBytesSync(pattern(100));
      await worker.discardPartial(item());
      expect(File('${partDir.path}/t1.part').existsSync(), isFalse);
    });
  });

  group('publishing', () {
    test(
      'keeps both when the name is taken, rather than overwriting',
      () async {
        // Overwriting a file the user already had would be data loss, and a
        // download is not the place to ask.
        published('movie.mp4').writeAsStringSync('the original');
        smb.addNode('movie.mp4', FakeNode.file(bytes: pattern(300)));

        final outcome = (await worker.run(item()) as Ok<TransferOutcome>).value;

        expect(published('movie.mp4').readAsStringSync(), 'the original');
        expect(published('movie (1).mp4').lengthSync(), 300);
        expect(outcome.published!.location, endsWith('movie (1).mp4'));
        expect(outcome.published!.isPath, isTrue);
      },
    );

    test('keeps counting past the first duplicate', () async {
      published('movie.mp4').writeAsStringSync('a');
      published('movie (1).mp4').writeAsStringSync('b');
      smb.addNode('movie.mp4', FakeNode.file(bytes: pattern(10)));
      await worker.run(item());
      expect(published('movie (2).mp4').existsSync(), isTrue);
    });

    test('a name with no extension still gets a counter', () async {
      published('README').writeAsStringSync('a');
      smb.addNode('README', FakeNode.file(bytes: pattern(10)));
      await worker.run(item(remotePath: 'README', fileName: 'README'));
      expect(published('README (1)').existsSync(), isTrue);
    });
  });

  group('part file naming', () {
    test('is derived from the item id, not the filename', () async {
      // Two queued downloads of different files that happen to share a name
      // must not write to the same partial file.
      final a = worker.partFileFor(item(id: 'aaa', fileName: 'same.mp4'));
      final b = worker.partFileFor(item(id: 'bbb', fileName: 'same.mp4'));
      expect(a.path, isNot(b.path));
    });
  });
}

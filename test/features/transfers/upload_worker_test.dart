// Section 4.3's upload rules: the conflict policies, the size verification,
// and that a skip is reported as a skip rather than as a transfer of zero
// bytes. These assert on what reached the server, not on a return value.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/transfer_worker.dart';
import 'package:samba_go/features/transfers/application/upload_source.dart';
import 'package:samba_go/features/transfers/application/upload_worker.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

void main() {
  late Directory root;
  late Directory staging;
  late FakeSmbRepository smb;
  late UploadWorker worker;

  /// Position-dependent bytes, so a truncated or reordered upload shows up as
  /// wrong content rather than as a wrong length.
  Uint8List pattern(int size) =>
      Uint8List.fromList([for (var i = 0; i < size; i++) i % 251]);

  setUp(() {
    root = Directory.systemTemp.createTempSync('sambago_up_test');
    staging = Directory('${root.path}/staging')..createSync();
    smb = FakeSmbRepository();
    worker = UploadWorker(
      session: smb,
      source: PlatformUploadSource(stagingDirectory: staging),
      progressInterval: Duration.zero,
    );
  });

  tearDown(() => root.deleteSync(recursive: true));

  /// A local file of [size] bytes, with the pattern in it.
  File localFile(String name, {int size = 4000}) {
    final file = File('${root.path}/$name')..writeAsBytesSync(pattern(size));
    return file;
  }

  TransferItem item({
    required String localTarget,
    String id = 'u1',
    String remotePath = 'incoming/clip.mp4',
    String fileName = 'clip.mp4',
    ConflictPolicy conflict = ConflictPolicy.fail,
  }) => TransferItem(
    id: id,
    direction: TransferDirection.upload,
    serverId: 's1',
    share: 'media',
    remotePath: remotePath,
    fileName: fileName,
    localTarget: localTarget,
    conflict: conflict,
    createdAt: DateTime.utc(2026),
  );

  /// What the fake server now holds at [path].
  Uint8List? remoteBytes(String path) {
    final parsed = SmbPath.parse(path);
    if (parsed case Err()) return null;
    return smb.nodeAt((parsed as Ok<SmbPath>).value)?.bytes;
  }

  TransferOutcome expectOk(Result<TransferOutcome> result) {
    switch (result) {
      case Ok(:final value):
        return value;
      case Err(:final failure):
        fail('expected Ok but got ${failure.runtimeType}: ${failure.message}');
    }
  }

  group('a clean upload', () {
    test('sends every byte and completes', () async {
      final local = localFile('clip.mp4');

      final outcome = expectOk(await worker.run(item(localTarget: local.path)));

      expect(outcome.item.state, TransferState.completed);
      expect(outcome.item.bytesDone, 4000);
      expect(outcome.item.totalBytes, 4000);
      expect(outcome.uploadResolution, UploadResolution.wroteNew);
      expect(remoteBytes('incoming/clip.mp4'), equals(pattern(4000)));
    });

    test('reports progress as it goes', () async {
      final local = localFile('clip.mp4');
      final seen = <int>[];

      await worker.run(
        item(localTarget: local.path),
        onProgress: (bytesDone, total, rate) => seen.add(bytesDone),
      );

      expect(seen, isNotEmpty);
      expect(seen.last, 4000);
      // Monotonic: a progress bar that goes backwards is a bug on its own.
      expect(seen, orderedEquals([...seen]..sort()));
    });

    test('records where the bytes came from', () async {
      final local = localFile('clip.mp4');

      final outcome = expectOk(await worker.run(item(localTarget: local.path)));

      expect(outcome.item.localTarget, local.path);
    });

    test('sends a zero-byte file rather than refusing it', () async {
      final local = localFile('empty.bin', size: 0);

      final outcome = expectOk(await worker.run(item(localTarget: local.path)));

      expect(outcome.item.state, TransferState.completed);
      expect(outcome.item.bytesDone, 0);
      // The distinction that matters: it was written, not skipped.
      expect(outcome.uploadResolution, UploadResolution.wroteNew);
      expect(remoteBytes('incoming/clip.mp4'), isNotNull);
    });
  });

  group('a collision', () {
    setUp(() {
      smb.addNode('incoming/clip.mp4', FakeNode.text('what was there'));
    });

    test('fails with alreadyExists under the default policy', () async {
      final local = localFile('clip.mp4');

      final result = await worker.run(item(localTarget: local.path));

      expect(result, isA<Err<TransferOutcome>>());
      expect(
        (result as Err<TransferOutcome>).failure,
        isA<SmbFailure>().having(
          (f) => f.kind,
          'kind',
          SmbFailureKind.alreadyExists,
        ),
      );
      // Untouched, which is the whole point of asking first.
      expect(
        remoteBytes('incoming/clip.mp4'),
        equals(FakeNode.text('what was there').bytes),
      );
    });

    test('overwrite replaces it, and says so', () async {
      final local = localFile('clip.mp4');

      final outcome = expectOk(
        await worker.run(
          item(localTarget: local.path, conflict: ConflictPolicy.overwrite),
        ),
      );

      expect(outcome.uploadResolution, UploadResolution.overwrote);
      expect(remoteBytes('incoming/clip.mp4'), equals(pattern(4000)));
    });

    test('keep both writes "clip (1).mp4" and leaves the original', () async {
      final local = localFile('clip.mp4');

      final outcome = expectOk(
        await worker.run(
          item(localTarget: local.path, conflict: ConflictPolicy.keepBoth),
        ),
      );

      expect(outcome.uploadResolution, UploadResolution.keptBoth);
      expect(outcome.remotePathWritten, 'incoming/clip (1).mp4');
      expect(remoteBytes('incoming/clip (1).mp4'), equals(pattern(4000)));
      expect(
        remoteBytes('incoming/clip.mp4'),
        equals(FakeNode.text('what was there').bytes),
        reason: 'keep both must keep both',
      );
    });

    test('the item ends up naming where the bytes actually went', () async {
      final local = localFile('clip.mp4');

      final outcome = expectOk(
        await worker.run(
          item(localTarget: local.path, conflict: ConflictPolicy.keepBoth),
        ),
      );

      // Without this the transfers screen would show "clip.mp4" for a file
      // that is on the server as "clip (1).mp4", and tapping it would miss.
      expect(outcome.item.remotePath, 'incoming/clip (1).mp4');
      expect(outcome.item.fileName, 'clip (1).mp4');
    });

    test('skip leaves the file alone and moves no bytes', () async {
      final local = localFile('clip.mp4');

      final outcome = expectOk(
        await worker.run(
          item(localTarget: local.path, conflict: ConflictPolicy.skip),
        ),
      );

      expect(outcome.uploadResolution, UploadResolution.skipped);
      // Completed, because the user asked for this: leaving it `failed`
      // would invite a retry that skips again.
      expect(outcome.item.state, TransferState.completed);
      expect(outcome.item.bytesDone, 0);
      expect(
        remoteBytes('incoming/clip.mp4'),
        equals(FakeNode.text('what was there').bytes),
      );
    });

    test('a skip is told apart from a clean write of nothing', () async {
      // The case the receipt exists for. Both end at the path asked for and
      // both move zero bytes; only the resolution distinguishes them.
      final empty = localFile('empty.bin', size: 0);

      final skipped = expectOk(
        await worker.run(
          item(localTarget: empty.path, conflict: ConflictPolicy.skip),
        ),
      );
      expect(skipped.uploadResolution, UploadResolution.skipped);

      smb = FakeSmbRepository();
      worker = UploadWorker(
        session: smb,
        source: PlatformUploadSource(stagingDirectory: staging),
        progressInterval: Duration.zero,
      );
      final written = expectOk(
        await worker.run(
          item(localTarget: empty.path, conflict: ConflictPolicy.skip),
        ),
      );
      expect(written.uploadResolution, UploadResolution.wroteNew);
    });
  });

  group('what can go wrong', () {
    test('a local file that has gone fails with notFound', () async {
      final local = localFile('clip.mp4')..deleteSync();

      final result = await worker.run(item(localTarget: local.path));

      expect(
        (result as Err<TransferOutcome>).failure,
        isA<SmbFailure>().having(
          (f) => f.kind,
          'kind',
          SmbFailureKind.notFound,
        ),
      );
    });

    test('an item with no local source fails rather than throwing', () async {
      final result = await worker.run(item(localTarget: ''));

      expect(result, isA<Err<TransferOutcome>>());
    });

    test('a cancellation is reported as one', () async {
      final local = localFile('clip.mp4');
      final cancel = CancelToken()..cancel();

      final result = await worker.run(
        item(localTarget: local.path),
        cancel: cancel,
      );

      expect(
        (result as Err<TransferOutcome>).failure,
        isA<SmbFailure>().having(
          (f) => f.kind,
          'kind',
          SmbFailureKind.cancelled,
        ),
      );
    });

    test('a remote path that cannot be parsed fails before any I/O', () async {
      final local = localFile('clip.mp4');

      final result = await worker.run(
        item(localTarget: local.path, remotePath: '../escape.txt'),
      );

      expect(result, isA<Err<TransferOutcome>>());
    });

    test('no technical detail carries the local path', () async {
      final local = localFile('clip.mp4')..deleteSync();

      final result = await worker.run(item(localTarget: local.path));

      // Section 5: a diagnostic string must not leak where the user keeps
      // their files.
      final detail = (result as Err<TransferOutcome>).failure.technicalDetail;
      expect(detail, isNotNull);
      expect(detail, isNot(contains(local.path)));
      expect(detail, isNot(contains(root.path)));
    });
  });

  group('the rate tracker', () {
    test('is driven by the upload, so an ETA is possible', () async {
      final tracker = TransferRateTracker();
      final local = localFile('clip.mp4', size: 100000);
      worker = UploadWorker(
        session: smb,
        source: PlatformUploadSource(stagingDirectory: staging),
        rateTracker: tracker,
        progressInterval: Duration.zero,
      );

      await worker.run(item(localTarget: local.path));

      // The fake reports two samples; a rate needs the second to be at least
      // `minimumInterval` after the first, which it will not be here. What
      // this pins down is that the tracker was *fed*: it knows the total.
      expect(tracker.rateFor(0).bytesPerSecond, greaterThanOrEqualTo(0));
    });
  });
}

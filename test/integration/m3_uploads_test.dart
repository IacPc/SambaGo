@Tags(['integration'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/file_operations.dart';
import 'package:samba_go/features/browser/data/listing_cache.dart';
import 'package:samba_go/features/transfers/application/transfer_worker.dart';
import 'package:samba_go/features/transfers/application/upload_source.dart';
import 'package:samba_go/features/transfers/application/upload_worker.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import 'matrix.dart';

/// Section 4.3's upload rules and section 4.2's mutations, against the real
/// Samba matrix -- the half the fake cannot settle.
///
/// Every test writes into a directory of its own under `private`, named from
/// the clock, and removes it afterwards. The `public` share is read by the
/// other integration tests and by the M0 spike, so writing there would make
/// those depend on the order they run in.
///
/// Fails when the matrix is not running, naming how to start it; see
/// `matrix.dart`.
void main() {
  late Directory root;
  late Directory staging;
  late DartSmb2Repository smb;
  late SmbPath scratch;

  Uint8List pattern(int size) =>
      Uint8List.fromList([for (var i = 0; i < size; i++) i % 251]);

  // Connecting here rather than in each body: `setUp` runs before the
  // `matrixTest` wrapper's own probe, so it has to tolerate the matrix being
  // absent without throwing.
  var connected = false;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('m3_uploads');
    staging = Directory('${root.path}/staging')..createSync();
    if (!await matrixReachable()) return;
    connected = true;
    smb = DartSmb2Repository(
      target: SmbTarget(
        host: matrixHost,
        share: 'private',
        port: matrixPort,
        username: matrixUser,
        password: matrixPassword,
      ),
    );
    scratch = SmbPath.parseOrThrow(
      'm3-${DateTime.now().microsecondsSinceEpoch}',
    );
    await smb.mkdir(scratch);
  });

  tearDown(() async {
    if (connected) {
      connected = false;
      await smb.delete(scratch, recursive: true);
      await smb.disconnect();
    }
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// A local file of [size] bytes holding the pattern.
  File localFile(String name, {int size = 64 * 1024}) =>
      File('${root.path}/$name')..writeAsBytesSync(pattern(size));

  SmbPath remote(String name) => switch (scratch.child(name)) {
    Ok<SmbPath>(:final value) => value,
    Err<SmbPath>(:final failure) => throw StateError('bad name: $failure'),
  };

  UploadWorker worker() => UploadWorker(
    session: smb,
    source: PlatformUploadSource(stagingDirectory: staging),
    progressInterval: Duration.zero,
  );

  TransferItem item({
    required String localTarget,
    required String remotePath,
    String fileName = 'clip.bin',
    ConflictPolicy conflict = ConflictPolicy.fail,
  }) => TransferItem(
    id: 'u1',
    direction: TransferDirection.upload,
    serverId: 's1',
    share: 'private',
    remotePath: remotePath,
    fileName: fileName,
    localTarget: localTarget,
    conflict: conflict,
    createdAt: DateTime.now().toUtc(),
  );

  /// What the server now holds at [path].
  Future<Uint8List?> serverBytes(SmbPath path) async {
    final read = await smb.readAll(path);
    return switch (read) {
      Ok<Uint8List>(:final value) => value,
      Err<Uint8List>() => null,
    };
  }

  group('an upload', () {
    matrixTest('arrives byte-identical', () async {
      final local = localFile('clip.bin');
      final target = remote('clip.bin');

      final result = await worker().run(
        item(localTarget: local.path, remotePath: target.libraryPath),
      );

      final outcome = expectOk(result);
      expect(outcome.item.state, TransferState.completed);
      expect(outcome.uploadResolution, UploadResolution.wroteNew);
      // The assertion the fake cannot make: these bytes went over a real
      // SMB connection and came back.
      expect(await serverBytes(target), equals(pattern(64 * 1024)));
    });

    matrixTest('leaves no temporary file behind', () async {
      // `dart_smb2` writes to a hidden `<name>.part-<random>` and renames it
      // into place. A leftover would be visible to the user in the folder
      // they just uploaded to.
      final local = localFile('clip.bin');

      await worker().run(
        item(
          localTarget: local.path,
          remotePath: remote('clip.bin').libraryPath,
        ),
      );

      final listing = expectOk(await smb.listDirectory(scratch));
      expect(listing.map((e) => e.name), ['clip.bin']);
    });

    matrixTest('a zero-byte file is written, not skipped', () async {
      final local = localFile('empty.bin', size: 0);
      final target = remote('empty.bin');

      final outcome = expectOk(
        await worker().run(
          item(localTarget: local.path, remotePath: target.libraryPath),
        ),
      );

      expect(outcome.uploadResolution, UploadResolution.wroteNew);
      final stat = expectOk(await smb.stat(target));
      expect(stat.size, 0);
    });
  });

  group('the conflict policies, against a server that really has the file', () {
    setUp(() async {
      if (!connected) return;
      final existing = localFile('existing.bin', size: 32);
      await smb.upload(existing.path, remote('clip.bin'));
    });

    matrixTest('fail refuses and leaves the original', () async {
      final local = localFile('clip.bin');
      final target = remote('clip.bin');

      final result = await worker().run(
        item(localTarget: local.path, remotePath: target.libraryPath),
      );

      expect(result, isA<Err<TransferOutcome>>());
      final stat = expectOk(await smb.stat(target));
      expect(stat.size, 32, reason: 'the original must be untouched');
    });

    matrixTest(
      'overwrite replaces it, and the receipt says it replaced',
      () async {
        final local = localFile('clip.bin');
        final target = remote('clip.bin');

        final outcome = expectOk(
          await worker().run(
            item(
              localTarget: local.path,
              remotePath: target.libraryPath,
              conflict: ConflictPolicy.overwrite,
            ),
          ),
        );

        // The distinction the receipt exists for, confirmed against a real
        // server rather than inferred from the policy.
        expect(outcome.uploadResolution, UploadResolution.overwrote);
        expect(await serverBytes(target), equals(pattern(64 * 1024)));
      },
    );

    matrixTest('keep both writes "clip (1).bin" and keeps the first', () async {
      final local = localFile('clip.bin');

      final outcome = expectOk(
        await worker().run(
          item(
            localTarget: local.path,
            remotePath: remote('clip.bin').libraryPath,
            conflict: ConflictPolicy.keepBoth,
          ),
        ),
      );

      expect(outcome.uploadResolution, UploadResolution.keptBoth);
      expect(outcome.remotePathWritten, '${scratch.libraryPath}/clip (1).bin');
      final names = expectOk(await smb.listDirectory(scratch))
          .map((e) => e.name)
          .toSet();
      expect(names, {'clip.bin', 'clip (1).bin'});
      expect(expectOk(await smb.stat(remote('clip.bin'))).size, 32);
    });

    matrixTest('skip writes nothing', () async {
      final local = localFile('clip.bin');
      final target = remote('clip.bin');

      final outcome = expectOk(
        await worker().run(
          item(
            localTarget: local.path,
            remotePath: target.libraryPath,
            conflict: ConflictPolicy.skip,
          ),
        ),
      );

      expect(outcome.uploadResolution, UploadResolution.skipped);
      expect(outcome.item.state, TransferState.completed);
      expect(expectOk(await smb.stat(target)).size, 32);
    });

    matrixTest('keep both twice gives (1) and (2)', () async {
      // The naming rule under real contention, which is where an off-by-one
      // would show up.
      for (final name in ['first', 'second']) {
        final local = localFile('$name.bin');
        await worker().run(
          item(
            localTarget: local.path,
            remotePath: remote('clip.bin').libraryPath,
            conflict: ConflictPolicy.keepBoth,
          ),
        );
      }

      final names = expectOk(await smb.listDirectory(scratch))
          .map((e) => e.name)
          .toSet();
      expect(names, {'clip.bin', 'clip (1).bin', 'clip (2).bin'});
    });
  });

  group('file operations against a real server', () {
    FileOperations operations() => FileOperations(
      session: smb,
      cache: ListingCache(),
      poolKey: '$matrixHost:$matrixPort/private',
    );

    BrowseLocation at([String? child]) => BrowseLocation(
      profileId: 's1',
      share: 'private',
      path: child == null ? scratch : remote(child),
    );

    matrixTest('creates a folder that then lists', () async {
      final result = await operations().createFolder(at(), 'Holidays');

      expect(result, isA<Ok<SmbPath>>());
      final names = expectOk(await smb.listDirectory(scratch))
          .map((e) => e.name);
      expect(names, contains('Holidays'));
    });

    matrixTest('renames a file', () async {
      final local = localFile('before.bin', size: 16);
      await smb.upload(local.path, remote('before.bin'));

      final result = await operations().rename(
        at(),
        SmbEntry(
          name: 'before.bin',
          type: SmbEntryType.file,
          size: 16,
          modified: DateTime.now().toUtc(),
        ),
        'after.bin',
      );

      expect(result, isA<Ok<SmbPath>>());
      final names = expectOk(await smb.listDirectory(scratch))
          .map((e) => e.name);
      expect(names, ['after.bin']);
    });

    matrixTest('deletes a folder with its contents', () async {
      // Section 4.2's recursive delete, which the fake implements and a real
      // server implements differently: SMB has no recursive delete, so the
      // library has to walk it.
      await smb.mkdir(remote('tree'));
      final local = localFile('inside.bin', size: 8);
      final tree = remote('tree');
      final inside = switch (tree.child('inside.bin')) {
        Ok<SmbPath>(:final value) => value,
        Err<SmbPath>() => throw StateError('bad name'),
      };
      await smb.upload(local.path, inside);

      final report = await operations().delete(at(), [
        SmbEntry(
          name: 'tree',
          type: SmbEntryType.directory,
          size: 0,
          modified: DateTime.now().toUtc(),
        ),
      ]);

      expect(report.isComplete, isTrue);
      expect(expectOk(await smb.listDirectory(scratch)), isEmpty);
    });

    matrixTest('a batch delete carries on past one that fails', () async {
      final local = localFile('a.bin', size: 8);
      await smb.upload(local.path, remote('a.bin'));

      final report = await operations().delete(at(), [
        SmbEntry(
          name: 'a.bin',
          type: SmbEntryType.file,
          size: 8,
          modified: DateTime.now().toUtc(),
        ),
        SmbEntry(
          name: 'not-there.bin',
          type: SmbEntryType.file,
          size: 8,
          modified: DateTime.now().toUtc(),
        ),
      ]);

      expect(report.deleted, ['a.bin']);
      expect(report.failures.keys, ['not-there.bin']);
    });
  });
}

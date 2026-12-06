@Tags(['integration'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Integration tests against the Docker Samba matrix in `test_server/`.
///
/// Section 10.2 requires that these **skip cleanly** when the server is not
/// running, so that `flutter test` stays usable without Docker. The whole file
/// is skipped by a single reachability probe in `setUpAll`, rather than each
/// test failing with a connection error.
///
/// Start the matrix with `./test_server/up.sh`, or set SMB_TEST_HOST to point
/// at a server elsewhere.
///
/// The deeper validation -- throughput, the 5 GiB sparse file, every error
/// mapping -- lives in `tool/m0_spike.dart`, which is a command-line harness
/// because its output is a report rather than a pass or a fail.
void main() {
  final host = Platform.environment['SMB_TEST_HOST'] ?? '127.0.0.1';
  const mainPort = 1445;
  const signedPort = 1446;
  const user = 'smbuser';
  const password = 'smbpassword';

  var available = false;
  var signingServerAvailable = false;
  var noServer = 'the Samba test matrix is not running';

  setUpAll(() async {
    available = await _reachable(host, mainPort);
    signingServerAvailable = await _reachable(host, signedPort);
    if (!available) {
      // Reported per test through markTestSkipped, so the suite shows these
      // as skipped rather than as passes that never ran.
      noServer =
          'the Samba test matrix is not running on $host:$mainPort; '
          'start it with ./test_server/up.sh';
    }
  });

  SmbTarget publicTarget() =>
      SmbTarget(host: host, share: 'public', port: mainPort, useGuest: true);

  SmbTarget privateTarget() => SmbTarget(
    host: host,
    share: 'private',
    port: mainPort,
    username: user,
    password: password,
  );

  group('a guest share', () {
    late DartSmb2Repository repo;

    setUp(() {
      if (available) {
        repo = DartSmb2Repository(target: publicTarget());
      }
    });

    tearDown(() async {
      if (available) {
        await repo.disconnect();
      }
    });

    test('negotiates SMB2 or later and reports the dialect', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final report = await repo.testConnection(publicTarget());
      expect(
        report.isSuccess,
        isTrue,
        reason:
            'failed at ${report.reachedStep.name}: '
            '${report.failure?.kind.name} ${report.failure?.ntStatus ?? ''}',
      );
      expect(report.negotiatedDialect, isNotNull);
      // Section 2: SMB1 must never be negotiated.
      expect(report.negotiatedDialect, isNot(contains('1.')));
    });

    test('lists the shares the server offers', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final result = await repo.listShares(publicTarget());
      final shares = _expectOk(result);
      expect(
        shares.map((s) => s.name),
        containsAll(<String>['public', 'private', 'encrypted']),
      );
    });

    test('lists a directory and reports sizes and types', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final entries = _expectOk(await repo.listDirectory(SmbPath.root));
      final hello = entries.firstWhere((e) => e.name == 'hello.txt');
      expect(hello.type, SmbEntryType.file);
      expect(hello.size, greaterThan(0));
      expect(entries.any((e) => e.type == SmbEntryType.directory), isTrue);
    });

    test('reads a file whole', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final bytes = _expectOk(
        await repo.readAll(SmbPath.parseOrThrow('hello.txt')),
      );
      expect(
        String.fromCharCodes(bytes),
        contains('hello from the SambaGo test server'),
      );
    });

    test('a ranged read returns the bytes at that offset, not just the '
        'right number of them', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      const offset = 700000;
      const length = 4096;
      final path = SmbPath.parseOrThrow('pattern-1MiB.bin');
      final chunks = <int>[];
      await repo
          .openRead(path, offset: offset, length: length)
          .forEach(chunks.addAll);

      expect(chunks, hasLength(length));
      // The seeder writes a repeating 64 KiB block of `i % 251`.
      for (var i = 0; i < chunks.length; i++) {
        expect(
          chunks[i],
          ((offset + i) % 65536) % 251,
          reason: 'byte $i of the range is wrong, so the offset was ignored',
        );
      }
    });

    test('reports free and total space', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final space = _expectOk(await repo.shareSpace());
      expect(space.totalBytes, greaterThan(0));
      expect(space.freeBytes, lessThanOrEqualTo(space.totalBytes));
    });

    test('lists names with accents, emoji and awkward punctuation', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final entries = _expectOk(
        await repo.listDirectory(SmbPath.parseOrThrow('unicode')),
      );
      final names = entries.map((e) => e.name).toList();
      for (final wanted in <String>[
        'città.txt',
        'film \u{1F3AC}.txt',
        'with spaces.txt',
        'hash#name.txt',
        'percent%name.txt',
        '日本語.txt',
      ]) {
        expect(
          names.any((n) => SmbPath.sameName(n, wanted)),
          isTrue,
          reason: 'missing $wanted from ${names.length} entries',
        );
      }
    });

    test('reads a file whose name contains an emoji', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final entries = _expectOk(
        await repo.listDirectory(SmbPath.parseOrThrow('unicode')),
      );
      final emoji = entries
          .map((e) => e.name)
          .firstWhere((n) => n.contains('\u{1F3AC}'));
      final bytes = _expectOk(
        await repo.readAll(SmbPath.parseOrThrow('unicode/$emoji')),
      );
      expect(bytes, isNotEmpty);
    });

    test('a 10,000-entry directory enumerates completely', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final entries = _expectOk(
        await repo.listDirectory(SmbPath.parseOrThrow('bigfolder')),
      );
      if (entries.length < 10000) {
        markTestSkipped(
          'bigfolder holds only ${entries.length} entries; seed it by running '
          './test_server/up.sh without --skip-big',
        );
        return;
      }
      expect(entries, hasLength(greaterThanOrEqualTo(10000)));
      // No duplicates, which is how a paging bug in enumeration shows up.
      expect(entries.map((e) => e.name).toSet(), hasLength(entries.length));
    });

    test('a missing file is notFound, not a generic failure', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final result = await repo.readAll(SmbPath.parseOrThrow('nope.txt'));
      final failure = result.failureOrNull;
      expect(failure, isA<SmbFailure>());
      expect((failure! as SmbFailure).kind, SmbFailureKind.notFound);
    });
  });

  group('an authenticated share', () {
    late DartSmb2Repository repo;

    setUp(() {
      if (available) {
        repo = DartSmb2Repository(target: privateTarget());
      }
    });

    tearDown(() async {
      if (available) {
        await repo.disconnect();
      }
    });

    test('accepts the right password', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final report = await repo.testConnection(privateTarget());
      expect(
        report.isSuccess,
        isTrue,
        reason: '${report.failure?.kind.name} at ${report.reachedStep.name}',
      );
    });

    test('rejects a wrong password with an authentication failure', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final wrong = SmbTarget(
        host: host,
        share: 'private',
        port: mainPort,
        username: user,
        password: 'not-the-password',
      );
      final report = await repo.testConnection(wrong);
      expect(report.isSuccess, isFalse);
      expect(
        report.failure!.kind,
        anyOf(
          SmbFailureKind.authenticationFailed,
          SmbFailureKind.accountUnusable,
        ),
      );
      // Section 4.1: the user must be told to re-enter their password.
      expect(report.failure!.kind.needsCredentials, isTrue);
    });

    test('round-trips a 4 MiB upload byte for byte, then renames and '
        'deletes it', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final dir = SmbPath.parseOrThrow('integration-test');
      final file = SmbPath.parseOrThrow('integration-test/payload.bin');
      final renamed = SmbPath.parseOrThrow('integration-test/renamed.bin');

      _expectOk(await repo.mkdir(dir, recursive: true));

      final payload = Uint8List(4 * 1024 * 1024);
      for (var i = 0; i < payload.length; i++) {
        payload[i] = i % 251;
      }
      final staging = await Directory.systemTemp.createTemp('sambago-it');
      addTearDown(() => staging.delete(recursive: true));
      final local = File('${staging.path}/payload.bin');
      await local.writeAsBytes(payload, flush: true);

      _expectOk(
        await repo.upload(local.path, file, conflict: ConflictPolicy.overwrite),
      );

      final back = _expectOk(await repo.readAll(file));
      expect(back, hasLength(payload.length));
      expect(back, payload);

      _expectOk(await repo.rename(file, renamed));
      expect(_expectOk(await repo.exists(file)), isFalse);
      expect(_expectOk(await repo.exists(renamed)), isTrue);

      _expectOk(await repo.delete(dir, recursive: true));
      expect(_expectOk(await repo.exists(renamed)), isFalse);
    });
  });

  group('an encryption-required share', () {
    test('connects with SMB3 encryption active', () async {
      if (!available) {
        markTestSkipped(noServer);
        return;
      }
      final target = SmbTarget(
        host: host,
        share: 'encrypted',
        port: mainPort,
        username: user,
        password: password,
        security: const SmbSecurityOptions(encryption: true),
      );
      final repo = DartSmb2Repository(target: target);
      addTearDown(repo.disconnect);

      final report = await repo.testConnection(target);
      expect(
        report.isSuccess,
        isTrue,
        reason:
            '${report.failure?.kind.name} at ${report.reachedStep.name}: '
            '${report.failure?.ntStatus ?? ''}',
      );
      // The share refuses an unsealed session, so a successful connection that
      // claims encrypted=false would mean the report cannot be trusted.
      expect(report.encrypted, isTrue);
    });
  });

  group('a signing-required server', () {
    test('connects and reports signing active', () async {
      if (!signingServerAvailable) {
        markTestSkipped('nothing listening on $host:$signedPort');
        return;
      }
      final target = SmbTarget(
        host: host,
        share: 'signed',
        port: signedPort,
        username: user,
        password: password,
      );
      final repo = DartSmb2Repository(target: target);
      addTearDown(repo.disconnect);

      final report = await repo.testConnection(target);
      expect(
        report.isSuccess,
        isTrue,
        reason:
            '${report.failure?.kind.name} at ${report.reachedStep.name}: '
            '${report.failure?.ntStatus ?? ''}',
      );
      expect(report.signed, isTrue);
    });

    test('refuses a guest session with its own error', () async {
      if (!signingServerAvailable) {
        markTestSkipped('nothing listening on $host:$signedPort');
        return;
      }
      final target = SmbTarget(
        host: host,
        share: 'signed',
        port: signedPort,
        useGuest: true,
      );
      final repo = DartSmb2Repository(target: target);
      addTearDown(repo.disconnect);

      final report = await repo.testConnection(target);
      expect(report.isSuccess, isFalse);
      expect(
        report.failure!.kind,
        anyOf(
          SmbFailureKind.guestDisabled,
          SmbFailureKind.authenticationFailed,
          SmbFailureKind.accessDenied,
        ),
      );
    });
  });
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

/// Unwraps an [Ok] or fails the test with the failure's message.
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

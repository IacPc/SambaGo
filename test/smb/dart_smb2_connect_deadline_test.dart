// QD-15: a connect that never answers must end, visibly, and must not be
// able to hold the session for ever.
//
// Against the real `dart_smb2` and a real socket: a server that accepts the
// TCP connection and then says nothing, which is what a half-dead Wi-Fi link
// looks like to libsmb2. libsmb2's own request timeout is left at its 30 s
// default, so the only thing that can end the wait in a few seconds is the
// repository's own connect deadline.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

void main() {
  late ServerSocket server;
  final held = <Socket>[];

  setUp(() async {
    server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0)
      ..listen(held.add);
  });

  tearDown(() async {
    held
      ..forEach((s) => s.destroy())
      ..clear();
    await server.close();
  });

  DartSmb2Repository silentServer() {
    final repo = DartSmb2Repository(
      target: SmbTarget(
        host: '127.0.0.1',
        share: 'share',
        port: server.port,
        useGuest: true,
      ),
      // libsmb2's own request timeout stays at its 30 s default: the
      // deadline under test is the repository's.
      connectDeadline: const Duration(seconds: 1),
    );
    addTearDown(repo.disconnect);
    return repo;
  }

  test('a connect that never answers fails with a timeout', () async {
    final repo = silentServer();
    final watch = Stopwatch()..start();

    final result = await repo
        .stat(SmbPath.parseOrThrow('a.txt'))
        .timeout(
          const Duration(seconds: 6),
          onTimeout: () => throw StateError(
            'still connecting after ${watch.elapsed}: no deadline',
          ),
        );

    expect(result.isErr, isTrue);
    expect((result as Err<Object?>).failure, isA<SmbFailure>());
    expect(
      ((result as Err<Object?>).failure as SmbFailure).kind,
      SmbFailureKind.timeout,
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 6)));
  });

  test('the same for the streaming read path the download uses', () async {
    final repo = silentServer();

    final failure = await repo
        .openRead(SmbPath.parseOrThrow('a.txt'))
        .drain<void>()
        .then<Object?>((_) => null, onError: (Object e) => e)
        .timeout(
          const Duration(seconds: 6),
          onTimeout: () => StateError('no deadline'),
        );

    expect(failure, isA<SmbFailure>());
    expect((failure! as SmbFailure).kind, SmbFailureKind.timeout);
  });

  test('cancelling while connecting returns at once', () async {
    final repo = silentServer();
    final cancel = CancelToken();
    final watch = Stopwatch()..start();

    final pending = repo.stat(SmbPath.parseOrThrow('a.txt'), cancel: cancel);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    cancel.cancel();
    final result = await pending.timeout(
      const Duration(milliseconds: 800),
      onTimeout: () => throw StateError('cancel did not end the connect wait'),
    );

    expect(
      ((result as Err<Object?>).failure as SmbFailure).kind,
      SmbFailureKind.cancelled,
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('a timed-out connect does not poison the next call', () async {
    final repo = silentServer();
    final first = await repo.stat(SmbPath.parseOrThrow('a.txt'));
    expect(first.isErr, isTrue);

    // The dead attempt must not be what the next call waits on: it gets a
    // fresh attempt, with its own deadline.
    final watch = Stopwatch()..start();
    final second = await repo
        .stat(SmbPath.parseOrThrow('a.txt'))
        .timeout(const Duration(seconds: 6));
    expect(second.isErr, isTrue);
    expect(watch.elapsed, greaterThan(const Duration(milliseconds: 500)));
    expect(held.length, greaterThanOrEqualTo(2), reason: 'a second connect');
  });
}

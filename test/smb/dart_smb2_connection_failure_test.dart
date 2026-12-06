import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Connection failures that need no SMB server, only a closed port.
///
/// These run against the real `dart_smb2`, so they also prove the build hook
/// produced a loadable library: a broken code asset fails here as a loader
/// error rather than an [SmbFailure].
///
/// `dart_smb2` reports every transport problem as one coarse
/// `Smb2ErrorType.connection` with a null `errno`, so the repository
/// distinguishes them by which [ConnectionStep] was reached. Section 4.1
/// requires those to be different messages, because they have different
/// remedies, and this is where that is checked.
void main() {
  Future<ConnectionReport> connectTo(String host, int port) {
    final target = SmbTarget(
      host: host,
      share: 'nothing',
      port: port,
      useGuest: true,
    );
    final repo = DartSmb2Repository(
      target: target,
      requestTimeout: const Duration(seconds: 8),
    );
    addTearDown(repo.disconnect);
    return repo.testConnection(target);
  }

  /// A port on loopback with nothing listening, found by binding and
  /// releasing it, so the test does not depend on port 1 being closed or on
  /// being allowed to probe a privileged port.
  Future<int> closedPort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  test('the native library loads and runs at all', () async {
    // If the code asset were missing or unloadable this would throw rather
    // than return a report, so reaching any report is the assertion.
    final report = await connectTo('127.0.0.1', await closedPort());
    expect(report.isSuccess, isFalse);
    expect(report.failure, isNotNull);
  });

  test('a closed port is "can\'t reach that host", not "dropped"', () async {
    final report = await connectTo('127.0.0.1', await closedPort());

    expect(report.reachedStep, ConnectionStep.tcp);
    expect(report.failure!.kind, SmbFailureKind.hostUnreachable);
    // The distinction that matters: nothing was ever established, so telling
    // the user the connection "dropped" would send them looking for a flaky
    // network instead of a wrong port or a firewall.
    expect(report.failure!.kind, isNot(SmbFailureKind.connectionLost));
    expect(report.failure!.message, "Can't reach that host");
    expect(report.failure!.isRetryable, isTrue);
  });

  test('a name that does not resolve is "can\'t find that host"', () async {
    // `.invalid` is reserved by RFC 2606 precisely so it can never resolve.
    final report = await connectTo('nonexistent.invalid', 445);

    expect(report.isSuccess, isFalse);
    if (report.reachedStep != ConnectionStep.dns) {
      // Some networks hijack NXDOMAIN and hand back an address, which turns
      // this into a TCP failure instead. That is the resolver lying, not a
      // mapping bug, so the test reports it rather than failing.
      markTestSkipped(
        'this network resolves nonexistent.invalid, so DNS failure cannot be '
        'provoked here (reached ${report.reachedStep.name})',
      );
      return;
    }
    expect(report.failure!.kind, SmbFailureKind.hostNotFound);
    expect(report.failure!.message, "Can't find that host");
  });

  test('the four section 4.1 cases produce four different messages', () async {
    final unreachable = await connectTo('127.0.0.1', await closedPort());
    final messages = <String>{
      unreachable.failure!.message,
      SmbFailure.of(SmbFailureKind.authenticationFailed).message,
      SmbFailure.of(SmbFailureKind.shareNotFound).message,
      SmbFailure.of(SmbFailureKind.guestDisabled).message,
    };
    expect(messages, hasLength(4));
  });

  test('a report carries the step it got to, so the UI can say where it '
      'failed', () async {
    final report = await connectTo('127.0.0.1', await closedPort());
    expect(report.reachedStep, ConnectionStep.tcp);
    expect(report.elapsed, greaterThan(Duration.zero));
    expect(report.negotiatedDialect, isNull);
    expect(report.signed, isFalse);
    expect(report.encrypted, isFalse);
  });
}

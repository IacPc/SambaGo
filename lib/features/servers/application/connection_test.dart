/// The "Test connection" action on the server form.
library;

import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

part 'connection_test.g.dart';

/// What the form is currently showing under the "Test connection" button.
@immutable
sealed class ConnectionTestState {
  /// Const constructor for subclasses.
  const new();
}

/// No test has been run yet.
final class ConnectionTestIdle extends ConnectionTestState {
  /// Creates the idle state.
  const new();
}

/// A test is in flight.
final class ConnectionTestRunning extends ConnectionTestState {
  /// Creates the running state.
  const new();
}

/// A test finished, successfully or not.
final class ConnectionTestFinished extends ConnectionTestState {
  /// Creates a finished state carrying [report].
  const new(this.report);

  /// What happened.
  final ConnectionReport report;

  /// Whether the server was reached and the share attached.
  bool get isSuccess => report.isSuccess;
}

/// Runs a one-off connection test for the server form.
///
/// Deliberately not reusing the session manager. A test connects with
/// credentials the user is still typing, which are not yet saved and may well
/// be wrong; putting that session into the shared pool would mean a failed
/// test leaves a broken session behind for the browser to find, and a
/// successful test with an old password would be reused after the user
/// corrects it. The test opens its own repository and disconnects it.
@riverpod
class ConnectionTest extends _$ConnectionTest {
  @override
  ConnectionTestState build() => const ConnectionTestIdle();

  /// Tests [profile], authenticating with [password] when one is given.
  ///
  /// [password] is the value in the form field, which may differ from the
  /// stored one; when the user has not touched the field, the caller passes
  /// the stored password so that testing an unmodified profile works.
  Future<void> run(ServerProfile profile, {String? password}) async {
    if (state is ConnectionTestRunning) return;

    if (!profile.isConnectable) {
      // Reported as a DNS-step failure rather than thrown: the form shows one
      // result area, and "there is nothing to connect to yet" belongs in it
      // alongside the real outcomes.
      state = ConnectionTestFinished(
        ConnectionReport.failed(
          reachedStep: ConnectionStep.dns,
          failure: SmbFailure.of(
            SmbFailureKind.hostNotFound,
            step: ConnectionStep.dns,
          ),
          elapsed: Duration.zero,
        ),
      );
      return;
    }

    state = const ConnectionTestRunning();
    final target = profile.target(
      share: profile.shareToTest,
      password: password,
    );
    final repository = DartSmb2Repository(
      target: target,
      workers: 1,
      // A person is watching this button, so the wait has to be bounded by
      // their patience rather than by the protocol's. The repository's
      // 30-second default is right for a background transfer and much too
      // long for a form.
      requestTimeout: const Duration(seconds: 12),
      // Nothing else will use this session, so holding it open after the test
      // only keeps a socket and a worker isolate alive.
      idleTimeout: Duration.zero,
    );
    try {
      final report = await repository.testConnection(target);
      state = ConnectionTestFinished(report);
    } finally {
      await repository.disconnect();
    }
  }

  /// Clears the result, so editing a field does not leave a stale verdict.
  void reset() => state = const ConnectionTestIdle();
}

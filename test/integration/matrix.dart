/// Shared plumbing for the integration tests that need the section 10.3
/// Samba matrix.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meta/meta.dart';
import 'package:samba_go/core/result.dart';

/// The host the matrix is on. `SMB_TEST_HOST` overrides it for a remote one.
String get matrixHost => Platform.environment['SMB_TEST_HOST'] ?? '127.0.0.1';

/// The relaxed server: `public`, `private` and `encrypted`.
const matrixPort = 1445;

/// The signing-mandatory server: `signed`.
const matrixSignedPort = 1446;

/// The account the matrix creates.
const matrixUser = 'smbuser';

/// That account's password. A test fixture, not a secret.
const matrixPassword = 'smbpassword';

/// Whether something is listening on [port] of [matrixHost].
Future<bool> matrixReachable([int port = matrixPort]) async {
  try {
    final socket = await Socket.connect(
      matrixHost,
      port,
      timeout: const Duration(seconds: 2),
    );
    socket.destroy();
    return true;
  } on Object {
    return false;
  }
}

/// Why a test skipped, naming what to run.
String matrixMissing([int port = matrixPort]) =>
    'the Samba test matrix is not running on $matrixHost:$port; '
    'start it with ./test_server/up.sh';

/// Declares a test that needs the matrix, skipping it at run time when the
/// matrix is absent.
///
/// Not `test(..., skip: available ? null : reason)`: `skip:` is read when the
/// test is *declared*, which happens before `setUpAll` has had a chance to
/// probe the server. Written that way the flag is always still false, so every
/// test skips and the suite reports "All tests skipped" whether the matrix is
/// up or not -- which is how this project's integration tests spent three
/// milestones never running. [markTestSkipped] is decided inside the body,
/// after the probe, and still reports a skip rather than a pass.
@isTest
void matrixTest(
  String description,
  Future<void> Function() body, {
  int port = matrixPort,
  Timeout? timeout,
  Object? tags,
}) {
  test(
    description,
    () async {
      if (!await matrixReachable(port)) {
        markTestSkipped(matrixMissing(port));
        return;
      }
      await body();
    },
    timeout: timeout,
    tags: tags,
  );
}

/// Unwraps [result], failing the test with the failure's detail otherwise.
T expectOk<T>(Result<T> result) {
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

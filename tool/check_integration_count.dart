// A command-line check whose exit code is its result.
// ignore_for_file: avoid_print
/// Runs the integration tests and fails unless enough of them really ran.
///
/// A green `flutter test` says nothing about the integration tests: for three
/// milestones every one of them skipped and the suite was green anyway (see
/// `test/integration/matrix.dart`). Failing when the Samba matrix is absent
/// fixes that case; this check covers the next one, where tests are deleted,
/// tagged out, or skipped by some other route and the count quietly shrinks.
///
/// It prints how many integration tests passed, failed and skipped, and exits
/// non-zero when
///
///  * fewer than `--min` passed (default [expectedIntegrationTests]),
///  * more than `--max-skipped` were skipped (default 0), or
///  * any failed.
///
///     ./test_server/up.sh
///     dart run tool/check_integration_count.dart
///     dart run tool/check_integration_count.dart --min 70
///
/// Raise [expectedIntegrationTests] in the same change that adds an
/// integration test, so the number only ever goes up on purpose. The count is
/// 45 `matrixTest`s plus the 16 tests of `smb_server_test.dart`.
///
/// To check a run already made, pipe or name its JSON reporter output:
///
///     flutter test test/integration --tags integration --reporter json \
///         > run.json
///     dart run tool/check_integration_count.dart --from run.json
///
/// Exit codes: 0 the check passed, 1 it did not, 2 it could not be run.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// How many integration tests a full, healthy run of the matrix passes.
const int expectedIntegrationTests = 61;

/// What a run of the integration tests came to.
final class IntegrationCounts {
  /// Creates a tally.
  const new({
    required this.passed,
    required this.failed,
    required this.skipped,
  });

  /// Tests that ran to completion and passed.
  final int passed;

  /// Tests that failed or errored.
  final int failed;

  /// Tests that were skipped, by `skip:` or by `markTestSkipped`.
  final int skipped;

  /// Every visible test the run reported.
  int get total => passed + failed + skipped;
}

/// Tallies the outcome of every visible test in a `--reporter json` stream.
///
/// Lines that are not JSON objects are ignored, because `flutter test` can
/// print build output ahead of the reporter's. Hidden entries -- the
/// "loading" pseudo-tests the runner adds for each file -- are not tests and
/// are not counted.
IntegrationCounts countIntegrationTests(Iterable<String> lines) {
  var passed = 0;
  var failed = 0;
  var skipped = 0;
  for (final line in lines) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('{')) continue;
    final Object? event;
    try {
      event = jsonDecode(trimmed);
    } on FormatException {
      continue;
    }
    if (event is! Map<String, Object?> || event['type'] != 'testDone') {
      continue;
    }
    if (event['hidden'] == true) continue;
    if (event['skipped'] == true) {
      skipped++;
    } else if (event['result'] == 'success') {
      passed++;
    } else {
      failed++;
    }
  }
  return IntegrationCounts(passed: passed, failed: failed, skipped: skipped);
}

/// Why [counts] does not meet the bar, or an empty list when it does.
List<String> integrationCountProblems(
  IntegrationCounts counts, {
  int minimum = expectedIntegrationTests,
  int maxSkipped = 0,
}) {
  final problems = <String>[];
  if (counts.passed < minimum) {
    problems.add(
      'only ${counts.passed} integration tests passed; expected at least '
      '$minimum. Is the Samba matrix up (./test_server/up.sh), and was a '
      'test removed or tagged out?',
    );
  }
  if (counts.skipped > maxSkipped) {
    problems.add(
      '${counts.skipped} integration tests were skipped (at most $maxSkipped '
      'allowed). With the matrix up and fully seeded none should be.',
    );
  }
  if (counts.failed > 0) {
    problems.add('${counts.failed} integration tests failed.');
  }
  return problems;
}

Future<void> main(List<String> args) async {
  var minimum = expectedIntegrationTests;
  var maxSkipped = 0;
  String? from;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--min':
        minimum = _intArg(args, ++i, '--min');
      case '--max-skipped':
        maxSkipped = _intArg(args, ++i, '--max-skipped');
      case '--from':
        if (i + 1 >= args.length) _usage('--from needs a file, or - for stdin');
        from = args[++i];
      case '-h' || '--help':
        _usage();
      default:
        _usage('unknown argument ${args[i]}');
    }
  }

  final Iterable<String> lines;
  if (from == null) {
    lines = await _runIntegrationTests();
  } else if (from == '-') {
    lines = await utf8.decoder
        .bind(stdin)
        .transform(const LineSplitter())
        .toList();
  } else {
    lines = await File(from).readAsLines();
  }

  final counts = countIntegrationTests(lines);
  print(
    'integration tests: ${counts.passed} passed, ${counts.failed} failed, '
    '${counts.skipped} skipped (expected at least $minimum passed, '
    'at most $maxSkipped skipped)',
  );
  final problems = integrationCountProblems(
    counts,
    minimum: minimum,
    maxSkipped: maxSkipped,
  );
  if (problems.isEmpty) {
    print('OK');
    return;
  }
  problems.forEach(stderr.writeln);
  exitCode = 1;
}

/// Runs the tagged tests and returns the reporter's lines.
Future<List<String>> _runIntegrationTests() async {
  final Process process;
  try {
    process = await Process.start('flutter', [
      'test',
      'test/integration',
      '--tags',
      'integration',
      '--reporter',
      'json',
    ]);
  } on ProcessException catch (e) {
    stderr.writeln('could not run flutter: ${e.message}');
    exit(2);
  }
  unawaited(stderr.addStream(process.stderr));
  final lines = await utf8.decoder
      .bind(process.stdout)
      .transform(const LineSplitter())
      .toList();
  await process.exitCode;
  return lines;
}

int _intArg(List<String> args, int i, String flag) {
  final value = i < args.length ? int.tryParse(args[i]) : null;
  if (value == null) _usage('$flag needs a whole number');
  return value;
}

Never _usage([String? error]) {
  if (error != null) stderr.writeln(error);
  stderr.writeln(
    'usage: dart run tool/check_integration_count.dart '
    '[--min N] [--max-skipped N] [--from FILE|-]',
  );
  exit(error == null ? 0 : 2);
}

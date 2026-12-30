// The integration-count check is what stops a run in which nothing executed
// from looking like a pass (plan 10.2, ticket QA-2), so it is itself tested,
// against hand-written reporter output rather than a real run.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_integration_count.dart';

String _done(int id, {String result = 'success', bool skipped = false}) =>
    '{"type":"testDone","testID":$id,"result":"$result",'
    '"skipped":$skipped,"hidden":false,"time":1}';

void main() {
  test('counts passed, failed and skipped tests separately', () {
    final counts = countIntegrationTests([
      '{"type":"start","protocolVersion":"0.1.1"}',
      _done(1),
      _done(2),
      _done(3, result: 'failure'),
      _done(4, result: 'error'),
      _done(5, skipped: true),
    ]);
    expect(counts.passed, 2);
    expect(counts.failed, 2);
    expect(counts.skipped, 1);
    expect(counts.total, 5);
  });

  test('ignores hidden pseudo-tests, other events and non-JSON lines', () {
    final counts = countIntegrationTests([
      'Resolving dependencies...',
      '{"type":"testStart","test":{"id":1}}',
      '{"type":"testDone","testID":0,"result":"success","hidden":true}',
      '{not json',
      '',
      _done(1),
    ]);
    expect(counts.passed, 1);
    expect(counts.total, 1);
  });

  test('a run in which everything skipped is a problem, not a pass', () {
    final counts = countIntegrationTests([
      for (var i = 0; i < expectedIntegrationTests; i++)
        _done(i, skipped: true),
    ]);
    expect(integrationCountProblems(counts), isNotEmpty);
    expect(counts.passed, 0);
  });

  test('a run below the expected count is a problem', () {
    final counts = countIntegrationTests([
      for (var i = 0; i < expectedIntegrationTests - 1; i++) _done(i),
    ]);
    final problems = integrationCountProblems(counts);
    expect(problems, hasLength(1));
    expect(problems.single, contains('only ${expectedIntegrationTests - 1}'));
  });

  test('a full, clean run has no problems', () {
    final counts = countIntegrationTests([
      for (var i = 0; i < expectedIntegrationTests; i++) _done(i),
    ]);
    expect(integrationCountProblems(counts), isEmpty);
  });

  test('a failure is a problem even when the count is met', () {
    final counts = countIntegrationTests([
      for (var i = 0; i < expectedIntegrationTests; i++) _done(i),
      _done(999, result: 'failure'),
    ]);
    expect(integrationCountProblems(counts), hasLength(1));
  });

  test('skips are tolerated only up to the stated allowance', () {
    final counts = countIntegrationTests([
      for (var i = 0; i < expectedIntegrationTests; i++) _done(i),
      _done(900, skipped: true),
    ]);
    expect(integrationCountProblems(counts), hasLength(1));
    expect(integrationCountProblems(counts, maxSkipped: 1), isEmpty);
  });

  test('every file in test/integration is tagged integration', () {
    // Untagged, a file escapes `--exclude-tags integration` (so it fails on a
    // machine with no matrix) and `--tags integration` (so the count check
    // never sees it). `m5_thumbnails_test.dart` was untagged until QA-2.
    final untagged = [
      for (final entity in Directory('test/integration').listSync())
        if (entity is File &&
            entity.path.endsWith('_test.dart') &&
            !entity.readAsStringSync().contains("@Tags(['integration'])"))
          entity.path,
    ];
    expect(untagged, isEmpty);
  });
}

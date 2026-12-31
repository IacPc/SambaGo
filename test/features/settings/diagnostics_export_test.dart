// Section 5: "'Export diagnostics' produces a redacted log."
//
// The claim the app makes to the user, in the row's own subtitle, is that the
// file never contains a password. That claim is kept by `AppLog` scrubbing
// every record as it arrives rather than by this class scrubbing at export
// time -- so what is tested here is that a registered secret genuinely cannot
// reach the file even when it is logged, and that the header carries the
// things a bug needs and not the things it does not.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/settings/application/diagnostics_export.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';

void main() {
  late Directory root;
  late AppLog log;

  setUp(() {
    root = Directory.systemTemp.createTempSync('diagnostics');
    log = AppLog(bufferSize: 100)..install();
  });

  tearDown(() async {
    await log.dispose();
    secretRegistry.clear();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  DiagnosticsExport exporter({Directory? directory}) => DiagnosticsExport(
    log: log,
    directory: directory ?? Directory('${root.path}/out'),
    version: '1.4.0+21',
    now: () => DateTime.utc(2026, 12, 7, 15, 4, 5),
  );

  group('when nothing has been logged', () {
    test('it refuses rather than writing an empty file', () async {
      // "Exported" over an empty file would send a reporter a header and
      // nothing, and they would not know the log had been empty.
      final result = await exporter()();

      expect(result, isA<Err<DiagnosticsFile>>());
      expect(
        (result as Err<DiagnosticsFile>).failure,
        isA<NothingToExportFailure>(),
      );
    });

    test('and writes no file at all', () async {
      await exporter()();

      expect(Directory('${root.path}/out').existsSync(), isFalse);
    });
  });

  group('the file', () {
    setUp(() {
      Logger('test').info('listed a folder with 12 entries');
    });

    test('is written, and says how many records it holds', () async {
      final result = await exporter()();

      final file = expectOkFile(result);
      expect(file.records, 1);
      expect(file.file.existsSync(), isTrue);
    });

    test('is named from the clock, with no colons', () async {
      // A colon is legal on Linux and not on every platform a user might move
      // the file to, and `:` in a filename breaks some share targets.
      final file = expectOkFile(await exporter()()).file;

      expect(file.path, contains('2026-12-07'));
      expect(file.uri.pathSegments.last, isNot(contains(':')));
    });

    test('creates its directory', () async {
      final nested = Directory('${root.path}/a/b/c');

      final file = expectOkFile(await exporter(directory: nested)()).file;

      expect(file.existsSync(), isTrue);
    });

    test('carries the log body', () async {
      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      expect(text, contains('listed a folder with 12 entries'));
    });
  });

  group('the header', () {
    setUp(() {
      Logger('test').info('something happened');
    });

    test('names the version and the platform', () async {
      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      expect(text, contains('version: 1.4.0+21'));
      expect(text, contains('platform: ${Platform.operatingSystem}'));
      expect(text, contains('generated: 2026-12-07T15:04:05.000'));
    });

    test('QD-17 the timestamp ends in one Z, not two', () async {
      // `at` is already UTC, and `toIso8601String` of a UTC time ends in `Z`;
      // the header appended another.
      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      final line = text
          .split('\n')
          .firstWhere((l) => l.startsWith('generated:'));
      expect(line, isNot(endsWith('ZZ')));
      expect(line, matches(RegExp(r'^generated: \S+\dZ$')));
    });

    test('records the settings, which change how the app behaves', () async {
      // Half of a bug report is "which settings were on".
      final text = expectOkFile(
        await exporter()(
          settings: const AppSettings(
            defaultOpenAction: DefaultOpenAction.inApp,
            transferConcurrency: 4,
            thumbnails: ThumbnailPolicy.off,
            signingRequired: false,
          ),
        ),
      ).file.readAsStringSync();

      expect(text, contains('open action: in_app'));
      expect(text, contains('concurrency: 4'));
      expect(text, contains('thumbnails: off'));
      expect(text, contains('signing required: false'));
    });

    test('works without settings', () async {
      // The controller may not have loaded when the user taps.
      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      expect(text, contains('version: 1.4.0+21'));
      expect(text, isNot(contains('concurrency:')));
    });

    test('says where the redaction happens', () async {
      // So a reader who finds something surprising knows the file was not
      // filtered after the fact.
      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      expect(text, contains('redacted at the point'));
    });
  });

  group('what must never be in it', () {
    test('a registered password, even when it is logged', () async {
      // The claim in the row's subtitle, tested at the only place it can be:
      // the log is asked to write the secret, and the export must not have
      // it.
      secretRegistry.register('hunter2');
      Logger('test').info('connecting with password hunter2');

      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      expect(text, isNot(contains('hunter2')));
      expect(text, contains(SecretRegistry.redactedMarker));
    });

    test('a secret inside an exception string', () async {
      // Where it actually leaks in practice: nobody logs a password on
      // purpose, but an exception's toString carries the URL it failed on.
      secretRegistry.register('s3cr3t');
      Logger('test').warning(
        'the connection failed',
        Exception('smb://user:s3cr3t@nas.local/media'),
      );

      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      expect(text, isNot(contains('s3cr3t')));
    });

    test('a streaming token, even in a verbose trace', () async {
      // Section 4.4.1: "Never log the token." Any app on the device can reach
      // loopback, so the token is the access control. Verbose, because that
      // is the only level at which a URL is traced at all -- and the setting
      // that turns it on is the one a bug report asks the user to enable.
      log.setVerbosity(LogVerbosity.verbose);
      secretRegistry.register('0f1e2d3c4b5a');
      Logger('test').fine('serving http://127.0.0.1:38100/0f1e2d3c4b5a/1/a');

      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      expect(text, isNot(contains('0f1e2d3c4b5a')));
    });

    test('no device name or user, which a bug does not need', () async {
      Logger('test').info('something happened');

      final text = expectOkFile(await exporter()()).file.readAsStringSync();

      // Section 5 forbids analytics. An export the user sends by hand is not
      // analytics, but it should carry no more than the bug needs.
      expect(text.toLowerCase(), isNot(contains('device:')));
      expect(text.toLowerCase(), isNot(contains('user:')));
    });
  });

  group('when it cannot be written', () {
    test('it says so, retryably, with no path in the detail', () async {
      // A file where a directory should be, so `create` fails.
      final blocker = File('${root.path}/blocked')..writeAsStringSync('x');
      Logger('test').info('something');

      final result = await exporter(
        directory: Directory('${blocker.path}/out'),
      )();

      expect(result, isA<Err<DiagnosticsFile>>());
      final failure = (result as Err<DiagnosticsFile>).failure;
      expect(failure, isA<DiagnosticsWriteFailure>());
      expect(failure.isRetryable, isTrue);
      // Section 5: a technical detail shown to the user carries no path.
      expect(failure.technicalDetail ?? '', isNot(contains(root.path)));
    });
  });
}

/// Unwraps an [Ok], failing the test on an [Err].
DiagnosticsFile expectOkFile(Result<DiagnosticsFile> result) =>
    switch (result) {
      Ok(:final value) => value,
      Err(:final failure) => fail('expected a file, got ${failure.message}'),
    };

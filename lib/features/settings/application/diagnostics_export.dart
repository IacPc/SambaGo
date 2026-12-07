/// Section 5's "Export diagnostics produces a redacted log".
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';

/// What an export produced.
final class DiagnosticsFile {
  /// Creates a result.
  const new({required this.file, required this.records});

  /// Where it was written.
  final File file;

  /// How many log records it holds.
  final int records;
}

/// Nothing was logged, so there is nothing to export.
final class NothingToExportFailure extends Failure {
  /// Creates the failure.
  const new()
    : super(message: 'there is nothing logged yet', isRetryable: false);
}

/// The export could not be written.
final class DiagnosticsWriteFailure extends Failure {
  /// Creates the failure.
  const new({super.technicalDetail, super.cause})
    : super(message: 'the diagnostics could not be written', isRetryable: true);
}

/// Writes a redacted diagnostics file and hands it to the share sheet.
///
/// The redaction is not done here: `AppLog` scrubs every record as it arrives,
/// through `SecretRegistry`, so a password cannot be in the buffer to begin
/// with. Scrubbing at export time instead would mean a crash before the export
/// leaves the secrets in memory, and would make the buffer itself unsafe to
/// inspect.
///
/// The header is deliberately short on identifying detail. It carries the app
/// version, the platform, the locale and the settings -- the things that
/// change how the app behaves -- and not the device name, the user, or any
/// hostname. Section 5 forbids analytics; an export the user sends by hand is
/// not analytics, but it should still not carry more than the bug needs.
final class DiagnosticsExport {
  /// Creates an exporter.
  const new({
    required this.log,
    required this.directory,
    required this.version,
    this.now = DateTime.now,
  });

  /// The buffer to export.
  final AppLog log;

  /// Where the file goes.
  final Directory directory;

  /// The app's version, for the header.
  final String version;

  /// The clock, injected so the filename is deterministic in a test.
  final DateTime Function() now;

  static final _log = Logger('settings.diagnostics');

  /// Writes the export, or says why it could not.
  Future<Result<DiagnosticsFile>> call({AppSettings? settings}) async {
    final records = log.recordCount;
    if (records == 0) return const Err(NothingToExportFailure());

    final at = now().toUtc();
    final stamp = at.toIso8601String().replaceAll(RegExp('[:.]'), '-');
    final file = File(p.join(directory.path, 'sambago-diagnostics-$stamp.txt'));

    try {
      if (!directory.existsSync()) await directory.create(recursive: true);
      await file.writeAsString(_render(at, records, settings));
      _log.info('wrote a diagnostics export of $records records');
      return Ok(DiagnosticsFile(file: file, records: records));
    } on FileSystemException catch (error) {
      // The message, not the path: `technicalDetail` is shown to the user and
      // section 5 forbids a path in it.
      _log.warning('the diagnostics export could not be written');
      return Err(
        DiagnosticsWriteFailure(technicalDetail: error.osError?.message),
      );
    }
  }

  String _render(DateTime at, int records, AppSettings? settings) {
    final header = StringBuffer()
      ..writeln('SambaGo diagnostics')
      ..writeln('version: $version')
      ..writeln('platform: ${Platform.operatingSystem}')
      ..writeln('generated: ${at.toIso8601String()}Z')
      ..writeln('records: $records');

    if (settings != null) {
      header
        ..writeln('open action: ${settings.defaultOpenAction.wireName}')
        ..writeln('cache cap: ${settings.cacheSizeBytes}')
        ..writeln('concurrency: ${settings.transferConcurrency}')
        ..writeln('thumbnails: ${settings.thumbnails.wireName}')
        ..writeln('signing required: ${settings.signingRequired}')
        ..writeln('encryption preferred: ${settings.encryptionPreferred}')
        ..writeln('verbose: ${settings.verboseLogging}');
    }

    header
      ..writeln()
      ..writeln('Passwords, tokens and hostnames are redacted at the point')
      ..writeln('each record is created, not here.')
      ..writeln('-' * 60);

    return '$header\n${log.exportAsText()}\n';
  }
}

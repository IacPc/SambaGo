/// Entry point for the Android and iOS app.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/app.dart';
import 'package:samba_go/core/logging.dart';

/// The process-wide log, installed before any other code runs.
final AppLog appLog = AppLog();

void main() {
  // Redaction is installed first so that nothing logged during start-up can
  // leak a credential before the filter is in place (section 5).
  appLog.install(
    verbosity: _defaultVerbosity,
    onRecord: _printInDebugMode,
  );
  runApp(const ProviderScope(child: SambaGoApp()));
}

/// Verbose tracing in debug builds, warnings only in release.
///
/// Section 5 allows a verbose SMB and HTTP trace in debug builds only, because
/// it logs full remote paths.
LogVerbosity get _defaultVerbosity {
  var verbosity = LogVerbosity.quiet;
  assert(
    () {
      verbosity = LogVerbosity.verbose;
      return true;
    }(),
    'sets the debug verbosity',
  );
  return verbosity;
}

/// Prints a record in debug builds; does nothing in release.
void _printInDebugMode(RedactedLogRecord record) {
  assert(
    () {
      debugPrint(record.toString());
      return true;
    }(),
    'prints in debug builds only',
  );
}

/// Logging with redaction.
///
/// Section 5 of the spec forbids credentials, streaming tokens and full remote
/// paths from reaching the log at info level. Two mechanisms enforce that:
///
/// * Call sites use the [Redact] helpers when they build a message.
/// * Every record also passes through [SecretRegistry], which scrubs any live
///   secret that slipped through by mistake. That second pass is what the
///   "no credentials in logs" test in section 12 asserts on.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

/// Holds the secrets that must never appear in a log record.
///
/// Passwords and stream tokens are registered the moment they are created and
/// unregistered when they are rotated or forgotten. The registry stores the
/// literal strings so that [scrub] can find them anywhere in a message,
/// including inside a URL or an exception's `toString()`.
class SecretRegistry {
  /// Creates an empty registry.
  new();

  /// The placeholder substituted for a secret.
  static const redactedMarker = '<redacted>';

  /// Secrets shorter than this are not scrubbed, because a one- or
  /// two-character password would otherwise mangle unrelated text.
  static const minimumSecretLength = 4;

  final Set<String> _secrets = <String>{};

  /// Registers [secret] so that it is scrubbed from every later log record.
  ///
  /// Values shorter than [minimumSecretLength] are ignored, as are blank ones.
  void register(String secret) {
    if (secret.trim().length < minimumSecretLength) return;
    _secrets.add(secret);
  }

  /// Stops scrubbing [secret], for instance after a stream token is rotated.
  void unregister(String secret) => _secrets.remove(secret);

  /// Forgets every registered secret.
  void clear() => _secrets.clear();

  /// How many secrets are currently registered.
  @visibleForTesting
  int get length => _secrets.length;

  /// Replaces every registered secret in [text] with [redactedMarker].
  ///
  /// Longer secrets are replaced first so that a secret which contains another
  /// secret cannot leave a fragment behind.
  String scrub(String text) {
    if (_secrets.isEmpty) return text;
    final ordered = _secrets.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    var result = text;
    for (final secret in ordered) {
      result = result.replaceAll(secret, redactedMarker);
    }
    return result;
  }
}

/// The process-wide secret registry.
///
/// This is deliberately a top-level value rather than a Riverpod provider: the
/// logging sink runs in every isolate, including the background host, and must
/// work before dependency injection is set up.
final SecretRegistry secretRegistry = SecretRegistry();

/// Helpers that shorten sensitive values to something safe to log.
abstract final class Redact {
  /// How many characters of an opaque identifier survive redaction.
  static const _keptPrefix = 4;

  /// Reduces a remote path to its last segment.
  ///
  /// Full remote paths are forbidden above debug level because they describe
  /// the layout of a user's private share. `Movies/2024/Holiday/clip.mkv`
  /// becomes `.../clip.mkv`.
  static String path(String remotePath) {
    if (remotePath.isEmpty) return '<empty>';
    final normalised = remotePath.replaceAll(r'\', '/');
    final segments = normalised.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return '<root>';
    if (segments.length == 1) return segments.single;
    return '.../${segments.last}';
  }

  /// Reduces a filename to its extension, for the cases where even the
  /// basename is too much (a diagnostics export the user will share).
  static String filename(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '<file>';
    return '<file>${name.substring(dot)}';
  }

  /// Replaces a stream token, password or session key entirely.
  ///
  /// Unlike [identifier] this keeps nothing at all, because a token prefix is
  /// still useful to an attacker who can brute-force the remainder.
  static String secret(String? _) => SecretRegistry.redactedMarker;

  /// Keeps the first few characters of a non-secret opaque id for correlation.
  static String identifier(String value) {
    if (value.length <= _keptPrefix) return '$value***';
    return '${value.substring(0, _keptPrefix)}***';
  }

  /// Keeps the host's shape without naming it: `nas.local` becomes `*.local`.
  static String host(String hostname) {
    if (hostname.isEmpty) return '<empty>';
    final dot = hostname.lastIndexOf('.');
    if (dot <= 0) return '<host>';
    return '*${hostname.substring(dot)}';
  }

  /// Rewrites a loopback proxy URL so the token segment is removed.
  ///
  /// `http://127.0.0.1:5123/abc.../7/clip.mkv` becomes
  /// `http://127.0.0.1:5123/<redacted>/7/clip.mkv`.
  static String proxyUrl(Uri url) {
    final segments = url.pathSegments;
    if (segments.isEmpty) return url.toString();
    final rewritten = <String>[
      SecretRegistry.redactedMarker,
      ...segments.skip(1),
    ];
    return url.replace(pathSegments: rewritten).toString();
  }
}

/// How much detail the logger emits.
enum LogVerbosity {
  /// Warnings and errors only. The default for release builds.
  quiet(Level.WARNING),

  /// Lifecycle events: connections, transfers starting and finishing.
  normal(Level.INFO),

  /// Per-request SMB and HTTP tracing. Debug builds and the diagnostics
  /// screen only, because it logs full remote paths.
  verbose(Level.FINE);

  new(this.level);

  /// The `package:logging` level this verbosity maps to.
  final Level level;
}

/// A log record after redaction, ready to be printed or exported.
@immutable
class RedactedLogRecord {
  /// Creates a redacted record.
  const new({
    required this.level,
    required this.loggerName,
    required this.message,
    required this.time,
    this.error,
  });

  /// The record's severity.
  final Level level;

  /// Which logger emitted it.
  final String loggerName;

  /// The scrubbed message.
  final String message;

  /// When it was emitted.
  final DateTime time;

  /// The scrubbed representation of an attached error, if any.
  final String? error;

  @override
  String toString() {
    final buffer = StringBuffer()
      ..write(time.toUtc().toIso8601String())
      ..write(' [')
      ..write(level.name)
      ..write('] ')
      ..write(loggerName)
      ..write(': ')
      ..write(message);
    final err = error;
    if (err != null) buffer.write(' | error: $err');
    return buffer.toString();
  }
}

/// Installs redaction on the root logger and keeps a ring buffer for export.
///
/// Call [install] once per isolate. The background host installs its own.
class AppLog {
  /// Creates a log with room for [bufferSize] records in its export buffer.
  new({this.bufferSize = 2000});

  /// How many recent records "Export diagnostics" can include.
  final int bufferSize;

  final List<RedactedLogRecord> _buffer = <RedactedLogRecord>[];
  StreamSubscription<LogRecord>? _subscription;

  /// The redacted records still held for export, oldest first.
  List<RedactedLogRecord> get records => List.unmodifiable(_buffer);

  /// Starts redacting and buffering records at [verbosity].
  ///
  /// [onRecord] receives every redacted record; in debug builds the bootstrap
  /// passes a function that prints it.
  void install({
    LogVerbosity verbosity = LogVerbosity.normal,
    void Function(RedactedLogRecord record)? onRecord,
  }) {
    Logger.root.level = verbosity.level;
    unawaited(_subscription?.cancel() ?? Future<void>.value());
    _subscription = Logger.root.onRecord.listen((record) {
      final redacted = RedactedLogRecord(
        level: record.level,
        loggerName: record.loggerName,
        message: secretRegistry.scrub(record.message),
        time: record.time,
        error: record.error == null
            ? null
            : secretRegistry.scrub(record.error.toString()),
      );
      _buffer.add(redacted);
      if (_buffer.length > bufferSize) {
        _buffer.removeRange(0, _buffer.length - bufferSize);
      }
      onRecord?.call(redacted);
    });
  }

  /// Stops listening and clears the buffer.
  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    _buffer.clear();
  }

  /// Renders the buffer as the body of a diagnostics export.
  String exportAsText() => _buffer.map((r) => r.toString()).join('\n');

  /// How many records the buffer holds.
  ///
  /// So that "Export diagnostics" can say there is nothing to export rather
  /// than writing an empty file and calling it a success.
  int get recordCount => _buffer.length;

  /// The verbosity in force.
  ///
  /// Derived from `Logger.root.level` rather than stored, so it cannot drift
  /// from what is actually being kept.
  LogVerbosity get verbosity => LogVerbosity.values.firstWhere(
    (v) => v.level == Logger.root.level,
    orElse: () => LogVerbosity.normal,
  );

  /// Changes the verbosity without reinstalling the listener.
  ///
  /// Section 5 asks for "a debug-only verbose SMB/HTTP trace", which the user
  /// turns on in settings; reinstalling would drop the buffer, and the records
  /// from just before the user went looking are the interesting ones.
  void setVerbosity(LogVerbosity verbosity) {
    Logger.root.level = verbosity.level;
  }
}

/// The process-wide log.
///
/// A top-level final rather than a provider, because `install` has to run as
/// the very first statement in `main` -- before `WidgetsFlutterBinding`, so
/// that nothing logged during start-up can leak a credential before the
/// redaction filter is in place (section 5). There is no container yet at
/// that point.
///
/// Declared here rather than in `main.dart` so that "Export diagnostics" can
/// reach the buffer: a feature importing the entrypoint would make the
/// dependency graph a cycle.
final AppLog appLog = AppLog();

/// Installs [appLog] the way every isolate in this app wants it installed.
///
/// [AppLog.install] has to run once per isolate, and this app has three: the
/// UI's, the foreground service's and the job's. Only the UI's used to call
/// it, so every record from a background transfer -- the queue, the workers,
/// the SMB layer, the reason a download stopped -- was built, redacted by
/// nobody and dropped on the floor. Nothing crashed; the background simply
/// had no voice, which is the worst way for a background path to be wrong,
/// and it is how the job came to look like it was doing nothing when it had
/// not started.
///
/// Shared rather than copied into each entry point so the three isolates
/// cannot drift to different verbosities or lose the redaction filter one at
/// a time.
void installAppLog() {
  appLog.install(verbosity: _defaultVerbosity, onRecord: _printInDebugMode);
}

/// Verbose tracing in debug builds, warnings only in release.
///
/// Section 5 allows a verbose SMB and HTTP trace in debug builds only,
/// because it logs full remote paths.
LogVerbosity get _defaultVerbosity {
  var verbosity = LogVerbosity.quiet;
  assert(() {
    verbosity = LogVerbosity.verbose;
    return true;
  }(), 'sets the debug verbosity');
  return verbosity;
}

/// Prints a record, in debug builds only.
void _printInDebugMode(RedactedLogRecord record) {
  assert(() {
    debugPrint(record.toString());
    return true;
  }(), 'prints in debug builds only');
}

/// Applies the verbose-logging setting to [appLog].
///
/// Section 5 keeps the per-request trace off unless asked for, because it
/// logs full remote paths. [LogVerbosity.verbose] is what the diagnostics
/// export tells a user to turn on, and what it then redacts on the way out.
void applyVerbosity({required bool verbose}) {
  appLog.setVerbosity(verbose ? LogVerbosity.verbose : LogVerbosity.normal);
}

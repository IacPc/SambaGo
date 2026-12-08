/// Section 7's iOS background reprieve, and the checkpoint it exists for.
library;

import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:samba_go/platform/background_task.g.dart';

/// Holds an iOS background reprieve open while transfers run.
///
/// An interface, because the behaviour worth testing is what the app does
/// *with* the reprieve -- ask for one when work starts, checkpoint when it is
/// taken away, release it when the work ends -- and none of that needs a real
/// `UIApplication`. There is also no iOS machine in this project, so a test
/// against the real implementation would not be possible even if it were
/// desirable.
abstract interface class BackgroundGrace {
  /// Asks for a reprieve. [title] and [detail] are shown by iOS 26+.
  Future<BackgroundGrant> begin({
    required String title,
    required String detail,
  });

  /// Reports progress to the system UI. A no-op without a continued task.
  Future<void> progress(double fraction);

  /// Releases the reprieve. Must be called: iOS terminates an app that holds
  /// a background task open past its deadline.
  Future<void> end();

  /// Fires when the platform is about to take the reprieve away.
  Stream<void> get expiring;
}

/// The real reprieve, over the Pigeon channel.
final class PlatformBackgroundGrace implements BackgroundGrace {
  /// Creates the grace.
  new({BackgroundTaskHost? api}) : _api = api ?? BackgroundTaskHost() {
    if (Platform.isIOS) {
      BackgroundTaskEvents.setUp(_Events(_expiring));
    }
  }

  static final _log = Logger('transfers.background');

  final BackgroundTaskHost _api;
  final _expiring = StreamController<void>.broadcast();

  @override
  Future<BackgroundGrant> begin({
    required String title,
    required String detail,
  }) async {
    if (!Platform.isIOS) return BackgroundGrant.none;
    try {
      return await _api.begin(title, detail);
    } on Object {
      _log.fine('could not begin a background task');
      return BackgroundGrant.none;
    }
  }

  @override
  Future<void> progress(double fraction) async {
    if (!Platform.isIOS) return;
    try {
      await _api.progress(fraction);
    } on Object {
      // Cosmetic. A failed progress update is not worth a log line per
      // chunk, let alone an error.
    }
  }

  @override
  Future<void> end() async {
    if (!Platform.isIOS) return;
    try {
      await _api.end();
    } on Object {
      _log.fine('could not end a background task');
    }
  }

  @override
  Stream<void> get expiring => _expiring.stream;
}

class _Events implements BackgroundTaskEvents {
  new(this._sink);

  final StreamController<void> _sink;

  @override
  void onExpiring() {
    if (!_sink.isClosed) _sink.add(null);
  }
}

/// A grace that grants nothing, for Android, desktop and tests.
///
/// Android is not a gap here: it has a foreground service (section 6.2),
/// which keeps running until stopped rather than expiring. Returning
/// [BackgroundGrant.none] is the correct answer for it, not a stub.
final class NoBackgroundGrace implements BackgroundGrace {
  /// Creates the grace.
  const new();

  @override
  Future<BackgroundGrant> begin({
    required String title,
    required String detail,
  }) async => BackgroundGrant.none;

  @override
  Future<void> progress(double fraction) async {}

  @override
  Future<void> end() async {}

  @override
  Stream<void> get expiring => const Stream.empty();
}

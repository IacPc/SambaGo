/// The seam between the loopback proxy and whatever keeps it alive.
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:samba_go/platform/playback.g.dart';

/// The words the streaming notification needs, already translated.
///
/// Passed down for the same reason as `TransferNotificationText`: the service
/// has no `BuildContext`. Unlike that one these are plain strings, because the
/// streaming service runs no Dart and only ever shows what it is given.
@immutable
final class StreamingNotificationText {
  /// Creates the wording.
  const new({
    required this.channelName,
    required this.channelDescription,
    required this.title,
    required this.stopAction,
  });

  /// The notification channel's user-visible name.
  final String channelName;

  /// What the channel is for, shown in Android's settings.
  final String channelDescription;

  /// The notification's title.
  final String title;

  /// The label on the stop button.
  final String stopAction;
}

/// Keeps the proxy's process alive and unfrozen while a player is reading.
///
/// Section 3.3 requires the platform difference to sit behind an interface.
/// On Android this is a `specialUse` foreground service; on iOS and on a test
/// host there is nothing to keep alive, because the process is the app.
abstract interface class StreamingHost {
  /// A short name for diagnostics.
  String get describe;

  /// Whether the host is running.
  Future<bool> get isRunning;

  /// Starts the host, or updates its notification if it is already up.
  ///
  /// Returns false when the platform refused. Section 6.2 wants that reported
  /// rather than thrown: without a service the proxy still works while the app
  /// is in the foreground, which is exactly the in-app player's case.
  Future<bool> start(StreamingNotificationText text, {required String body});

  /// Changes what the notification says, without restarting.
  Future<void> update({required String title, required String body});

  /// Stops the host.
  Future<void> stop();

  /// Releases listeners.
  Future<void> dispose();
}

/// A host for platforms with nothing to keep alive.
///
/// iOS has no foreground service. Section 7 gives it a background task
/// instead, which is M5; until then a stream there lives as long as the app is
/// foreground, which is also true of the in-app player on both platforms.
final class NoStreamingHost implements StreamingHost {
  /// Creates the host.
  const new();

  @override
  String get describe => 'none';

  @override
  Future<bool> get isRunning async => true;

  @override
  Future<bool> start(
    StreamingNotificationText text, {
    required String body,
  }) async => true;

  @override
  Future<void> update({required String title, required String body}) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

/// The Android host: a `specialUse` foreground service.
final class ForegroundStreamingHost implements StreamingHost {
  /// Creates the host.
  ///
  /// [service] and [registerEvents] are injected so that the whole class is
  /// testable without a platform: Pigeon's generated host API throws as soon
  /// as it is called on a test host.
  new({
    required this.onStopRequested,
    StreamingServiceHost? service,
    void Function(StreamingServiceEvents?) registerEvents =
        StreamingServiceEvents.setUp,
  }) : _service = service ?? StreamingServiceHost() {
    _registerEvents = registerEvents;
    _registerEvents(_Events(onStopRequested));
  }

  /// Called when the user taps the notification's stop button.
  ///
  /// The service does not stop the proxy itself: the proxy is in this isolate,
  /// and only this side knows whether another playback still needs it.
  final Future<void> Function() onStopRequested;

  final StreamingServiceHost _service;
  late final void Function(StreamingServiceEvents?) _registerEvents;

  static final _log = Logger('playback.host.foreground');

  @override
  String get describe => 'foreground-service';

  @override
  Future<bool> get isRunning async {
    try {
      return await _service.isRunning();
    } on Object catch (e) {
      _log.fine('could not ask the streaming service: $e');
      return false;
    }
  }

  @override
  Future<bool> start(
    StreamingNotificationText text, {
    required String body,
  }) async {
    try {
      return await _service.start(
        StreamingNotification(
          channelName: text.channelName,
          channelDescription: text.channelDescription,
          title: text.title,
          body: body,
          stopAction: text.stopAction,
        ),
      );
    } on Object catch (e) {
      // The error type, not the error: a platform message can name the app and
      // the package, and section 5 keeps those out of the log.
      _log.warning('the streaming service would not start: ${e.runtimeType}');
      return false;
    }
  }

  @override
  Future<void> update({required String title, required String body}) async {
    try {
      await _service.update(title, body);
    } on Object catch (e) {
      _log.fine(
        'could not update the streaming notification: ${e.runtimeType}',
      );
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _service.stop();
    } on Object catch (e) {
      _log.fine('could not stop the streaming service: ${e.runtimeType}');
    }
  }

  @override
  Future<void> dispose() async {
    _registerEvents(null);
  }
}

/// Builds the host this platform needs.
StreamingHost defaultStreamingHost({
  required Future<void> Function() onStopRequested,
}) => Platform.isAndroid
    ? ForegroundStreamingHost(onStopRequested: onStopRequested)
    : const NoStreamingHost();

class _Events implements StreamingServiceEvents {
  new(this._onStop);

  final Future<void> Function() _onStop;

  @override
  void onStopRequested() => unawaited(_onStop());
}

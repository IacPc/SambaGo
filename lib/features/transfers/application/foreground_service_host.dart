/// The Android background host: a `dataSync` foreground service.
library;

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';

/// Could not start the foreground service.
final class ForegroundServiceFailure extends Failure {
  /// Creates the failure from the platform's reason.
  const new({required super.message, super.technicalDetail})
    : super(isRetryable: true);
}

/// The port name the service isolate finds the shared database under.
///
/// `IsolateNameServer` is the one registry that works between two Flutter
/// engines, which is what the service's isolate is -- see the note in
/// docs/decisions/0011-transfer-background-host.md.
const transferDatabasePortName = 'sambago.transfers.database';

/// The key the translated notification wording is stored under.
///
/// `FlutterForegroundTask.saveData` rather than a port message: the service
/// can be restarted by the system without the UI running, and then it has to
/// find this for itself.
const transferNotificationDataKey = 'sambago.transfers.notification';

/// Runs transfers in a foreground service, per sections 3.3 and 6.2.
///
/// The service owns a Dart isolate that holds the queue, so transfers survive
/// the Activity being destroyed -- which is the whole point: section 6.2
/// notes that without a foreground service the cached-apps freezer stops the
/// work about ten seconds after the user switches away.
///
/// The type is `dataSync`, not `specialUse`: ADR 0001 reserves `specialUse`
/// for the streaming proxy, whose sessions must not be cut by the 6 h / 24 h
/// cap that `dataSync` carries. Transfers accept that cap, and section 6.2
/// requires `Service.onTimeout` to checkpoint when it is reached.
final class ForegroundServiceHost implements BackgroundHost {
  /// Creates a host.
  ///
  /// [fallback] runs the queue in this isolate when the service cannot be
  /// started, so a refused service degrades to "transfers work while the app
  /// is open" rather than to "transfers do not work".
  new({
    required this.fallback,
    required this.notificationIconName,
    this.serviceId = 2501,
  });

  /// Where the queue runs if the service will not start.
  final InProcessBackgroundHost fallback;

  /// The drawable to show in the notification, without a path or extension.
  final String notificationIconName;

  /// A stable id, so a restarted service replaces its own notification.
  final int serviceId;

  static final _log = Logger('transfers.host.foreground');

  var _usingFallback = false;
  TransferNotificationText? _text;

  @override
  String get describe =>
      _usingFallback ? 'foreground-service (fallback)' : 'foreground-service';

  @override
  Future<bool> get isRunning => Platform.isAndroid
      ? FlutterForegroundTask.isRunningService
      : fallback.isRunning;

  @override
  Future<Result<BackgroundHostStart>> start(
    TransferNotificationText text,
  ) async {
    if (!Platform.isAndroid) {
      // iOS runs the queue in the main isolate (section 7), and there is no
      // foreground service to ask for.
      return await fallback.start(text);
    }

    _text = text;

    // Section 6.2: request POST_NOTIFICATIONS at the first transfer, with a
    // rationale, and carry on if it is refused.
    final notificationsAllowed = await _requestNotificationPermission();

    _configure(text);
    _publishDatabasePort();
    await FlutterForegroundTask.saveData(
      key: transferNotificationDataKey,
      value: text.idle,
    );

    if (await FlutterForegroundTask.isRunningService) {
      return Ok(
        BackgroundHostStart(
          started: true,
          notificationsAllowed: notificationsAllowed,
        ),
      );
    }

    final result = await FlutterForegroundTask.startService(
      serviceId: serviceId,
      serviceTypes: const [ForegroundServiceTypes.dataSync],
      notificationTitle: text.channelName,
      notificationText: text.idle,
      notificationIcon: NotificationIcon(metaDataName: notificationIconName),
      callback: startTransferService,
    );

    if (result case ServiceRequestFailure(:final error)) {
      // Degrade rather than refuse. The user asked for a download; running it
      // only while the app is open is worse than running it in a service, and
      // much better than not running it at all.
      //
      // The error type, not the error: its message can name the app, the
      // service and the platform's reason, and this line goes to a log the
      // user can export.
      _log.warning(
        'foreground service refused (${error.runtimeType}); '
        'falling back to in-process',
      );
      _usingFallback = true;
      final started = await fallback.start(text);
      if (started case Err()) return started;
      return Ok(
        BackgroundHostStart(
          started: true,
          notificationsAllowed: notificationsAllowed,
        ),
      );
    }

    _log.info('transfer foreground service started');
    return Ok(
      BackgroundHostStart(
        started: true,
        notificationsAllowed: notificationsAllowed,
      ),
    );
  }

  @override
  Future<void> stop() async {
    if (_usingFallback || !Platform.isAndroid) {
      await fallback.stop();
      _usingFallback = false;
      return;
    }
    await FlutterForegroundTask.stopService();
    IsolateNameServer.removePortNameMapping(transferDatabasePortName);
  }

  @override
  Future<void> publishProgress(QueueSnapshot snapshot) async {
    if (_usingFallback || !Platform.isAndroid) {
      await fallback.publishProgress(snapshot);
      return;
    }
    final text = _text;
    if (text == null) return;
    if (!await FlutterForegroundTask.isRunningService) return;

    await FlutterForegroundTask.updateService(
      notificationTitle: text.channelName,
      notificationText: TransferNotificationBody.of(snapshot, text),
    );
  }

  void _configure(TransferNotificationText text) {
    FlutterForegroundTask.init(
      androidNotificationOptions: transferNotificationOptions(text),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: transferForegroundTaskOptions,
    );
  }

  /// Publishes the shared database connection for the service isolate.
  ///
  /// The service runs a second Flutter engine, so it cannot see this
  /// isolate's drift instance. Registering the connect port by name is the
  /// one handoff that works between engines -- `flutter_foreground_task`
  /// itself uses `IsolateNameServer` for the same reason.
  void _publishDatabasePort() {
    final port = transferDatabaseConnectPort;
    if (port == null) {
      _log.warning('no database port published; the service cannot queue');
      return;
    }
    IsolateNameServer.removePortNameMapping(transferDatabasePortName);
    IsolateNameServer.registerPortWithName(port, transferDatabasePortName);
  }

  /// Asks for notification permission, explaining why first.
  ///
  /// Returns whether a notification can actually be shown. A refusal is not
  /// an error: section 6.2 says the service still runs.
  Future<bool> _requestNotificationPermission() async {
    final status = await Permission.notification.status;
    if (status.isGranted) return true;
    if (status.isPermanentlyDenied) return false;
    final result = await Permission.notification.request();
    if (!result.isGranted) {
      _log.info('notifications refused; transfers will run unannounced');
    }
    return result.isGranted;
  }
}

/// The notification configuration for the transfer service.
///
/// Top-level rather than inline so a test can read it. Several of these
/// values this needs match the plugin's current defaults, so writing them
/// out would be redundant -- but some of them are requirements rather than
/// preferences, and a default is not a promise. `background_host_test.dart`
/// asserts the required values here instead, so a change to the package's
/// defaults fails a test rather than silently changing behaviour.
AndroidNotificationOptions transferNotificationOptions(
  TransferNotificationText text,
) => AndroidNotificationOptions(
  channelId: 'sambago_transfers',
  channelName: text.channelName,
  channelDescription: text.channelDescription,
  // Only the two values that differ from the plugin's defaults are set.
  //
  // The notification names a file the user is downloading, so it does not
  // belong on a lock screen anyone can read; the plugin would make it
  // public.
  visibility: NotificationVisibility.VISIBILITY_SECRET,
  // And it must not re-alert on every progress update: the plugin defaults
  // this to false, which would buzz the device each time a percentage
  // changes over a twenty-minute transfer.
  onlyAlertOnce: true,
);

/// The task options for the transfer service.
///
/// `allowWakeLock` and `allowWifiLock` are section 4.3 MUSTs. The plugin
/// ties both to the service's lifetime, and the service exists only while
/// there is something to transfer, so "release them as soon as they're idle"
/// follows from stopping the service rather than needing its own code.
///
/// Nothing periodic: the queue drives itself from its own callbacks, and a
/// repeating event would wake the isolate to do nothing. Nothing on boot
/// either -- a transfer the user started is theirs to restart, and a
/// foreground service that appears unprompted after a reboot is the kind of
/// thing Play review asks about.
ForegroundTaskOptions get transferForegroundTaskOptions =>
    ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.nothing(),
      allowWifiLock: true,
    );

/// The drift connect port the service isolate should attach to.
///
/// Set during start-up by the app's bootstrap, which is the only place that
/// has the database. A top-level variable because the value has to be
/// reachable from [ForegroundServiceHost] without threading the database
/// through a host that has no other use for it.
SendPort? transferDatabaseConnectPort;

/// The service isolate's entry point.
///
/// Must be a top-level function annotated for AOT, because the platform
/// looks it up by name in a fresh engine where nothing else has run.
@pragma('vm:entry-point')
void startTransferService() {
  FlutterForegroundTask.setTaskHandler(TransferTaskHandler());
}

/// Runs the queue inside the foreground service's isolate.
///
/// Built by `transferTaskHandlerBuilder`, which the app sets during start-up
/// so this file does not have to know how a queue is assembled.
class TransferTaskHandler extends TaskHandler {
  TransferQueue? _queue;
  static final _log = Logger('transfers.service');

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final builder = transferTaskHandlerBuilder;
    if (builder == null) {
      _log.severe('no queue builder registered; the service can do nothing');
      return;
    }
    final queue = await builder();
    _queue = queue;
    await queue.start();
    _log.info('transfer service isolate started (${starter.name})');
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // Nothing periodic to do; the queue drives itself.
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    // `isTimeout` is Android's `Service.onTimeout`, which section 6.2
    // requires handling: when a `dataSync` service hits its 6 h / 24 h
    // budget the platform gives it seconds to get out. The queue's own
    // `stop` is the checkpoint -- it cancels the workers, waits briefly for
    // them to leave, and leaves every item `paused`, which is exactly the
    // "paused - open the app to continue" state the spec asks for.
    if (isTimeout) {
      _log.warning('dataSync budget exhausted; checkpointing the queue');
    }
    await _queue?.stop();
    _queue = null;
  }

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.launchApp('/transfers');
  }
}

/// Builds the queue the service isolate runs.
///
/// Registered by the app's bootstrap. A function rather than an instance
/// because the service isolate is a different engine: nothing the UI built
/// exists there, so it has to be built again from the shared database.
Future<TransferQueue> Function()? transferTaskHandlerBuilder;

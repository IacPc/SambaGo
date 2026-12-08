/// The Android background host: a `dataSync` foreground service.
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_notification_text.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Could not start the foreground service.
final class ForegroundServiceFailure extends Failure {
  /// Creates the failure from the platform's reason.
  const new({required super.message, super.technicalDetail})
    : super(isRetryable: true);
}

/// Where tapping the progress notification takes the user.
///
/// A literal rather than `Routes.transfers`: this file runs inside the
/// service's engine, and importing the router would pull every screen in the
/// app into it. `router_test.dart` asserts the two agree, which is what the
/// single-source-of-truth rule is actually protecting against.
const transfersDeepLink = '/transfers';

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
  BackgroundHostPlacement get placement => _usingFallback
      ? fallback.placement
      : BackgroundHostPlacement.foregroundService;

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
    final notificationsAllowed = await requestTransferNotificationPermission();

    _configure(text);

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

  /// Asks for notification permission, explaining why first.
  ///
  /// Returns whether a notification can actually be shown. A refusal is not
  /// an error: section 6.2 says the service still runs.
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

/// The service isolate's entry point.
///
/// Must be a top-level function annotated for AOT, because the platform
/// looks it up by name in a fresh engine where nothing else has run.
@pragma('vm:entry-point')
void startTransferService() {
  // `setTaskHandler` initialises the binding, so this entry point does not
  // have to -- but nothing installs the log, and until it did every record
  // this isolate produced was dropped. See [installAppLog].
  installAppLog();
  FlutterForegroundTask.setTaskHandler(TransferTaskHandler());
}

/// Runs the queue inside the foreground service's isolate.
///
/// This is a second Flutter engine: nothing the UI built exists here, so the
/// queue, its database, its SMB sessions and its credential store are all
/// opened from scratch by [TransferRuntimeBuilder]. Section 3.3 asks for
/// exactly that -- "the background isolate opens its own SMB pool and reads
/// credentials from secure storage itself; the UI never passes passwords over
/// ports".
class TransferTaskHandler extends TaskHandler {
  TransferRuntime? _runtime;
  StreamSubscription<QueueSnapshot>? _snapshots;
  TransferNotificationText? _text;
  var _revision = 0;

  static final _log = Logger('transfers.service');

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // Read from the ARB files for the device's locale rather than passed in
    // from the UI. The platform can start this service when no UI is running,
    // and a closure cannot cross between two Flutter engines anyway.
    _text = transferNotificationTextForPlatformLocale();

    final runtime =
        await (transferRuntimeBuilder ?? TransferRuntimeBuilder.build)();
    _runtime = runtime;
    _snapshots = runtime.queue.snapshots.listen(_onSnapshot);
    await runtime.queue.start();
    _log.info('transfer service isolate started (${starter.name})');
  }

  /// Reflects a change onto the notification and back to the UI.
  void _onSnapshot(QueueSnapshot snapshot) {
    final event = TransferEvent(snapshot: snapshot, revision: ++_revision);
    // The UI may not be running. `sendDataToMain` looks the port up by name
    // and does nothing when there is nobody there, which is the behaviour
    // wanted: the database is the durable record either way.
    FlutterForegroundTask.sendDataToMain(event.toWire());

    final text = _text;
    if (text != null) {
      unawaited(
        _ignoringFailure(
          'notification update',
          () => FlutterForegroundTask.updateService(
            notificationTitle: text.channelName,
            notificationText: TransferNotificationBody.of(snapshot, text),
          ),
        ),
      );
    }

    // Nothing left to do. Section 4.3 requires the wake and Wi-Fi locks to be
    // released as soon as transfers are idle, and the plugin ties both to the
    // service's lifetime, so stopping the service is how that happens.
    if (snapshot.isEmpty) {
      _log.info('queue is empty; stopping the service');
      unawaited(
        _ignoringFailure('service stop', FlutterForegroundTask.stopService),
      );
    }
  }

  /// Runs [action], logging rather than throwing if it fails.
  ///
  /// Both callers talk to a service that may already be on its way out while
  /// a last snapshot is still in flight. Neither failure is worth taking a
  /// transfer down for, and an unhandled error in a service isolate is not
  /// something a user can see or act on.
  static Future<void> _ignoringFailure(
    String what,
    Future<Object?> Function() action,
  ) async {
    try {
      await action();
    } on Object catch (e) {
      _log.fine('$what dropped: $e');
    }
  }

  @override
  void onReceiveData(Object data) {
    final command = TransferCommand.fromWire(data);
    if (command == null) return;
    final queue = _runtime?.queue;
    if (queue == null) {
      _log.warning('a command arrived before the queue was built');
      return;
    }
    unawaited(_apply(command, queue));
  }

  Future<void> _apply(TransferCommand command, TransferQueue queue) async {
    try {
      switch (command.kind) {
        case TransferCommandKind.enqueueDownload:
          final serverId = command.serverId;
          final share = command.share;
          final remotePath = command.remotePath;
          final fileName = command.fileName;
          if (serverId == null ||
              share == null ||
              remotePath == null ||
              fileName == null) {
            _log.warning('an incomplete enqueue command was dropped');
            return;
          }
          final millis = command.remoteModifiedMillis;
          await queue.enqueueDownload(
            serverId: serverId,
            share: share,
            remotePath: remotePath,
            fileName: fileName,
            totalBytes: command.totalBytes,
            remoteModified: millis == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true),
          );
        case TransferCommandKind.enqueueUpload:
          final serverId = command.serverId;
          final share = command.share;
          final remotePath = command.remotePath;
          final fileName = command.fileName;
          final localTarget = command.localTarget;
          if (serverId == null ||
              share == null ||
              remotePath == null ||
              fileName == null ||
              localTarget == null) {
            _log.warning('an incomplete upload command was dropped');
            return;
          }
          await queue.enqueueUpload(
            serverId: serverId,
            share: share,
            remotePath: remotePath,
            fileName: fileName,
            localTarget: localTarget,
            // Absent means the sender did not say, and the queue's own
            // default -- ask rather than guess -- is the right answer.
            conflict: command.conflict ?? ConflictPolicy.fail,
            totalBytes: command.totalBytes,
          );
        case TransferCommandKind.resolveConflict:
          final id = command.id;
          final conflict = command.conflict;
          if (id == null || conflict == null) {
            _log.warning('an incomplete conflict answer was dropped');
            return;
          }
          await queue.resolveConflict(id, conflict);
        case TransferCommandKind.pause:
          if (command.id != null) await queue.pause(command.id!);
        case TransferCommandKind.resume:
          if (command.id != null) await queue.resume(command.id!);
        case TransferCommandKind.cancel:
          if (command.id != null) await queue.cancel(command.id!);
        case TransferCommandKind.pauseAll:
          await queue.pauseAll();
        case TransferCommandKind.resumeAll:
          await queue.resumeAll();
        case TransferCommandKind.cancelAll:
          await queue.cancelAll();
        case TransferCommandKind.refresh:
          // A pump as well as an emit. "Refresh" used to mean only "tell me
          // again what you already know", which was enough while every
          // enqueue arrived here as its own command. The enqueue is durable
          // first now -- written to the database by the UI's isolate before
          // any host is asked for -- so a refresh is also how this isolate is
          // told to go and look for a row it never saw written.
          await queue.pumpPending();
          await queue.refreshSnapshot();
      }
    } on Object catch (error, stack) {
      // A command that throws must not kill the service and every transfer
      // with it.
      _log.severe('command ${command.kind.name} failed', error, stack);
    }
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
    await _snapshots?.cancel();
    _snapshots = null;
    // `dispose` stops the queue *and* closes the database this isolate
    // opened. Leaving it open would hold a connection for a service that no
    // longer exists.
    await _runtime?.dispose();
    _runtime = null;
  }

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.launchApp(transfersDeepLink);
  }
}

/// Builds the runtime the service isolate drives.
///
/// Null in production, where [TransferRuntimeBuilder.build] is used. A test
/// sets this to supply an in-memory database and a fake SMB server, which is
/// the only way to exercise the handler without a device.
Future<TransferRuntime> Function()? transferRuntimeBuilder;

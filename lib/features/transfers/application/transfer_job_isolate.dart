/// The isolate a user-initiated data transfer job runs.
library;

import 'dart:async';

import 'package:logging/logging.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/foreground_service_host.dart';
import 'package:samba_go/features/transfers/application/transfer_notification_text.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/platform/transfer_job.g.dart';

/// The job isolate's entry point.
///
/// Must be a top-level function annotated for AOT: `TransferJobService` looks
/// it up by handle in a fresh engine where nothing else has run. The handle is
/// produced on the Dart side -- only the VM can turn a function into one --
/// and travels to Kotlin in the job's extras.
///
/// A second entry point rather than reusing [startTransferService], because
/// that one hands itself to `flutter_foreground_task`'s `TaskHandler` and
/// talks to the UI over that plugin's channels. Those channels belong to the
/// plugin's own service, and this isolate is hosted by a `JobService`
/// instead, so nothing on the other end would answer.
@pragma('vm:entry-point')
Future<void> startTransferJob() async {
  await TransferJobIsolate().start();
}

/// Runs the queue inside a user-initiated data transfer job.
///
/// The same shape as [TransferTaskHandler] and for the same reason given
/// there: this is a second Flutter engine, so nothing the UI built exists
/// here and [TransferRuntimeBuilder] opens the queue, its database, its SMB
/// sessions and its credential store from scratch. Section 3.3 asks for
/// exactly that -- "the background isolate opens its own SMB pool and reads
/// credentials from secure storage itself; the UI never passes passwords over
/// ports".
class TransferJobIsolate implements TransferJobEvents {
  /// Creates the isolate's driver.
  new({TransferJobHost? host}) : _host = host ?? TransferJobHost();

  final TransferJobHost _host;

  TransferRuntime? _runtime;
  StreamSubscription<QueueSnapshot>? _snapshots;
  TransferNotificationText? _text;

  static final _log = Logger('transfers.job.isolate');

  /// Builds the runtime and starts the queue.
  Future<void> start() async {
    TransferJobEvents.setUp(this);

    // Read from the ARB files for the device's locale rather than passed in
    // from the UI: the platform can start this job when no UI is running, and
    // a closure cannot cross between two Flutter engines anyway.
    _text = transferNotificationTextForPlatformLocale();

    final runtime =
        await (transferRuntimeBuilder ?? TransferRuntimeBuilder.build)();
    _runtime = runtime;
    _snapshots = runtime.queue.snapshots.listen(_onSnapshot);
    await runtime.queue.start();
    _log.info('transfer job isolate started');
  }

  /// Reflects a change onto the job's mandatory notification.
  ///
  /// No `sendDataToMain` equivalent here, and none is needed: the UI reads the
  /// database, which is the durable record either way, and a job has no
  /// plugin channel to the main isolate. The one thing the platform insists on
  /// is that the notification stays current.
  void _onSnapshot(QueueSnapshot snapshot) {
    final text = _text;
    if (text != null) {
      unawaited(
        _ignoringFailure(
          'notification update',
          () => _host.updateNotification(
            text.channelName,
            TransferNotificationBody.of(snapshot, text),
          ),
        ),
      );
    }

    // Section 4.3 requires the wake and Wi-Fi locks released as soon as
    // transfers are idle. For a job that means ending it: the platform holds
    // the network while the job runs, so a finished queue that keeps its job
    // open is holding exactly what the spec says to let go.
    if (snapshot.isEmpty) {
      _log.info('queue is empty; ending the job');
      unawaited(_ignoringFailure('job cancel', _host.cancel));
    }
  }

  @override
  void onStopJob() {
    // `onStopJob`: the platform is taking the job away and there are seconds,
    // not minutes. The queue's own `stop` is the checkpoint -- it cancels the
    // workers, waits briefly, and leaves every item `paused`, which is the
    // "paused - open the app to continue" state section 6.2 asks for.
    //
    // The same response as `Service.onTimeout` and as iOS's expiring
    // background task. Three platforms take execution away for three
    // different reasons and the right answer is identical.
    _log.warning('the job is being stopped; checkpointing the queue');
    unawaited(_shutDown());
  }

  Future<void> _shutDown() async {
    await _snapshots?.cancel();
    _snapshots = null;
    // `dispose` stops the queue *and* closes the database this isolate
    // opened. Leaving it open would hold a connection for a job that no
    // longer exists.
    await _runtime?.dispose();
    _runtime = null;
  }

  /// Runs [action], logging rather than throwing if it fails.
  ///
  /// Both callers talk to a job that may already be on its way out while a
  /// last snapshot is still in flight. Neither failure is worth taking a
  /// transfer down for, and an unhandled error in a job isolate is not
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
}

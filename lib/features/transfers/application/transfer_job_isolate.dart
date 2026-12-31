/// The isolate a user-initiated data transfer job runs.
library;

import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/foreground_service_host.dart';
import 'package:samba_go/features/transfers/application/transfer_notification_text.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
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
/// **The binding first, before anything touches a channel.**
///
/// `runApp` does this for the UI isolate, and `flutter_foreground_task` does
/// it for [startTransferService] inside `setTaskHandler` -- so neither of the
/// other two hosts had to say it, and this one was written in their image
/// without it. Nothing here calls `runApp`, so the binding does not exist
/// until it is asked for, and the first `setMessageHandler` on a Pigeon
/// channel throws "Binding has not yet been initialized".
///
/// That throw is what the job's silence was. On a device the job started,
/// took its quota exemption and posted its notification -- all of which is
/// Kotlin's work and happens whatever Dart does -- and then the entry point
/// died on its first line, so the queue was never built and not one SMB
/// connection was opened. An unhandled exception in a background isolate
/// goes to the log and nowhere else: no crash, no failed transfer, just a
/// job sitting there with items left `queued`.
///
/// The plugin registrant is the matching half. The engine's own
/// auto-registration puts the Java side of each plugin on the messenger, but
/// a plugin's *Dart* implementation registers itself separately, and in a
/// secondary isolate that only happens when asked. Both calls are
/// idempotent.
@pragma('vm:entry-point')
Future<void> startTransferJob() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  installAppLog();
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
  new({
    TransferJobHost? host,
    this.emptyGrace = const Duration(seconds: 10),
    this.syncInterval = const Duration(seconds: 2),
  }) : _host = host ?? TransferJobHost();

  final TransferJobHost _host;

  TransferRuntime? _runtime;
  StreamSubscription<QueueSnapshot>? _snapshots;
  TransferNotificationText? _text;
  QueueSnapshot? _snapshot;
  Timer? _endTimer;
  Timer? _syncTimer;
  var _syncing = false;
  var _ending = false;

  /// How long an empty queue is given before the job gives up on it.
  ///
  /// Long enough to cover an enqueue the app is in the middle of -- including
  /// one held up behind a permission prompt the user has to answer -- and
  /// short enough that a job started with genuinely nothing to do hands its
  /// network and its quota exemption straight back.
  final Duration emptyGrace;

  /// How often the stored queue is re-read for changes the UI made.
  ///
  /// This isolate has no inbound channel -- ADR 0026 -- so the database is the
  /// only way the UI can say Resume, Retry, Pause, Cancel or "Keep both", and
  /// nothing here would look at it between events of its own (QD-15). Two
  /// seconds is a tap's worth of latency for one indexed read.
  final Duration syncInterval;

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
    // Stopped while the runtime was still being built: there is no job left to
    // run a queue in.
    if (_ending) {
      await runtime.dispose();
      return;
    }
    _runtime = runtime;
    // What a stopped job left waiting for the network. The platform only
    // starts this job once there is one, and a queue that starts online never
    // sees the connectivity *change* that would otherwise wake these.
    for (final item in await runtime.repository.loadAll()) {
      if (item.state == TransferState.waitingForNetwork) {
        await runtime.repository.transition(item.id, TransferState.queued);
      }
    }
    _snapshots = runtime.queue.snapshots.listen(_onSnapshot);
    await runtime.queue.start();
    _syncTimer = Timer.periodic(syncInterval, (_) => unawaited(_sync()));
    _log.info('transfer job isolate started');
  }

  /// Applies what the UI wrote to the stored queue since the last look.
  Future<void> _sync() async {
    final runtime = _runtime;
    if (_syncing || _ending || runtime == null) return;
    _syncing = true;
    try {
      await runtime.queue.syncWithStore();
    } on Object catch (e) {
      _log.fine('queue sync dropped: $e');
    } finally {
      _syncing = false;
    }
  }

  /// Reflects a change onto the job's mandatory notification.
  ///
  /// The notification is all the job can say: its engine is hosted by a
  /// `JobService` and has no channel to the UI's isolate. The UI learns what
  /// happened from the database instead -- see `JobTransferController`, which
  /// polls it, because drift will not re-run a stream query for a write made
  /// through another isolate's connection.
  void _onSnapshot(QueueSnapshot snapshot) {
    _snapshot = snapshot;
    final text = _text;
    if (text != null) {
      unawaited(
        _ignoringFailure(
          'notification update',
          () => _host.updateNotification(
            text.channelName,
            TransferNotificationBody.of(snapshot, text),
            TransferNotificationBody.percentOf(snapshot),
          ),
        ),
      );
    }

    // Section 4.3 requires the wake and Wi-Fi locks released as soon as
    // transfers are idle. For a job that means ending it: the platform holds
    // the network while the job runs, so a finished queue that keeps its job
    // open is holding exactly what the spec says to let go.
    //
    // **But not the instant it looks idle.** This used to end the job on the
    // first empty snapshot, and on a device that lost a 19 MiB download: the
    // app schedules the job and only *then* enqueues the item, so the job's
    // isolate booted, read an empty queue and quit 1.5 s before the row was
    // written. Nothing ran it afterwards and the item sat "Queued" forever.
    // The ordering is fixed on the other side too -- the enqueue comes first
    // now -- but a job is started by the platform, not by the app, so "there
    // is nothing to do yet" has to be a wait rather than a verdict.
    if (snapshot.isEmpty) {
      _endTimer ??= Timer(emptyGrace, () => unawaited(_endIfStillEmpty()));
    } else {
      _endTimer?.cancel();
      _endTimer = null;
    }
  }

  /// Ends the job, unless work turned up while the grace ran.
  Future<void> _endIfStillEmpty() async {
    _endTimer = null;
    if (_ending) return;
    // One last look at the stored queue. A row written by the UI's isolate is
    // one nothing in this isolate has observed: drift does not notify across
    // connections, and the pump only runs when this isolate thinks something
    // changed. Without this the grace would expire on a queue that had work
    // in it all along.
    final runtime = _runtime;
    if (runtime != null) {
      await _ignoringFailure('queue pump', runtime.queue.pumpPending);
    }
    if (!(_snapshot?.isEmpty ?? true)) return;
    // And the rows themselves, because a snapshot is built asynchronously and
    // can lag the pump above. Ending on a stale one strands the item: while
    // this job is running, an enqueue does not schedule another.
    if (runtime != null) {
      final items = await runtime.repository.loadAll();
      if (items.any(
        (i) =>
            i.state == TransferState.queued ||
            i.state == TransferState.running ||
            i.state == TransferState.waitingForNetwork,
      )) {
        return;
      }
    }
    if (_ending) return;
    _ending = true;
    _log.info('queue is empty; ending the job');
    unawaited(_ignoringFailure('job cancel', _host.cancel));
  }

  @override
  void onStopJob(bool connectivityLost) {
    // `onStopJob`: the platform is taking the job away and there are seconds,
    // not minutes. The queue's own `stop` is the checkpoint.
    //
    // Not `paused`, which means the user decided and which nothing restarts.
    // The platform reschedules this job, so what was running goes back to
    // where the next run will pick it up, from the same offset (ADR 0030).
    // The foreground service differs: its timeout is a quota that has run
    // out, with no rerun coming.
    _log.warning('the job is being stopped; checkpointing the queue');
    unawaited(
      _shutDown(
        connectivityLost
            ? TransferState.waitingForNetwork
            : TransferState.queued,
      ),
    );
  }

  Future<void> _shutDown(TransferState leaveRunningAs) async {
    // Before the subscription goes, so a grace that was still counting cannot
    // fire into a torn-down runtime and cancel a job the platform has already
    // taken back.
    _endTimer?.cancel();
    _endTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    _ending = true;
    await _snapshots?.cancel();
    _snapshots = null;
    final runtime = _runtime;
    _runtime = null;
    await runtime?.queue.stop(leaveRunningAs: leaveRunningAs);
    // `dispose` closes the database this isolate opened. Leaving it open would
    // hold a connection for a job that no longer exists.
    await runtime?.dispose();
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

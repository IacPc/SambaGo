/// Runs the transfer queue: what is allowed to start, and what happens next.
library;

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_grace.dart';
import 'package:samba_go/features/transfers/application/background_grace_text.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/download_worker.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/application/transfer_worker.dart';
import 'package:samba_go/features/transfers/application/upload_source.dart';
import 'package:samba_go/features/transfers/application/upload_worker.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// A live view of one running item, for the UI and the notification.
final class RunningTransfer {
  /// Creates a snapshot of a running item.
  const new({required this.item, required this.rate});

  /// The item as the worker last reported it.
  final TransferItem item;

  /// Its smoothed rate and ETA.
  final TransferRate rate;
}

/// Everything the app bar's compact indicator needs, in one value.
final class QueueSnapshot {
  /// Creates a snapshot.
  const new({
    required this.running,
    required this.queued,
    required this.waitingForNetwork,
    required this.paused,
    required this.failed,
    required this.bytesDone,
    required this.bytesTotal,
    required this.combinedRate,
  });

  /// Nothing in the queue at all.
  static const QueueSnapshot idle = QueueSnapshot(
    running: [],
    queued: 0,
    waitingForNetwork: 0,
    paused: 0,
    failed: 0,
    bytesDone: 0,
    bytesTotal: 0,
    combinedRate: 0,
  );

  /// The items moving bytes now.
  final List<RunningTransfer> running;

  /// How many are waiting for a slot.
  final int queued;

  /// How many are stopped for want of a network.
  final int waitingForNetwork;

  /// How many the user paused.
  final int paused;

  /// How many failed and could be retried.
  final int failed;

  /// Bytes transferred across every unfinished item.
  final int bytesDone;

  /// Bytes expected across every unfinished item whose size is known.
  final int bytesTotal;

  /// The sum of the running items' rates.
  final double combinedRate;

  /// Whether anything is happening worth showing an indicator for.
  bool get isBusy => running.isNotEmpty || queued > 0 || waitingForNetwork > 0;

  /// Whether there is anything at all to report.
  bool get isEmpty => !isBusy && paused == 0 && failed == 0;

  /// Overall progress from 0 to 1, or `null` when no size is known.
  double? get fraction =>
      bytesTotal > 0 ? (bytesDone / bytesTotal).clamp(0.0, 1.0) : null;

  /// How many items are not finished.
  int get activeCount =>
      running.length + queued + waitingForNetwork + paused + failed;
}

/// Schedules and runs transfers.
///
/// Owns the decision of what runs and what happens when something stops. It
/// does not own the bytes -- a [TransferWorker] does -- and it does not own
/// the foreground service, which starts and stops it.
///
/// Both directions share this one scheduler, as section 4.3 requires. The
/// only place the direction is consulted is the worker factory.
class TransferQueue {
  /// Creates a queue.
  new({
    required this.repository,
    required this.sessions,
    required this.partDirectory,
    required this.destination,
    required this.uploadSource,
    this.concurrency = defaultConcurrency,
    this.cancelGrace = const Duration(seconds: 2),
    Connectivity? connectivity,
    TransferWorker Function(TransferQueueWorkerRequest)? workerFactory,
    BackgroundGrace? background,
    BackgroundGraceText? backgroundText,
  }) : _connectivity = connectivity ?? Connectivity(),
       _workerFactory = workerFactory ?? _defaultWorkerFactory,
       _background = background ?? const NoBackgroundGrace(),
       _backgroundText = backgroundText ?? const BackgroundGraceText.fallback();

  /// iOS's background reprieve, held while work is in flight (section 7).
  ///
  /// On Android this is a [NoBackgroundGrace] and does nothing, because the
  /// foreground service covers it with a stronger guarantee: a service runs
  /// until stopped, where a reprieve expires.
  final BackgroundGrace _background;

  /// The words iOS 26+ shows in its own progress UI.
  final BackgroundGraceText _backgroundText;

  StreamSubscription<void>? _expirySubscription;

  /// Whether a reprieve is currently held.
  bool _holdingGrace = false;

  /// Section 4.3: "default concurrency 2 (configurable)".
  ///
  /// Two, not more: a single SMB server is usually one spinning disk or one
  /// NAS CPU, and a third parallel read mostly makes all three slower while
  /// multiplying the connections the server has to hold.
  static const defaultConcurrency = 2;

  /// The persistent queue.
  final TransferRepository repository;

  /// Where SMB sessions come from.
  final TransferSessions sessions;

  /// The app-private directory holding `.part` files.
  final Directory partDirectory;

  /// How many items may run at once.
  final int concurrency;

  /// How long a cancelled worker is given to leave before it is detached.
  ///
  /// A worker blocked in a native call -- an SMB connect that never answers --
  /// cannot be interrupted, and its token is only looked at between calls. If
  /// the queue waited for it, the item would stay in [_active] for ever: the
  /// pump skips active items, so Resume found the item "already running" and
  /// did nothing, and the hung worker held one of the [concurrency] slots
  /// besides (QD-15). After this grace the queue stops counting it and lets
  /// the item run again; the old worker's late result is ignored.
  final Duration cancelGrace;

  /// Builds the destination a finished download is published to.
  ///
  /// A factory rather than an instance: on Android the destination depends
  /// on a user choice (MediaStore or a SAF folder) that can change between
  /// one transfer and the next.
  final DownloadDestination Function() destination;

  /// Where an upload's local bytes are read from.
  final UploadSource uploadSource;

  final Connectivity _connectivity;
  final TransferWorker Function(TransferQueueWorkerRequest) _workerFactory;

  final Map<String, _ActiveTransfer> _active = <String, _ActiveTransfer>{};
  final Set<Future<void>> _inFlight = <Future<void>>{};
  final StreamController<QueueSnapshot> _snapshots =
      StreamController<QueueSnapshot>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  var _started = false;
  var _pumping = false;
  var _hasNetwork = true;
  var _sawFirstConnectivityEvent = false;
  Set<ConnectivityResult> _networks = const {};

  /// Counts changes of network, so a failure can be told apart from one that
  /// happened on a network the device has since left.
  var _networkChanges = 0;

  static final _log = Logger('transfers.queue');

  /// Snapshots for the UI, emitted whenever anything changes.
  Stream<QueueSnapshot> get snapshots => _snapshots.stream;

  /// How many items are running right now.
  int get runningCount => _active.length;

  /// Whether the queue has been started.
  bool get isStarted => _started;

  /// Starts the queue, recovering anything a previous process left running.
  ///
  /// Idempotent, because the foreground service may be asked to start while
  /// it is already up.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Before anything else: rows still marked `running` belong to a process
    // that no longer exists. Section 4.3's acceptance test -- kill the app
    // mid-download, relaunch, resume from the offset -- is this line.
    final recovered = await repository.recoverInterrupted();
    if (recovered > 0) {
      _log.info('recovered $recovered interrupted transfer(s)');
    }

    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      _onConnectivityChanged,
    );
    // Section 7: "it can expire, so checkpoint and resume on the next
    // foreground." The checkpoint is `stop`, which is the same path
    // `Service.onTimeout` uses on Android -- the two platforms take the app's
    // execution away for different reasons and the correct response is
    // identical.
    _expirySubscription = _background.expiring.listen((_) {
      _log.info('the background reprieve is ending; checkpointing');
      unawaited(stop());
    });
    await _pump();
  }

  /// Stops scheduling and pauses whatever is running.
  ///
  /// Used by `Service.onTimeout`, which has seconds to checkpoint and get
  /// out: section 6.2 requires the queue to be left in a state the user can
  /// resume from, not abandoned mid-write.
  Future<void> stop({
    TransferState leaveRunningAs = TransferState.paused,
  }) async {
    _started = false;
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    await _expirySubscription?.cancel();
    _expirySubscription = null;
    await _releaseGrace();

    final active = _active.values.toList();
    for (final transfer in active) {
      transfer
        ..stoppedByQueue = true
        ..cancel.cancel();
      await repository.transition(transfer.item.id, leaveRunningAs);
    }

    // Wait for the cancelled workers to actually leave. Without this, a
    // worker still inside a read goes on reporting progress after the queue
    // believes it has stopped -- on Android a database write racing process
    // death, and in a test a write to a database the test has closed.
    //
    // Bounded, because `Service.onTimeout` has seconds, not minutes: a
    // worker wedged in a socket read must not hold up a shutdown the
    // platform is about to force anyway.
    if (_inFlight.isNotEmpty) {
      await Future.wait(_inFlight.toList()).timeout(
        stopGrace,
        onTimeout: () {
          _log.warning('gave up waiting for a worker to stop');
          return const <void>[];
        },
      );
    }

    _active.clear();
    _inFlight.clear();
    await sessions.closeAll();
    _emit();
  }

  /// How long [stop] waits for cancelled workers before giving up.
  static const stopGrace = Duration(seconds: 5);

  /// Releases everything. The queue cannot be restarted afterwards.
  Future<void> dispose() async {
    await stop();
    await _snapshots.close();
  }

  /// Adds a download for [fileName] at [remotePath] on [serverId].
  Future<TransferItem> enqueueDownload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    int? totalBytes,
    DateTime? remoteModified,
  }) async {
    final item = await repository.enqueue(
      TransferItem(
        id: repository.newId(),
        direction: TransferDirection.download,
        serverId: serverId,
        share: share,
        remotePath: remotePath,
        fileName: fileName,
        totalBytes: totalBytes,
        remoteModified: remoteModified,
        createdAt: DateTime.now().toUtc(),
      ),
    );
    await _pump();
    return item;
  }

  /// Adds an upload of the local file or URI [localTarget].
  ///
  /// [remotePath] is where it should land, [fileName] the name to give it.
  /// [conflict] is what to do if something is already there; the default
  /// reports the collision back rather than guessing, which is what makes
  /// section 4.3's dialog possible.
  Future<TransferItem> enqueueUpload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    required String localTarget,
    ConflictPolicy conflict = ConflictPolicy.fail,
    int? totalBytes,
  }) async {
    final item = await repository.enqueue(
      TransferItem(
        id: repository.newId(),
        direction: TransferDirection.upload,
        serverId: serverId,
        share: share,
        remotePath: remotePath,
        fileName: fileName,
        localTarget: localTarget,
        totalBytes: totalBytes,
        conflict: conflict,
        createdAt: DateTime.now().toUtc(),
      ),
    );
    await _pump();
    return item;
  }

  /// Queues [id] again with [conflict], after the user answered the dialog.
  ///
  /// The policy is stored on the item rather than held in memory, because
  /// the upload it applies to may not start for minutes and may outlive the
  /// process. Returns the item, or `null` when it has gone or is not in a
  /// state that can be resumed.
  Future<TransferItem?> resolveConflict(
    String id,
    ConflictPolicy conflict,
  ) async {
    final item = await repository.load(id);
    if (item == null) return null;
    if (!item.state.isResumable) return null;
    final queued =
        item.copyWith(conflict: conflict).transitionTo(TransferState.queued) ??
        item.copyWith(conflict: conflict, state: TransferState.queued);
    // `transitionTo` clears the failure for us, so the item stops reading as
    // "already exists" the moment the user has answered.
    await repository.save(queued);
    await _pump();
    return queued;
  }

  /// Pauses [id], stopping it mid-transfer if it is running.
  Future<void> pause(String id) async {
    final active = _active[id]?..signalStop();
    await repository.transition(id, TransferState.paused);
    if (active != null) await _awaitExit(active);
    // The worker's own completion will clear it from `_active` and pump; if
    // it was not running, pump now so a freed slot is used.
    if (!_active.containsKey(id)) await _pump();
    _emit();
  }

  /// Returns [id] to the queue.
  Future<void> resume(String id) async {
    await repository.transition(id, TransferState.queued);
    await _pump();
  }

  /// Retries a failed [id]. The same move as [resume], named for the UI.
  Future<void> retry(String id) => resume(id);

  /// Cancels [id] and discards its partial file.
  Future<void> cancel(String id) async {
    final active = _active[id]?..signalStop();
    final item = await repository.load(id);
    await repository.transition(id, TransferState.cancelled);
    if (active != null) await _awaitExit(active);
    if (item != null) {
      // Section 4.3: cancelling leaves no partial file behind.
      await DownloadWorker.discardPartialIn(partDirectory, item.id);
    }
    if (!_active.containsKey(id)) await _pump();
    _emit();
  }

  /// Pauses everything that is running or waiting.
  Future<void> pauseAll() async {
    final items = await repository.loadAll();
    for (final item in items) {
      if (item.state == TransferState.running ||
          item.state == TransferState.queued ||
          item.state == TransferState.waitingForNetwork) {
        await pause(item.id);
      }
    }
  }

  /// Resumes everything the user paused, and retries what failed.
  Future<void> resumeAll() async {
    final items = await repository.loadAll();
    for (final item in items) {
      if (item.state.isResumable) await resume(item.id);
    }
  }

  /// Cancels everything that has not finished.
  Future<void> cancelAll() async {
    final items = await repository.loadAll();
    for (final item in items) {
      if (!item.state.isTerminal) await cancel(item.id);
    }
  }

  /// Emits a snapshot without changing anything.
  ///
  /// The UI asks for this when it returns to the foreground. The queue only
  /// emits on change, and when it is running in the foreground service the UI
  /// may have been away for a whole transfer, so it has nothing to draw until
  /// the next byte arrives -- or nothing at all, if the queue has gone quiet.
  Future<void> refreshSnapshot() async => _emit();

  /// Re-reads the queue and starts anything that has become runnable.
  ///
  /// Every other caller of the pump has a reason to think something changed
  /// -- a worker finished, the user enqueued, the network came back. A
  /// background isolate has one more: a row written by *another* isolate,
  /// which nothing in this one observed. The job's isolate asks for this
  /// before it concludes that an empty queue means its work is done.
  Future<void> pumpPending() => _pump();

  /// Makes this queue agree with the stored one, then pumps.
  ///
  /// A background host's queue lives in a different isolate from the UI's, and
  /// there is no channel between them: `JobTransferController` sends every
  /// command to the UI isolate's own queue, which is not started and so only
  /// *writes the row*. Without this the job's queue never found out: a
  /// Resume, a Retry or a "Keep both" left a `queued` row nobody pumped, and a
  /// Pause left the worker moving bytes (QD-15). The job's isolate calls this
  /// on a timer, so the stored queue is the command channel.
  ///
  /// A running worker whose row is no longer `running` was stopped from
  /// somewhere else -- paused, cancelled, deleted -- and is told to leave.
  Future<void> syncWithStore() async {
    if (!_started) return;
    for (final active in _active.values.toList()) {
      final stored = await repository.load(active.item.id);
      if (stored?.state == TransferState.running) continue;
      _log.info(
        'stopping ${_short(active.item.id)}: stored state is '
        '${stored?.state.wireName ?? 'gone'}',
      );
      active.signalStop();
      if (stored == null || stored.state == TransferState.cancelled) {
        await DownloadWorker.discardPartialIn(partDirectory, active.item.id);
      }
      await _awaitExit(active);
    }
    await _pump();
  }

  /// Waits [cancelGrace] for [active] to leave, then stops counting it.
  Future<void> _awaitExit(_ActiveTransfer active) async {
    await active.exited.future.timeout(
      cancelGrace,
      onTimeout: () {
        _log.warning(
          'worker for ${_short(active.item.id)} did not leave after '
          '${cancelGrace.inMilliseconds} ms; detaching it',
        );
        if (identical(_active[active.item.id], active)) {
          _active.remove(active.item.id);
        }
      },
    );
  }

  /// Fills free slots with queued items, oldest first.
  ///
  /// Serialised by [_pumping]: several things call this at once -- a worker
  /// finishing, the user enqueuing, connectivity returning -- and two
  /// concurrent pumps would both see the same free slot and start the same
  /// item twice.
  Future<void> _pump() async {
    if (!_started || _pumping) return;
    _pumping = true;
    try {
      while (_active.length < concurrency) {
        // Checked each time round: `stop` can land while this loop is waiting
        // on the database, and must not be followed by a new start.
        if (!_started || !_hasNetwork) break;
        final items = await repository.loadAll();
        final next = items.firstWhereOrNull(
          (i) => i.state.isRunnable && !_active.containsKey(i.id),
        );
        if (next == null) break;

        final started = await repository.transition(
          next.id,
          TransferState.running,
        );
        if (started == null) continue; // lost a race; try the next one.
        _begin(started);
      }
    } finally {
      _pumping = false;
    }
    // After the pump, so the reprieve is asked for only when there is work and
    // released the moment there is none. iOS terminates an app that holds a
    // background task open past its deadline, so holding one idle is not
    // merely wasteful.
    await _syncGrace();
    _emit();
  }

  /// Takes or releases the background reprieve to match the work in flight.
  Future<void> _syncGrace() async {
    final busy = _active.isNotEmpty;
    if (busy && !_holdingGrace) {
      _holdingGrace = true;
      final grant = await _background.begin(
        title: _backgroundText.title,
        detail: _backgroundText.detail,
      );
      _log.fine('background grant: ${grant.name}');
    } else if (!busy && _holdingGrace) {
      await _releaseGrace();
    }
  }

  Future<void> _releaseGrace() async {
    if (!_holdingGrace) return;
    _holdingGrace = false;
    await _background.end();
  }

  /// Starts [item] running, and arranges for what happens when it stops.
  void _begin(TransferItem item) {
    final cancel = CancelToken();
    final tracker = TransferRateTracker();
    final active = _ActiveTransfer(
      item: item,
      cancel: cancel,
      tracker: tracker,
      startedOnNetwork: _networkChanges,
    );
    _active[item.id] = active;

    // Not awaited here: the pump's job is to fill slots, and a worker runs
    // for as long as the file takes. Its completion drives the next pump
    // instead. It is *tracked*, though, so `stop` can wait for it to leave
    // rather than letting a half-finished worker write to the database
    // afterwards.
    late Future<void> run;
    run = _run(active).whenComplete(() => _inFlight.remove(run));
    _inFlight.add(run);
  }

  Future<void> _run(_ActiveTransfer active) async {
    final item = active.item;
    try {
      final session = await sessions.sessionFor(item.serverId, item.share);
      if (session case Err(:final failure)) {
        await _finishWithFailure(item, failure, active: active);
        return;
      }

      final worker = _workerFactory(
        TransferQueueWorkerRequest(
          item: item,
          session: (session as Ok<SmbRepository>).value,
          destination: destination(),
          partDirectory: partDirectory,
          uploadSource: uploadSource,
          tracker: active.tracker,
        ),
      );

      final result = await worker.run(
        item,
        cancel: active.cancel,
        onProgress: (bytesDone, total, rate) {
          active
            ..item = active.item.copyWith(
              bytesDone: bytesDone,
              totalBytes: total ?? active.item.totalBytes,
            )
            ..rate = rate;
          // Dropped once the queue has stopped or this item has left it.
          // The alternative is a write arriving after shutdown, and a lost
          // progress update only costs re-reading the bytes since the last
          // flush.
          if (_started && _active.containsKey(item.id)) {
            unawaited(
              repository
                  .recordProgress(item.id, bytesDone)
                  .catchError((Object e) => _log.fine('dropped progress: $e')),
            );
          }
          _emit();
        },
      );

      switch (result) {
        case Ok(:final value):
          await repository.save(value.item);
          _log.info('completed ${_short(item.id)}');
        case Err(:final failure):
          await _finishWithFailure(item, failure, active: active);
      }
    } on Object catch (error, stack) {
      // A worker must never take the queue down with it. Without this, one
      // unexpected exception stops every other transfer too.
      _log.severe('transfer ${_short(item.id)} threw', error, stack);
      await _finishWithFailure(
        item,
        SmbFailure.of(
          SmbFailureKind.unknown,
          technicalDetail: error.runtimeType.toString(),
        ),
        active: active,
      );
    } finally {
      // Only if the slot is still this run's. A detached worker (see
      // [cancelGrace]) can wake up long after the item started again, and
      // removing the *new* run's entry would let the pump start it twice.
      if (identical(_active[item.id], active)) _active.remove(item.id);
      if (!active.exited.isCompleted) active.exited.complete();
      await _pump();
    }
  }

  /// Records why [item] stopped, distinguishing the cases the user can fix.
  Future<void> _finishWithFailure(
    TransferItem item,
    Failure failure, {
    required _ActiveTransfer active,
  }) async {
    // The queue itself stopped this worker, for the user or for a shutdown.
    // Whoever did that already recorded the state, and may have been
    // overtaken since -- a pause followed by a resume. Writing a state here
    // would overwrite a newer decision with a stale one.
    if (active.stoppedByQueue) return;

    if (failure is CancelledFailure) {
      // Cancelled without the queue asking, so the token fired from
      // somewhere else. Treat it as a pause the user can resume from rather
      // than as an error they have to understand.
      await repository.transition(item.id, TransferState.paused);
      return;
    }

    // Losing the network is not a failure the user should have to retry by
    // hand. Section 4.3's acceptance test is that airplane mode shows
    // "waiting for network" and then resumes automatically.
    if (_isNetworkFailure(failure)) {
      // If the network changed while this ran, the failure may be about the
      // one just left, and the change that would wake the item has already
      // been and gone. Try once more on the new one.
      await repository.transition(
        item.id,
        _hasNetwork && active.startedOnNetwork != _networkChanges
            ? TransferState.queued
            : TransferState.waitingForNetwork,
      );
      return;
    }

    final smb = failure is SmbFailure
        ? failure
        : SmbFailure.of(
            SmbFailureKind.unknown,
            technicalDetail: failure.technicalDetail ?? failure.message,
          );
    await repository.transition(item.id, TransferState.failed, failure: smb);
  }

  static bool _isNetworkFailure(Failure failure) =>
      failure is SmbFailure &&
      switch (failure.kind) {
        SmbFailureKind.hostUnreachable ||
        SmbFailureKind.connectionLost ||
        SmbFailureKind.timeout ||
        SmbFailureKind.hostNotFound => true,
        _ => false,
      };

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final hasNetwork =
        results.isNotEmpty && results.any((r) => r != ConnectivityResult.none);

    // The first event is the current state, not a change. Acting on it would
    // stop every transfer the moment the queue starts.
    if (!_sawFirstConnectivityEvent) {
      _sawFirstConnectivityEvent = true;
      _hasNetwork = hasNetwork;
      _networks = results.toSet();
      return;
    }
    final networks = results.toSet();
    final changed =
        networks.length != _networks.length || !networks.containsAll(_networks);
    _networks = networks;
    if (changed) _networkChanges++;
    if (hasNetwork == _hasNetwork) {
      // Online before and after, but not on the same network. Losing Wi-Fi
      // with mobile data on never passes through "none", and a share that is
      // unreachable over mobile is reachable again when Wi-Fi returns.
      if (hasNetwork && changed) {
        _log.info('network changed; retrying waiting transfers');
        unawaited(_resumeAfterNetwork());
      }
      return;
    }
    _hasNetwork = hasNetwork;

    if (!hasNetwork) {
      _log.info('network lost; parking transfers');
      unawaited(_parkForNetwork());
    } else {
      _log.info('network back; resuming transfers');
      unawaited(_resumeAfterNetwork());
    }
  }

  Future<void> _parkForNetwork() async {
    for (final transfer in _active.values.toList()) {
      transfer.signalStop();
      await repository.transition(
        transfer.item.id,
        TransferState.waitingForNetwork,
      );
      await _awaitExit(transfer);
    }
    // Queued items too: leaving them `queued` would have the pump start them
    // immediately and fail each one in turn.
    final items = await repository.loadAll();
    for (final item in items) {
      if (item.state == TransferState.queued) {
        await repository.transition(item.id, TransferState.waitingForNetwork);
      }
    }
    _emit();
  }

  Future<void> _resumeAfterNetwork() async {
    final items = await repository.loadAll();
    for (final item in items) {
      if (item.state == TransferState.waitingForNetwork) {
        await repository.transition(item.id, TransferState.queued);
      }
    }
    await _pump();
  }

  void _emit() {
    if (_snapshots.isClosed) return;
    unawaited(
      _buildSnapshot()
          .then((s) {
            if (!_snapshots.isClosed) _snapshots.add(s);
          })
          // Same reasoning as the progress write: a snapshot built while the
          // queue shuts down is not worth an unhandled error.
          .catchError((Object e) => _log.fine('dropped a snapshot: $e')),
    );
  }

  Future<QueueSnapshot> _buildSnapshot() async {
    final items = await repository.loadAll();
    var queued = 0;
    var waiting = 0;
    var paused = 0;
    var failed = 0;
    var bytesDone = 0;
    var bytesTotal = 0;

    for (final item in items) {
      if (item.state.isTerminal) continue;
      switch (item.state) {
        case TransferState.queued:
          queued++;
        case TransferState.waitingForNetwork:
          waiting++;
        case TransferState.paused:
          paused++;
        case TransferState.failed:
          failed++;
        case TransferState.running:
        case TransferState.completed:
        case TransferState.cancelled:
          break;
      }
      // Live progress for a running item comes from the worker, which is
      // ahead of the database between flushes.
      final live = _active[item.id]?.item;
      bytesDone += live?.bytesDone ?? item.bytesDone;
      bytesTotal += live?.totalBytes ?? item.totalBytes ?? 0;
    }

    final running = _active.values
        .map((a) => RunningTransfer(item: a.item, rate: a.rate))
        .toList();

    return QueueSnapshot(
      running: running,
      queued: queued,
      waitingForNetwork: waiting,
      paused: paused,
      failed: failed,
      bytesDone: bytesDone,
      bytesTotal: bytesTotal,
      combinedRate: running.fold(0, (sum, r) => sum + r.rate.bytesPerSecond),
    );
  }

  /// Builds the worker for a request, which is the only place the direction
  /// changes what the queue does.
  static TransferWorker _defaultWorkerFactory(
    TransferQueueWorkerRequest request,
  ) => switch (request.item.direction) {
    TransferDirection.download => DownloadWorker(
      session: request.session,
      destination: request.destination,
      partDirectory: request.partDirectory,
      rateTracker: request.tracker,
    ),
    TransferDirection.upload => UploadWorker(
      session: request.session,
      source: request.uploadSource,
      rateTracker: request.tracker,
    ),
  };

  static String _short(String id) =>
      id.length <= 8 ? id : '${id.substring(0, 8)}...';
}

/// What the queue hands a worker factory.
///
/// A class rather than four positional arguments, so a test substituting a
/// worker can read what it is being given.
final class TransferQueueWorkerRequest {
  /// Creates a request.
  const new({
    required this.item,
    required this.session,
    required this.destination,
    required this.partDirectory,
    required this.uploadSource,
    required this.tracker,
  });

  /// The item about to run. Its direction decides which worker is built.
  final TransferItem item;

  /// The SMB session to read or write through.
  final SmbRepository session;

  /// Where the finished file is published.
  final DownloadDestination destination;

  /// The app-private `.part` directory.
  final Directory partDirectory;

  /// Where an upload's local bytes are read from.
  final UploadSource uploadSource;

  /// The rate tracker whose readings the queue publishes.
  final TransferRateTracker tracker;
}

/// A running item, with the state the queue keeps about it.
final class _ActiveTransfer {
  new({
    required this.item,
    required this.cancel,
    required this.tracker,
    required this.startedOnNetwork,
  });

  /// The queue's count of network changes when this run began.
  final int startedOnNetwork;

  TransferItem item;
  final CancelToken cancel;
  final TransferRateTracker tracker;
  TransferRate rate = TransferRate.unknown;

  /// Set when the queue cancelled this worker on the user's behalf.
  ///
  /// The worker then reports a cancellation, and the queue must not record a
  /// state for it: whoever cancelled already did, and by the time the worker
  /// exits the user may have moved the item on again. Without this flag a
  /// pause followed quickly by a resume ended with the exiting worker
  /// writing `paused` over the user's `queued`, and the transfer never
  /// restarted.
  bool stoppedByQueue = false;

  /// Completed by `_run` when the worker has actually left.
  final Completer<void> exited = Completer<void>();

  /// Tells the worker to stop, and the queue not to record why.
  void signalStop() {
    stoppedByQueue = true;
    cancel.cancel();
  }
}

extension<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T element) test) {
    for (final element in this) {
      if (test(element)) return element;
    }
    return null;
  }
}

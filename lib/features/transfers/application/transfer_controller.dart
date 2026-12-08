/// The one surface the UI uses to command the transfer queue.
library;

import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Commands the queue, wherever it happens to be running.
///
/// The queue may be in this isolate (iOS, desktop, tests, and Android when a
/// foreground service was refused) or in the service's isolate. Section 3.3
/// requires feature code not to know which, so the UI depends on this and
/// never on [TransferQueue] directly.
abstract interface class TransferController {
  /// A short name for diagnostics.
  String get describe;

  /// Live counts and rates, and a revision the UI re-reads the queue on.
  Stream<TransferEvent> get events;

  /// The last event seen, so a new listener does not start blank.
  TransferEvent? get latest;

  /// Adds a download to the queue.
  Future<void> enqueueDownload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    int? totalBytes,
    DateTime? remoteModified,
  });

  /// Adds an upload to the queue.
  ///
  /// [localTarget] is a local path or a `content://` URI, never bytes.
  Future<void> enqueueUpload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    required String localTarget,
    ConflictPolicy conflict = ConflictPolicy.fail,
    int? totalBytes,
  });

  /// Re-queues a stalled upload with the policy the user chose.
  Future<void> resolveConflict(String id, ConflictPolicy conflict);

  /// Pauses one item.
  Future<void> pause(String id);

  /// Returns one item to the queue.
  Future<void> resume(String id);

  /// Retries a failed item.
  Future<void> retry(String id);

  /// Cancels one item and discards its partial file.
  Future<void> cancel(String id);

  /// Pauses everything running or waiting.
  Future<void> pauseAll();

  /// Resumes everything paused, and retries what failed.
  Future<void> resumeAll();

  /// Cancels everything unfinished.
  Future<void> cancelAll();

  /// Asks for a snapshot without changing anything.
  Future<void> refresh();

  /// Releases listeners. Does not stop the queue.
  Future<void> dispose();
}

/// Commands a queue in this isolate, by calling it.
final class LocalTransferController implements TransferController {
  /// Creates a controller over [queue].
  new({required this.queue}) {
    _subscription = queue.snapshots.listen(_publish);
  }

  /// The queue being commanded.
  final TransferQueue queue;

  final StreamController<TransferEvent> _events =
      StreamController<TransferEvent>.broadcast();
  late final StreamSubscription<QueueSnapshot> _subscription;
  var _revision = 0;
  TransferEvent? _latest;

  @override
  String get describe => 'local';

  @override
  Stream<TransferEvent> get events => _events.stream;

  @override
  TransferEvent? get latest => _latest;

  void _publish(QueueSnapshot snapshot) {
    final event = TransferEvent(snapshot: snapshot, revision: ++_revision);
    _latest = event;
    if (!_events.isClosed) _events.add(event);
  }

  @override
  Future<void> enqueueDownload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    int? totalBytes,
    DateTime? remoteModified,
  }) async {
    await queue.enqueueDownload(
      serverId: serverId,
      share: share,
      remotePath: remotePath,
      fileName: fileName,
      totalBytes: totalBytes,
      remoteModified: remoteModified,
    );
  }

  @override
  Future<void> enqueueUpload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    required String localTarget,
    ConflictPolicy conflict = ConflictPolicy.fail,
    int? totalBytes,
  }) async {
    await queue.enqueueUpload(
      serverId: serverId,
      share: share,
      remotePath: remotePath,
      fileName: fileName,
      localTarget: localTarget,
      conflict: conflict,
      totalBytes: totalBytes,
    );
  }

  @override
  Future<void> resolveConflict(String id, ConflictPolicy conflict) async {
    await queue.resolveConflict(id, conflict);
  }

  @override
  Future<void> pause(String id) => queue.pause(id);

  @override
  Future<void> resume(String id) => queue.resume(id);

  @override
  Future<void> retry(String id) => queue.retry(id);

  @override
  Future<void> cancel(String id) => queue.cancel(id);

  @override
  Future<void> pauseAll() => queue.pauseAll();

  @override
  Future<void> resumeAll() => queue.resumeAll();

  @override
  Future<void> cancelAll() => queue.cancelAll();

  @override
  Future<void> refresh() async {
    // The local queue's snapshots already describe the current state, and a
    // listener that attached late has `latest`. Re-publishing the last
    // snapshot under a new revision makes the UI re-read the database, which
    // is what a refresh is for when the two have drifted.
    final last = _latest;
    if (last != null) _publish(last.snapshot);
  }

  @override
  Future<void> dispose() async {
    await _subscription.cancel();
    await _events.close();
  }
}

/// Commands a queue running inside the foreground service.
///
/// Sends [TransferCommand]s down the service's data channel and turns the
/// [TransferEvent]s that come back into a stream. Holds no queue of its own:
/// two queues over one database would both pump and run the same item twice.
final class ServiceTransferController implements TransferController {
  /// Creates a controller talking to the running service.
  new({
    this.send = FlutterForegroundTask.sendDataToTask,
    void Function(void Function(Object)) addListener =
        FlutterForegroundTask.addTaskDataCallback,
    this.removeListener = FlutterForegroundTask.removeTaskDataCallback,
  }) {
    addListener(_onData);
  }

  /// How a command reaches the service's data channel.
  final void Function(Object) send;

  /// How a listener is taken off the service's data channel.
  ///
  /// Held rather than called at construction time because [dispose] needs it,
  /// and injected for the same reason [new] injects the other two: there is no
  /// service on a test host.
  final void Function(void Function(Object)) removeListener;
  final StreamController<TransferEvent> _events =
      StreamController<TransferEvent>.broadcast();
  TransferEvent? _latest;

  static final _log = Logger('transfers.controller.service');

  @override
  String get describe => 'service';

  @override
  Stream<TransferEvent> get events => _events.stream;

  @override
  TransferEvent? get latest => _latest;

  void _onData(Object data) {
    final event = TransferEvent.fromWire(data);
    // Not every message on this channel is ours, and one that is not is not
    // an error -- so it is dropped rather than logged at a level anybody
    // reads.
    if (event == null) return;
    // Out-of-order delivery would show progress going backwards. The channel
    // is ordered today; this costs one comparison and does not rely on that.
    final previous = _latest;
    if (previous != null && event.revision < previous.revision) return;
    _latest = event;
    if (!_events.isClosed) _events.add(event);
  }

  void _dispatch(TransferCommand command) {
    try {
      send(command.toWire());
    } on Object catch (e) {
      // The service can stop between the UI deciding to send and the send
      // happening -- the 6 h dataSync budget, or the platform reclaiming it.
      // The command is lost; the queue's state in the database is not, and
      // the user's next tap starts the service again.
      _log.warning('a transfer command did not reach the service: $e');
    }
  }

  @override
  Future<void> enqueueDownload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    int? totalBytes,
    DateTime? remoteModified,
  }) async => _dispatch(
    TransferCommand(
      kind: TransferCommandKind.enqueueDownload,
      serverId: serverId,
      share: share,
      remotePath: remotePath,
      fileName: fileName,
      totalBytes: totalBytes,
      remoteModifiedMillis: remoteModified?.toUtc().millisecondsSinceEpoch,
    ),
  );

  @override
  Future<void> enqueueUpload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    required String localTarget,
    ConflictPolicy conflict = ConflictPolicy.fail,
    int? totalBytes,
  }) async => _dispatch(
    TransferCommand(
      kind: TransferCommandKind.enqueueUpload,
      serverId: serverId,
      share: share,
      remotePath: remotePath,
      fileName: fileName,
      localTarget: localTarget,
      conflict: conflict,
      totalBytes: totalBytes,
    ),
  );

  @override
  Future<void> resolveConflict(String id, ConflictPolicy conflict) async =>
      _dispatch(
        TransferCommand(
          kind: TransferCommandKind.resolveConflict,
          id: id,
          conflict: conflict,
        ),
      );

  @override
  Future<void> pause(String id) async =>
      _dispatch(TransferCommand(kind: TransferCommandKind.pause, id: id));

  @override
  Future<void> resume(String id) async =>
      _dispatch(TransferCommand(kind: TransferCommandKind.resume, id: id));

  @override
  Future<void> retry(String id) => resume(id);

  @override
  Future<void> cancel(String id) async =>
      _dispatch(TransferCommand(kind: TransferCommandKind.cancel, id: id));

  @override
  Future<void> pauseAll() async =>
      _dispatch(const TransferCommand(kind: TransferCommandKind.pauseAll));

  @override
  Future<void> resumeAll() async =>
      _dispatch(const TransferCommand(kind: TransferCommandKind.resumeAll));

  @override
  Future<void> cancelAll() async =>
      _dispatch(const TransferCommand(kind: TransferCommandKind.cancelAll));

  @override
  Future<void> refresh() async =>
      _dispatch(const TransferCommand(kind: TransferCommandKind.refresh));

  @override
  Future<void> dispose() async {
    removeListener(_onData);
    await _events.close();
  }
}

/// The UI's view of a queue running inside a user-initiated data transfer job.
///
/// The job's isolate is hosted by a `JobService` and has no channel back to
/// the UI -- `flutter_foreground_task`'s data channel belongs to the plugin's
/// own service, and a job gets none of it. ADR 0024 concluded from that: "No
/// `sendDataToMain` equivalent, and none needed. The UI reads the database,
/// which is the durable record either way."
///
/// The first half is true and the second half is not, and a device showed
/// which. The UI *does* read the database, but `transferList` only re-reads it
/// when a [TransferEvent] revision ticks, because drift re-runs a stream query
/// for writes made through its own connection and the job writes through
/// another. With no controller ticking a revision, a 19 MiB download ran to
/// completion in the job's isolate while the transfers list sat on "Queued"
/// and never moved.
///
/// So this exists: commands go to the local queue, which writes the database
/// the job reads, and progress comes back by *polling* that same database.
/// Polling, which the comment on `transferList` rightly calls the worse option
/// in general, is the only one available across an isolate boundary with no
/// channel over it -- and it stops as soon as the queue drains, so it costs
/// nothing when nothing is happening.
final class JobTransferController implements TransferController {
  /// Creates a controller over [commands] and [repository].
  new({
    required this.commands,
    required this.repository,
    required this.isJobRunning,
    this.interval = const Duration(milliseconds: 750),
  }) {
    // Watching from the moment it exists. This is only ever installed because
    // a start reported a job, so there is already work to watch -- and a
    // controller that waited to be commanded before it looked would publish
    // nothing at all for a download that was enqueued before it was built,
    // which is every download.
    _ensurePolling();
  }

  /// Where a command goes: the local queue, which owns the database write.
  final TransferController commands;

  /// The queue as stored, which is the only thing both isolates can see.
  final TransferRepository repository;

  /// Whether the job is still around, asked when the queue looks finished.
  ///
  /// A drained queue is not on its own a reason to stop polling: the job may
  /// be between items, or about to pick up something just enqueued. Polling
  /// stops only when the queue is empty *and* the job has gone.
  final Future<bool> Function() isJobRunning;

  /// How often the database is re-read while work is in flight.
  ///
  /// Fast enough that a progress bar moves rather than jumps, slow enough that
  /// it is not a busy loop. The rate shown is smoothed over two seconds
  /// regardless, so a finer interval would not make the numbers better.
  final Duration interval;

  final StreamController<TransferEvent> _events =
      StreamController<TransferEvent>.broadcast();
  final Map<String, TransferRateTracker> _rates = {};
  Timer? _timer;
  var _revision = 0;
  var _polling = false;
  TransferEvent? _latest;

  static final _log = Logger('transfers.controller.job');

  @override
  String get describe => 'job';

  @override
  Stream<TransferEvent> get events => _events.stream;

  @override
  TransferEvent? get latest => _latest;

  /// Begins polling, if it is not already running.
  ///
  /// Called after every command as well as on creation, because a command is
  /// the one moment the UI knows something is about to change.
  void _ensurePolling() {
    if (_events.isClosed) return;
    _timer ??= Timer.periodic(interval, (_) => _poll());
    unawaited(_poll());
  }

  Future<void> _poll() async {
    if (_polling || _events.isClosed) return;
    _polling = true;
    try {
      final items = await repository.loadAll();
      if (_events.isClosed) return;
      final snapshot = _snapshotOf(items);
      _publish(snapshot);
      if (snapshot.isEmpty && !await isJobRunning()) {
        _stopPolling();
      }
    } on Object catch (e) {
      // A read that fails is not worth failing the UI over: the next tick
      // tries again, and the list still has whatever it last showed.
      _log.fine('could not read the queue: $e');
    } finally {
      _polling = false;
    }
  }

  void _stopPolling() {
    _timer?.cancel();
    _timer = null;
    _rates.clear();
  }

  void _publish(QueueSnapshot snapshot) {
    final event = TransferEvent(snapshot: snapshot, revision: ++_revision);
    _latest = event;
    if (!_events.isClosed) _events.add(event);
  }

  /// Rebuilds a [QueueSnapshot] from stored rows.
  ///
  /// The rates are measured here rather than read, because a rate is a
  /// difference over time and the database stores only totals. One tracker per
  /// item, fed the running total each poll, which is the same smoothing the
  /// worker applies on the other side.
  QueueSnapshot _snapshotOf(List<TransferItem> items) {
    final running = <RunningTransfer>[];
    var queued = 0;
    var waiting = 0;
    var paused = 0;
    var failed = 0;
    var bytesDone = 0;
    var bytesTotal = 0;
    var combined = 0.0;

    for (final item in items) {
      switch (item.state) {
        case TransferState.running:
          final tracker = _rates.putIfAbsent(item.id, TransferRateTracker.new)
            ..sample(item.bytesDone);
          final rate = tracker.rateFor(item.bytesRemaining);
          combined += rate.bytesPerSecond;
          running.add(RunningTransfer(item: item, rate: rate));
        case TransferState.queued:
          queued++;
        case TransferState.waitingForNetwork:
          waiting++;
        case TransferState.paused:
          paused++;
        case TransferState.failed:
          failed++;
        case TransferState.completed:
        case TransferState.cancelled:
          continue;
      }
      bytesDone += item.bytesDone;
      if (item.totalBytes != null) bytesTotal += item.totalBytes!;
    }

    // Trackers for items that are no longer running would otherwise keep a
    // stale average alive across a pause and resume.
    _rates.removeWhere((id, _) => !running.any((r) => r.item.id == id));

    return QueueSnapshot(
      running: running,
      queued: queued,
      waitingForNetwork: waiting,
      paused: paused,
      failed: failed,
      bytesDone: bytesDone,
      bytesTotal: bytesTotal,
      combinedRate: combined,
    );
  }

  Future<void> _afterCommand(Future<void> Function() command) async {
    await command();
    _ensurePolling();
  }

  @override
  Future<void> enqueueDownload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    int? totalBytes,
    DateTime? remoteModified,
  }) => _afterCommand(
    () => commands.enqueueDownload(
      serverId: serverId,
      share: share,
      remotePath: remotePath,
      fileName: fileName,
      totalBytes: totalBytes,
      remoteModified: remoteModified,
    ),
  );

  @override
  Future<void> enqueueUpload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    required String localTarget,
    ConflictPolicy conflict = ConflictPolicy.fail,
    int? totalBytes,
  }) => _afterCommand(
    () => commands.enqueueUpload(
      serverId: serverId,
      share: share,
      remotePath: remotePath,
      fileName: fileName,
      localTarget: localTarget,
      conflict: conflict,
      totalBytes: totalBytes,
    ),
  );

  @override
  Future<void> resolveConflict(String id, ConflictPolicy conflict) =>
      _afterCommand(() => commands.resolveConflict(id, conflict));

  @override
  Future<void> pause(String id) => _afterCommand(() => commands.pause(id));

  @override
  Future<void> resume(String id) => _afterCommand(() => commands.resume(id));

  @override
  Future<void> retry(String id) => _afterCommand(() => commands.retry(id));

  @override
  Future<void> cancel(String id) => _afterCommand(() => commands.cancel(id));

  @override
  Future<void> pauseAll() => _afterCommand(commands.pauseAll);

  @override
  Future<void> resumeAll() => _afterCommand(commands.resumeAll);

  @override
  Future<void> cancelAll() => _afterCommand(commands.cancelAll);

  @override
  Future<void> refresh() async {
    // Resumes the watch as well as reading once. A refresh is what the UI
    // sends when it has reason to think the stored queue changed under it --
    // `StartDownload` sends one after enqueuing -- so it is exactly the wrong
    // moment to do a single read and go quiet again.
    _ensurePolling();
  }

  @override
  Future<void> dispose() async {
    _stopPolling();
    await _events.close();
  }
}

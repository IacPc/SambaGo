/// The one surface the UI uses to command the transfer queue.
library;

import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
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

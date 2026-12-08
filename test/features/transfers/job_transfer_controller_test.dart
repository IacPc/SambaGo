// How the UI sees a queue that is running in a job's isolate.
//
// There is no channel to that isolate: its engine is hosted by a `JobService`
// and `flutter_foreground_task`'s data channel belongs to the plugin's own
// service. ADR 0024 concluded that none was needed because "the UI reads the
// database" -- but the UI only *re-reads* it when a revision ticks, since
// drift re-runs a stream query for writes through its own connection and the
// job writes through another. Nothing ticked, so a 19 MiB download finished in
// the job while the transfers list sat on "Queued".
//
// This controller is the answer: commands go to the local queue, which owns
// the database write, and progress comes back by polling that same database.
// What is worth testing is that it polls at all, that it stops when there is
// nothing left to watch, and that a command always restarts it.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/application/transfer_controller.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/smb_repository.dart';

void main() {
  late _FakeRepository repository;
  late _RecordingCommands commands;
  late bool jobRunning;

  setUp(() {
    repository = _FakeRepository();
    commands = _RecordingCommands();
    jobRunning = true;
  });

  JobTransferController controllerUnder({
    Duration interval = const Duration(milliseconds: 10),
  }) {
    final controller = JobTransferController(
      commands: commands,
      repository: repository,
      isJobRunning: () async => jobRunning,
      interval: interval,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  TransferItem item({
    String id = 'a',
    TransferState state = TransferState.running,
    int bytesDone = 0,
    int? totalBytes = 1000,
  }) => TransferItem(
    id: id,
    direction: TransferDirection.download,
    serverId: 's1',
    share: 'media',
    remotePath: 'film.mkv',
    fileName: 'film.mkv',
    createdAt: DateTime(2026),
    state: state,
    bytesDone: bytesDone,
    totalBytes: totalBytes,
  );

  group('polling the database', () {
    test('publishes a snapshot built from the stored rows', () async {
      repository.items = [
        item(bytesDone: 400),
        item(id: 'b', state: TransferState.queued),
        item(id: 'c', state: TransferState.paused),
        item(id: 'd', state: TransferState.failed),
        item(id: 'e', state: TransferState.waitingForNetwork),
        // Finished items are history, not queue.
        item(id: 'f', state: TransferState.completed),
      ];
      final controller = controllerUnder();

      final event = await controller.events.first;

      expect(event.snapshot.running.single.item.id, 'a');
      expect(event.snapshot.queued, 1);
      expect(event.snapshot.paused, 1);
      expect(event.snapshot.failed, 1);
      expect(event.snapshot.waitingForNetwork, 1);
    });

    test('ticks the revision, which is what makes the UI re-read', () async {
      // The list rebuilds on a changed revision and on nothing else. A
      // snapshot with a stale revision would be read and discarded.
      repository.items = [item(bytesDone: 1)];
      final controller = controllerUnder();

      final events = await controller.events.take(3).toList();

      expect(events.map((e) => e.revision).toList(), [
        1,
        2,
        3,
      ], reason: 'each poll is a new revision');
    });

    test('measures a rate the database does not store', () async {
      // The rows hold totals; a rate is a difference over time, so it can only
      // be measured here. One tracker per item, fed the running total.
      repository.items = [item()];
      final controller = controllerUnder();

      await controller.events.first;
      repository.items = [item(bytesDone: 500_000)];
      final later = await controller.events
          .firstWhere((e) => e.snapshot.combinedRate > 0)
          .timeout(const Duration(seconds: 5));

      expect(later.snapshot.combinedRate, greaterThan(0));
    });
  });

  group('when there is nothing left to watch', () {
    test('an empty queue and a finished job stops the polling', () async {
      repository.items = [];
      jobRunning = false;
      final controller = controllerUnder();

      await controller.events.first;
      final reads = repository.reads;
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(
        repository.reads,
        reads,
        reason: 'polling a queue nobody is working on is pure waste',
      );
    });

    test('but an empty queue with the job still up keeps watching', () async {
      // The job may be between items, or about to pick up something just
      // enqueued. An empty read is not proof that it has finished.
      repository.items = [];
      jobRunning = true;
      final controller = controllerUnder();

      await controller.events.first;
      final reads = repository.reads;
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(repository.reads, greaterThan(reads));
    });

    test('and a command starts it watching again', () async {
      repository.items = [];
      jobRunning = false;
      final controller = controllerUnder();
      await controller.events.first;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final reads = repository.reads;

      // The one moment the UI knows something is about to change.
      await controller.enqueueDownload(
        serverId: 's1',
        share: 'media',
        remotePath: 'film.mkv',
        fileName: 'film.mkv',
      );

      expect(repository.reads, greaterThan(reads));
    });
  });

  group('commands', () {
    test('go to the local queue, which owns the database write', () async {
      final controller = controllerUnder();

      await controller.enqueueDownload(
        serverId: 's1',
        share: 'media',
        remotePath: 'film.mkv',
        fileName: 'film.mkv',
      );
      await controller.pause('a');
      await controller.cancelAll();

      expect(commands.log, ['enqueueDownload', 'pause:a', 'cancelAll']);
    });
  });

  test('a read that fails does not take the UI down with it', () async {
    // The next tick tries again, and the list keeps whatever it last showed.
    repository.failNext = true;
    final controller = controllerUnder();

    final event = await controller.events.first.timeout(
      const Duration(seconds: 5),
    );

    expect(event.snapshot, isNotNull);
  });
}

/// A repository whose rows a test chooses, counting how often it is read.
class _FakeRepository implements TransferRepository {
  List<TransferItem> items = [];
  int reads = 0;
  bool failNext = false;

  @override
  Future<List<TransferItem>> loadAll() async {
    reads++;
    if (failNext) {
      failNext = false;
      throw StateError('the database went away');
    }
    return items;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} is not used here');
}

/// The local controller, recording what it was asked for.
class _RecordingCommands implements TransferController {
  final log = <String>[];

  @override
  String get describe => 'local';

  @override
  Future<void> enqueueDownload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    int? totalBytes,
    DateTime? remoteModified,
  }) async => log.add('enqueueDownload');

  @override
  Future<void> enqueueUpload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    required String localTarget,
    ConflictPolicy conflict = ConflictPolicy.fail,
    int? totalBytes,
  }) async => log.add('enqueueUpload');

  @override
  Future<void> pause(String id) async => log.add('pause:$id');

  @override
  Future<void> cancelAll() async => log.add('cancelAll');

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} is not used here');
}

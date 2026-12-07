// The providers the transfer UI reads. The one with real logic in it is
// `transferList`: the UI and the foreground service hold separate database
// connections, and drift only re-runs a stream query for writes made through
// its own instance, so a service's progress reaches the screen only because
// the event revision makes it re-read.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/smb_failure.dart';

/// A repository whose stream a test controls, and whose reads it can count.
///
/// Stands in for the drift-backed one specifically to separate the two paths
/// the real provider combines: a stream that fires for local writes, and a
/// re-read triggered by the service's revision.
class CountingRepository implements TransferRepository {
  /// The stream `watchAll` hands out, so a test can decide when it fires.
  final StreamController<List<TransferItem>> stream =
      StreamController<List<TransferItem>>.broadcast();

  /// What `loadAll` returns.
  List<TransferItem> rows = <TransferItem>[];

  /// How many times the provider re-read rather than relying on the stream.
  int loadAllCalls = 0;

  @override
  Stream<List<TransferItem>> watchAll() => stream.stream;

  @override
  Stream<List<TransferItem>> watchActive() => stream.stream;

  @override
  Future<List<TransferItem>> loadAll() async {
    loadAllCalls++;
    return rows;
  }

  @override
  Future<TransferItem?> load(String id) async =>
      rows.where((r) => r.id == id).firstOrNull;

  @override
  Future<TransferItem> enqueue(TransferItem item) async {
    rows = [...rows, item];
    return item;
  }

  @override
  Future<void> save(TransferItem item) async {}

  @override
  Future<void> recordProgress(String id, int bytesDone) async {}

  @override
  Future<TransferItem?> transition(
    String id,
    TransferState state, {
    SmbFailure? failure,
  }) async => null;

  @override
  Future<void> remove(String id) async {}

  @override
  Future<int> clearFinished() async => 0;

  @override
  Future<int> recoverInterrupted() async => 0;

  @override
  Future<int> nextQueuePosition() async => 0;

  @override
  String newId() => 'id-${rows.length}';
}

TransferItem anItem({String id = 't1', String fileName = 'film.mkv'}) =>
    TransferItem(
      id: id,
      direction: TransferDirection.download,
      serverId: 'p1',
      share: 'media',
      remotePath: 'films/$fileName',
      fileName: fileName,
      createdAt: DateTime.utc(2026),
    );

void main() {
  late CountingRepository repository;
  late StreamController<TransferEvent> events;

  setUp(() {
    repository = CountingRepository();
    events = StreamController<TransferEvent>.broadcast();
  });

  tearDown(() async {
    await events.close();
    await repository.stream.close();
  });

  ProviderContainer containerWith() {
    final container = ProviderContainer(
      overrides: [
        transferRepositoryProvider.overrideWithValue(repository),
        transferEventsProvider.overrideWith((ref) => events.stream),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('the list follows the repository stream', () async {
    final container = containerWith();
    final sub = container.listen(transferListProvider, (_, _) {});
    addTearDown(sub.close);

    repository.stream.add([anItem()]);
    await pumpEventQueue();

    expect(container.read(transferListProvider).value, hasLength(1));
  });

  test('a new revision makes the list re-read the database', () async {
    final container = containerWith();
    final sub = container.listen(transferListProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    final before = repository.loadAllCalls;

    // This is the service's write arriving. The repository's own stream does
    // not fire for it -- that connection is in another isolate -- so without
    // the re-read the screen would never see it.
    repository.rows = [anItem(), anItem(id: 't2', fileName: 'other.mkv')];
    events.add(
      const TransferEvent(revision: 1, snapshot: QueueSnapshot.idle),
    );
    await pumpEventQueue();

    expect(repository.loadAllCalls, greaterThan(before));
    expect(container.read(transferListProvider).value, hasLength(2));
  });

  test('the snapshot is idle until an event says otherwise', () async {
    final container = containerWith();

    // The app-bar indicator reads this, and must draw nothing rather than an
    // empty ring before the first transfer.
    expect(container.read(queueSnapshotProvider).isEmpty, isTrue);
  });

  test('the snapshot follows the latest event', () async {
    final container = containerWith();
    final sub = container.listen(queueSnapshotProvider, (_, _) {});
    addTearDown(sub.close);

    events.add(
      const TransferEvent(
        revision: 1,
        snapshot: QueueSnapshot(
          running: [],
          queued: 2,
          waitingForNetwork: 0,
          paused: 1,
          failed: 0,
          bytesDone: 10,
          bytesTotal: 100,
          combinedRate: 0,
        ),
      ),
    );
    await pumpEventQueue();

    final snapshot = container.read(queueSnapshotProvider);
    expect(snapshot.activeCount, 3);
    expect(snapshot.fraction, 0.1);
  });
}

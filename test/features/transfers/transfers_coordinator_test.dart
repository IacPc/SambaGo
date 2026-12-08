// Where the queue runs, and what the UI talks to as a result. The cases that
// matter are the degraded ones: a refused foreground service, a refused
// notification, and three taps arriving before the first start finishes.
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_controller.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/platform_stubs.dart';

const _text = TransferNotificationText(
  channelName: 'File transfers',
  channelDescription: 'Progress',
  idle: 'Nothing running',
  downloading: _downloading,
  waitingForNetwork: 'Waiting for a network',
  paused: 'Paused',
  permissionDenied: 'Notifications are hidden',
);

String _downloading(int count, int? percent) => 'Downloading $count';

/// A host whose answer a test chooses, standing in for a real service.
class FakeHost implements BackgroundHost {
  new({
    this.name = 'foreground-service',
    this.notificationsAllowed = true,
    this.placement = BackgroundHostPlacement.foregroundService,
  });

  String name;
  bool notificationsAllowed;
  Failure? failure;
  int startCalls = 0;
  bool running = false;

  /// Held open so a test can have several starts overlap.
  Completer<void>? gate;

  @override
  String get describe => name;

  /// Where this fake claims the queue ended up.
  ///
  /// A field rather than derived from [name], because the coordinator no
  /// longer reads the name -- it asks. That is the point of the change: the
  /// two could disagree, and when the job chain made `describe` stop saying
  /// 'foreground-service' the coordinator believed the name over the truth.
  @override
  BackgroundHostPlacement placement;

  @override
  Future<bool> get isRunning async => running;

  @override
  Future<Result<BackgroundHostStart>> start(
    TransferNotificationText text,
  ) async {
    startCalls++;
    await gate?.future;
    if (failure case final f?) return Err(f);
    running = true;
    return Ok(
      BackgroundHostStart(
        started: true,
        notificationsAllowed: notificationsAllowed,
      ),
    );
  }

  @override
  Future<void> stop() async => running = false;

  @override
  Future<void> publishProgress(QueueSnapshot snapshot) async {}
}

class _NoSessions implements TransferSessions {
  @override
  Future<Result<SmbRepository>> sessionFor(
    String serverId,
    String share,
  ) async => const Err(MissingTransferServerFailure());

  @override
  Future<void> closeAll() async {}
}

class _AlwaysOnline implements Connectivity {
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => const [
    ConnectivityResult.wifi,
  ];
}

class _NowhereDestination implements DownloadDestination {
  @override
  String get describe => 'nowhere';

  @override
  Future<Result<PublishedFile>> publish({
    required File partFile,
    required String fileName,
  }) async => const Err(StorageFailure(message: 'no'));

  @override
  Future<String> uniqueName(String fileName) async => fileName;
}

void main() {
  late AppDatabase db;
  late Directory parts;
  late TransferRuntime runtime;

  setUp(() async {
    db = AppDatabase.memory();
    parts = await Directory.systemTemp.createTemp('coordinator_test');
    runtime = TransferRuntime(
      queue: TransferQueue(
        repository: DriftTransferRepository(database: db),
        sessions: _NoSessions(),
        partDirectory: parts,
        uploadSource: stubUploadSource(parts),
        destination: _NowhereDestination.new,
        connectivity: _AlwaysOnline(),
      ),
      repository: DriftTransferRepository(database: db),
      database: null,
    );
  });

  tearDown(() async {
    await db.close();
    if (parts.existsSync()) await parts.delete(recursive: true);
  });

  TransfersCoordinator coordinatorWith({
    required FakeHost host,
    TransferController? service,
    TransferController? job,
  }) {
    final coordinator = TransfersCoordinator(
      runtime: runtime,
      host: host,
      isAndroid: true,
      serviceController: service == null ? null : () => service,
      jobController: job == null ? null : () => job,
    );
    addTearDown(coordinator.dispose);
    return coordinator;
  }

  group('the controller follows where the queue actually went', () {
    // This used to be decided by `_host.describe == 'foreground-service'`.
    // The job chain put a link in front of the service and made that string
    // comparison permanently false, so every start installed the local
    // controller: `inService` was always wrong, and the transfers list sat on
    // "Queued" while a job did the work in another isolate. The coordinator
    // asks the host now, and these three cases are the whole question.
    test('a job gets the job controller, not the local one', () async {
      final job = _SpyController('job');
      final coordinator = coordinatorWith(
        host: FakeHost(
          name: 'user-initiated-job',
          placement: BackgroundHostPlacement.userInitiatedJob,
        ),
        job: job,
      );

      final ready = await coordinator.ensureRunning(_text);

      expect(coordinator.controller, same(job));
      // Not the foreground service: a job is not one, and the UI must not go
      // looking for the plugin's data channel on its behalf.
      expect((ready as Ok<TransfersReady>).value.inService, isFalse);
    });

    test('a service gets the service controller', () async {
      final service = _SpyController('service');
      final coordinator = coordinatorWith(host: FakeHost(), service: service);

      final ready = await coordinator.ensureRunning(_text);

      expect(coordinator.controller, same(service));
      expect((ready as Ok<TransfersReady>).value.inService, isTrue);
    });

    test('this isolate keeps the local controller', () async {
      final coordinator = coordinatorWith(
        host: FakeHost(
          name: 'in-process',
          placement: BackgroundHostPlacement.thisIsolate,
        ),
      );

      await coordinator.ensureRunning(_text);

      expect(coordinator.controller, isA<LocalTransferController>());
    });

    test('and a name that disagrees with the placement is ignored', () async {
      // The exact shape of the bug: a host still calling itself one thing
      // while running somewhere else. The name is prose for a log; only the
      // placement decides anything.
      final job = _SpyController('job');
      final coordinator = coordinatorWith(
        // [FakeHost]'s default name is 'foreground-service' -- the very string
        // the old code compared against -- so leaving it alone is what makes
        // the name and the placement disagree here.
        host: FakeHost(placement: BackgroundHostPlacement.userInitiatedJob),
        job: job,
      );

      await coordinator.ensureRunning(_text);

      expect(coordinator.controller, same(job));
    });
  });

  test('the durable controller is the local one, always', () async {
    // What `StartDownload` enqueues through, before any host exists. It has to
    // be the one that writes this isolate's database, whatever is running.
    final coordinator = coordinatorWith(
      host: FakeHost(placement: BackgroundHostPlacement.userInitiatedJob),
      job: _SpyController('job'),
    );

    await coordinator.ensureRunning(_text);

    expect(coordinator.durable, isA<LocalTransferController>());
  });

  test('a started service takes charge of the queue', () async {
    final service = ServiceTransferController(
      send: (_) {},
      addListener: (_) {},
      removeListener: (_) {},
    );
    final coordinator = coordinatorWith(host: FakeHost(), service: service);

    final ready = await coordinator.ensureRunning(_text);

    expect(ready, isA<Ok<TransfersReady>>());
    expect((ready as Ok<TransfersReady>).value.inService, isTrue);
    // The point of the swap: a command must go to the isolate that holds the
    // queue, not to the dormant local one.
    expect(coordinator.controller, same(service));
  });

  test(
    'a refused service leaves the queue local rather than failing',
    () async {
      // Section 6.2's degradation: the user asked for a download, and running
      // it only while the app is open beats not running it.
      final coordinator = coordinatorWith(
        host: FakeHost(
          name: 'foreground-service (fallback)',
          placement: BackgroundHostPlacement.thisIsolate,
        ),
      );

      final ready = await coordinator.ensureRunning(_text);

      expect((ready as Ok<TransfersReady>).value.inService, isFalse);
      expect(coordinator.controller, isA<LocalTransferController>());
    },
  );

  test(
    'a refused notification is reported, not treated as a failure',
    () async {
      final coordinator = coordinatorWith(
        host: FakeHost(notificationsAllowed: false),
      );

      final ready = await coordinator.ensureRunning(_text);

      expect(ready, isA<Ok<TransfersReady>>());
      expect((ready as Ok<TransfersReady>).value.notificationsAllowed, isFalse);
    },
  );

  test('a host that cannot start at all returns its failure', () async {
    final coordinator = coordinatorWith(
      host: FakeHost()
        ..failure = const StorageFailure(message: 'no service here'),
    );

    final ready = await coordinator.ensureRunning(_text);

    expect(ready, isA<Err<TransfersReady>>());
  });

  test('three taps in a row start one service', () async {
    final host = FakeHost()..gate = Completer<void>();
    final coordinator = coordinatorWith(host: host);

    final all = [
      coordinator.ensureRunning(_text),
      coordinator.ensureRunning(_text),
      coordinator.ensureRunning(_text),
    ];
    host.gate!.complete();
    await Future.wait(all);

    // A user selecting three files must not start three foreground services.
    expect(host.startCalls, 1);
  });

  test('a later tap can try again after a refusal', () async {
    final host = FakeHost()..failure = const StorageFailure(message: 'not now');
    final coordinator = coordinatorWith(host: host);

    expect(await coordinator.ensureRunning(_text), isA<Err<TransfersReady>>());
    host.failure = null;
    expect(await coordinator.ensureRunning(_text), isA<Ok<TransfersReady>>());

    // The in-flight future is shared, not the result: a refusal must not be
    // cached forever.
    expect(host.startCalls, 2);
  });

  test('events from the controller in charge reach the UI', () async {
    final listeners = <void Function(Object)>[];
    final service = ServiceTransferController(
      send: (_) {},
      addListener: listeners.add,
      removeListener: listeners.remove,
    );
    final coordinator = coordinatorWith(host: FakeHost(), service: service);
    await coordinator.ensureRunning(_text);

    final seen = <int>[];
    final sub = coordinator.events.listen((e) => seen.add(e.revision));
    addTearDown(sub.cancel);

    for (final listener in listeners.toList()) {
      listener(
        const TransferEvent(revision: 5, snapshot: QueueSnapshot.idle).toWire(),
      );
    }
    await pumpEventQueue();

    expect(seen, [5]);
    expect(coordinator.latest!.revision, 5);
  });
}

/// A controller that only has to be recognisable.
class _SpyController implements TransferController {
  new(this.describe);

  @override
  final String describe;

  final _events = StreamController<TransferEvent>.broadcast();

  @override
  Stream<TransferEvent> get events => _events.stream;

  @override
  TransferEvent? get latest => null;

  @override
  Future<void> dispose() => _events.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

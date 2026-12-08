// Section 6.2's stretch: user-initiated data transfer jobs, which are exempt
// from the 6 h / 24 h cap a `dataSync` foreground service carries.
//
// The part worth being careful about is the degradation chain, not the job.
// The chain is job -> foreground service -> in-process, and every link exists
// because some real device has only that link: below API 34 there is no job,
// a job can be refused for five distinct reasons, and a debug build has no
// callback handle to give it. A bug anywhere in the chain means a user who
// asked for a download gets nothing -- and on the devices that *do* have a
// job, which are the newest ones, so it would look like it worked everywhere
// it was tested.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/transfer_job_host.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/platform/transfer_job.g.dart';
import 'package:samba_go/smb/smb_failure.dart';

/// A gate the test drives.
class FakeGate implements TransferJobGate {
  new({this.supported = true, this.refusal = TransferJobRefusal.none});

  bool supported;
  TransferJobRefusal refusal;
  bool scheduled = false;

  int scheduleCalls = 0;
  int cancelCalls = 0;
  final notifications = <(String, String)>[];
  TransferJobRequest? lastRequest;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<TransferJobRefusal> schedule(TransferJobRequest request) async {
    scheduleCalls++;
    lastRequest = request;
    if (refusal == TransferJobRefusal.none) scheduled = true;
    return refusal;
  }

  @override
  Future<bool> isScheduled() async => scheduled;

  @override
  Future<void> cancel() async {
    cancelCalls++;
    scheduled = false;
  }

  @override
  Future<void> updateNotification(String title, String text) async {
    notifications.add((title, text));
  }
}

/// A host standing in for the foreground service.
class FakeFallback implements BackgroundHost {
  int starts = 0;
  int stops = 0;
  final published = <QueueSnapshot>[];
  bool running = false;

  /// What `start` answers.
  Result<BackgroundHostStart> result = const Ok(
    BackgroundHostStart(started: true),
  );

  @override
  String get describe => 'fake-fallback';

  @override
  Future<bool> get isRunning async => running;

  @override
  Future<Result<BackgroundHostStart>> start(
    TransferNotificationText text,
  ) async {
    starts++;
    running = true;
    return result;
  }

  @override
  Future<void> stop() async {
    stops++;
    running = false;
  }

  @override
  Future<void> publishProgress(QueueSnapshot snapshot) async {
    published.add(snapshot);
  }
}

/// A snapshot with [running] transfers in flight.
QueueSnapshot snapshot({
  int running = 0,
  int bytesDone = 0,
  int bytesTotal = 0,
}) => QueueSnapshot(
  running: List.generate(
    running,
    (i) => RunningTransfer(
      item: TransferItem(
        id: 'r$i',
        direction: TransferDirection.download,
        serverId: 'p1',
        share: 'media',
        remotePath: 'a/r$i.mp4',
        fileName: 'r$i.mp4',
        createdAt: DateTime.utc(2026),
        state: TransferState.running,
      ),
      rate: TransferRate.unknown,
    ),
  ),
  queued: 0,
  waitingForNetwork: 0,
  paused: 0,
  failed: 0,
  bytesDone: bytesDone,
  bytesTotal: bytesTotal,
  combinedRate: 0,
);

void main() {
  late FakeGate gate;
  late FakeFallback fallback;

  setUp(() {
    gate = FakeGate();
    fallback = FakeFallback();
  });

  TransferNotificationText text() => TransferNotificationText(
    channelName: 'SambaGo',
    channelDescription: 'Transfers',
    idle: 'Ready',
    downloading: (count, percent) =>
        'Downloading $count file(s)${percent == null ? '' : ' - $percent%'}',
    waitingForNetwork: 'Waiting for the network',
    paused: 'Paused',
    permissionDenied: 'Notifications are blocked',
  );

  /// The host under test, told it is on Android.
  ///
  /// The test runner is Linux. Without this the host would take its
  /// "not Android, delegate" branch in every test and the job path -- the
  /// whole point of the class -- would never run.
  TransferJobHostAdapter host({
    int estimatedBytes = 0,
    bool isAndroid = true,
  }) => TransferJobHostAdapter(
    gate: gate,
    fallback: fallback,
    entryPoint: _entryPoint,
    estimatedBytes: estimatedBytes,
    isAndroid: isAndroid,
  );

  group('on a platform with no job at all', () {
    // Which is every device below API 34, and every iOS device. The chain has
    // to end somewhere useful rather than in a refusal.
    test('the fallback runs instead', () async {
      gate.supported = false;
      final subject = host();

      final started = await subject.start(text());

      expect(started, isA<Ok<BackgroundHostStart>>());
      expect(fallback.starts, 1);
      expect(gate.scheduleCalls, 0);
    });

    test('and says which host is really running', () async {
      // The diagnostics export carries this string (section 10.2), so "it was
      // using a job" versus "it was using the service" is answerable from a
      // user's report rather than a guess.
      gate.supported = false;
      final subject = host();

      await subject.start(text());

      expect(subject.describe, contains('fallback'));
      expect(subject.describe, contains('fake-fallback'));
    });

    test('a fallback that also fails is reported, not swallowed', () async {
      // The end of the chain. If even the in-process host cannot start there
      // is nothing left to try, and the caller has to know.
      gate.supported = false;
      fallback.result = Err(SmbFailure.of(SmbFailureKind.unknown));
      final subject = host();

      expect(await subject.start(text()), isA<Err<BackgroundHostStart>>());
    });
  });

  group('when the job is refused', () {
    // Five reasons, all ordinary. A refusal is not an error: the quota
    // exemption is generous but conditional, and the foreground service is
    // right there.
    for (final refusal in [
      TransferJobRefusal.tooOld,
      TransferJobRefusal.permissionMissing,
      TransferJobRefusal.notInForeground,
      TransferJobRefusal.schedulerRefused,
    ]) {
      test('${refusal.name} falls back rather than failing', () async {
        gate.refusal = refusal;
        final subject = host();

        final started = await subject.start(text());

        expect(started, isA<Ok<BackgroundHostStart>>());
        expect(fallback.starts, 1);
      });
    }

    test('and the job was genuinely attempted first', () async {
      // The ordering matters: asking the fallback first and the job second
      // would mean the exemption never applied on a device that has it.
      gate.refusal = TransferJobRefusal.schedulerRefused;
      final subject = host();

      await subject.start(text());

      expect(gate.scheduleCalls, 1);
    });
  });

  group('when the job is scheduled', () {
    test('the fallback is not started', () async {
      // Both at once would mean two isolates on the same queue and the same
      // database, which is the one outcome worse than neither.
      final subject = host();

      await subject.start(text());

      expect(gate.scheduleCalls, 1);
      expect(fallback.starts, 0);
      expect(subject.describe, 'user-initiated-job');
    });

    test('the request carries what the platform needs', () async {
      final subject = host(estimatedBytes: 4096);

      await subject.start(text());

      final request = gate.lastRequest!;
      // A real handle, so the job's engine has an entry point to run. Under
      // `flutter test` there is no AOT snapshot, so this is the one field the
      // test cannot assert a value for -- only that the path was taken.
      expect(request.notificationTitle, 'SambaGo');
      expect(request.notificationText, 'Ready');
      expect(request.estimatedBytes, 4096);
      expect(request.notificationIconName, isNotEmpty);
    });

    test('isRunning asks the platform, not a local flag', () async {
      // A job can be cancelled by the system. A cached boolean would keep
      // saying "running" and the UI would never offer to start it again.
      final subject = host();
      await subject.start(text());
      expect(await subject.isRunning, isTrue);

      gate.scheduled = false;

      expect(await subject.isRunning, isFalse);
    });

    test('stop cancels the job and does not touch the fallback', () async {
      final subject = host();
      await subject.start(text());

      await subject.stop();

      expect(gate.cancelCalls, 1);
      expect(fallback.stops, 0);
    });

    test('progress updates the mandatory notification', () async {
      // Mandatory is the word: Android requires a user-initiated job to show
      // one for its whole life, so this is part of the contract rather than
      // decoration.
      final subject = host();
      await subject.start(text());

      await subject.publishProgress(
        snapshot(running: 2, bytesDone: 50, bytesTotal: 100),
      );

      expect(gate.notifications, hasLength(1));
      expect(gate.notifications.single.$1, 'SambaGo');
      expect(gate.notifications.single.$2, contains('2'));
    });

    test('and progress before a start is dropped, not crashed', () async {
      // `publishProgress` can arrive from the queue's stream before the host
      // has been started, and there is no notification to update yet.
      final subject = host();

      await subject.publishProgress(snapshot(running: 1, bytesTotal: 1));

      expect(gate.notifications, isEmpty);
    });
  });

  group('after falling back', () {
    test('stop stops the fallback, not the job', () async {
      gate.supported = false;
      final subject = host();
      await subject.start(text());

      await subject.stop();

      expect(fallback.stops, 1);
      expect(gate.cancelCalls, 0);
    });

    test('progress goes to the fallback', () async {
      gate.supported = false;
      final subject = host();
      await subject.start(text());

      await subject.publishProgress(snapshot(running: 1, bytesTotal: 1));

      expect(fallback.published, hasLength(1));
      expect(gate.notifications, isEmpty);
    });

    test('isRunning asks the fallback', () async {
      gate.supported = false;
      final subject = host();
      await subject.start(text());

      expect(await subject.isRunning, isTrue);
      expect(gate.scheduled, isFalse);
    });

    test('and a later start can use the job again', () async {
      // The fallback is not a one-way door: a refusal can be transient -- the
      // app was backgrounded, the scheduler was busy -- and the next start
      // should try for the exemption again rather than giving up for good.
      gate
        ..supported = false
        ..refusal = TransferJobRefusal.none;
      final subject = host();
      await subject.start(text());
      expect(subject.describe, contains('fallback'));

      gate.supported = true;
      await subject.start(text());

      expect(subject.describe, 'user-initiated-job');
      expect(gate.scheduleCalls, 1);
    });
  });

  group('the real gate, where there is no channel', () {
    test(
      'a missing channel reports unsupported rather than throwing',
      () async {
        // A missing channel must not stop a user downloading a file: the same
        // decision as the local-network gate, at the other end of the stack.
        //
        // This exercises `PlatformTransferJobGate`, not the fake. The catching
        // lives in the real gate, so a fake that throws would prove nothing
        // about the code that ships -- it would only prove the adapter does not
        // catch, which is true and deliberate.
        final real = PlatformTransferJobGate(_BrokenHost());

        expect(await real.isSupported(), isFalse);
        expect(await real.isScheduled(), isFalse);
        expect(
          await real.schedule(_aRequest()),
          TransferJobRefusal.schedulerRefused,
        );
        // Neither of these answers anything; what matters is that they return.
        await real.cancel();
        await real.updateNotification('t', 'b');
      },
    );

    test('and the adapter falls back when the gate says unsupported', () async {
      // The other half: the real gate having swallowed the error, the adapter
      // sees plain `false` and takes the foreground service.
      final subject = TransferJobHostAdapter(
        gate: PlatformTransferJobGate(_BrokenHost()),
        fallback: fallback,
        entryPoint: _entryPoint,
        isAndroid: true,
      );

      final started = await subject.start(text());

      expect(started, isA<Ok<BackgroundHostStart>>());
      expect(fallback.starts, 1);
    });

    test(
      'and the no-job gate answers for every platform without one',
      () async {
        const absent = NoTransferJobGate();

        expect(await absent.isSupported(), isFalse);
        expect(await absent.isScheduled(), isFalse);
        expect(
          await absent.schedule(
            TransferJobRequest(
              callbackHandle: 1,
              notificationTitle: 't',
              notificationText: 'b',
              notificationIconName: 'i',
              estimatedBytes: 0,
            ),
          ),
          TransferJobRefusal.tooOld,
        );
      },
    );
  });
}

/// A stand-in entry point. Never run: the test has no engine to run it in.
@pragma('vm:entry-point')
void _entryPoint() {}

/// A request with every field filled, for the calls that need one.
TransferJobRequest _aRequest() => TransferJobRequest(
  callbackHandle: 1,
  notificationTitle: 't',
  notificationText: 'b',
  notificationIconName: 'i',
  estimatedBytes: 0,
);

/// A Pigeon host whose every call throws, as a missing channel does.
class _BrokenHost extends TransferJobHost {
  @override
  Future<bool> isSupported() async => throw StateError('no channel');

  @override
  Future<TransferJobRefusal> schedule(TransferJobRequest request) async =>
      throw StateError('no channel');

  @override
  Future<bool> isScheduled() async => throw StateError('no channel');

  @override
  Future<void> cancel() async => throw StateError('no channel');

  @override
  Future<void> updateNotification(String title, String text) async =>
      throw StateError('no channel');
}

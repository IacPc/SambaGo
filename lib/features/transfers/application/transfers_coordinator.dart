/// Starts the background host on demand, and routes commands to the queue.
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:logging/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/foreground_service_host.dart';
import 'package:samba_go/features/transfers/application/transfer_controller.dart';
import 'package:samba_go/features/transfers/application/transfer_job_host.dart';
import 'package:samba_go/features/transfers/application/transfer_job_isolate.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';

/// How a request to start transferring went.
final class TransfersReady {
  /// Creates a result.
  const new({required this.notificationsAllowed, required this.inService});

  /// Whether a progress notification will actually be shown.
  ///
  /// False means the user refused `POST_NOTIFICATIONS`. Section 6.2 requires
  /// the transfer to run anyway and the user to be told the notification is
  /// hidden, which is what the UI does with this.
  final bool notificationsAllowed;

  /// Whether the queue is running in the foreground service.
  ///
  /// False on iOS and when Android refused the service, where transfers only
  /// run while the app is alive.
  final bool inService;
}

/// What a "start a transfer" use case needs of the coordinator.
///
/// Narrow on purpose. [TransfersCoordinator] is `final` -- it owns a
/// database, a service and a subscription, and a half-built subclass of it
/// would be a liability -- so a use case that depended on the whole thing
/// could not be tested without all of that. The ordering rule those use
/// cases exist to enforce is exactly what these three members express.
///
/// That rule used to be "start, *then* command", on the reasoning that
/// commanding the local queue first "would run the transfer in the wrong
/// isolate". It would not: [TransferQueue] pumps nothing until it has been
/// started, and the local queue is only started where running the transfer
/// locally is the right answer. Meanwhile the rule cost a device a download.
/// The app scheduled a job and only then enqueued, so the job's isolate
/// booted, read an empty queue and ended 1.5 s before the row existed.
///
/// The rule is now: **make it durable, then start, then say so.** The item is
/// written to the database before any host is asked for, because the database
/// is what every isolate shares and what every queue reads when it starts.
abstract interface class TransferHost {
  /// Writes a command straight to this isolate's database.
  ///
  /// Used for the enqueue, which has to survive the host not being up yet.
  /// Whichever isolate ends up running the queue pumps the database when it
  /// starts, so the work is found rather than handed over.
  TransferController get durable;

  /// Starts the host if it is not already running.
  Future<Result<TransfersReady>> ensureRunning(TransferNotificationText text);

  /// The controller commands go to, which the start may have replaced.
  TransferController get controller;
}

/// Owns the decision of where the queue runs, and talks to it there.
///
/// The UI holds one of these and never a [TransferQueue]: on Android the
/// queue it commands usually lives in another Flutter engine, and section 3.3
/// requires feature code not to know the difference.
final class TransfersCoordinator implements TransferHost {
  /// Creates a coordinator over [runtime].
  ///
  /// [runtime] is the queue in *this* isolate. It is started only when there
  /// is no foreground service to run one -- on iOS, on desktop, in tests, and
  /// on Android when the service is refused.
  new({
    required this.runtime,
    BackgroundHost? host,
    TransferController? localController,
    TransferController Function()? serviceController,
    TransferController Function()? jobController,
    bool? isAndroid,
  }) : isAndroid = isAndroid ?? Platform.isAndroid,
       _serviceControllerFactory =
           serviceController ?? ServiceTransferController.new {
    _local = localController ?? LocalTransferController(queue: runtime.queue);
    _jobControllerFactory =
        jobController ??
        () => JobTransferController(
          commands: _local,
          repository: runtime.queue.repository,
          isJobRunning: () => _host.isRunning,
        );
    _controller = _local;
    // The chain section 6.2 describes, strongest first: a user-initiated
    // data transfer job (API 34+, exempt from the 6 h / 24 h cap), then the
    // `dataSync` foreground service, then this isolate. Each link exists
    // because some real device has only that link, and the adapter picks at
    // runtime rather than here -- whether a job can be had is a question only
    // the platform can answer.
    _host =
        host ??
        (this.isAndroid
            ? TransferJobHostAdapter(
                gate: PlatformTransferJobGate(),
                fallback: ForegroundServiceHost(
                  fallback: InProcessBackgroundHost(queue: runtime.queue),
                  notificationIconName: notificationIconMetaDataName,
                ),
                entryPoint: startTransferJob,
                isAndroid: this.isAndroid,
              )
            : InProcessBackgroundHost(queue: runtime.queue));
  }

  /// The `meta-data` name the notification icon is declared under.
  ///
  /// `flutter_foreground_task` looks the drawable up by this name rather than
  /// by resource id, because the service's engine has no access to the app's
  /// `R` class.
  static const notificationIconMetaDataName =
      'com.example.samba_go.TRANSFER_NOTIFICATION_ICON';

  /// The queue in this isolate, and the database it was built on.
  final TransferRuntime runtime;

  /// Whether this is the Android path.
  final bool isAndroid;

  final TransferController Function() _serviceControllerFactory;
  late final TransferController Function() _jobControllerFactory;
  late final TransferController _local;
  late final BackgroundHost _host;
  late TransferController _controller;

  final StreamController<TransferEvent> _events =
      StreamController<TransferEvent>.broadcast();
  StreamSubscription<TransferEvent>? _subscription;
  TransferEvent? _latest;
  Future<Result<TransfersReady>>? _starting;

  static final _log = Logger('transfers.coordinator');

  /// Live counts and rates, from wherever the queue is running.
  Stream<TransferEvent> get events => _events.stream;

  /// The last event seen, so a screen does not open blank.
  TransferEvent? get latest => _latest;

  /// Whatever is currently in charge of the queue.
  @override
  TransferController get controller => _controller;

  @override
  TransferController get durable => _local;

  /// Whether the queue is running at all.
  Future<bool> get isRunning => _host.isRunning;

  @override
  /// Starts the host if it is not already running.
  ///
  /// Must be called from a user action while the app is in the foreground:
  /// section 6.2 notes Android only lets a foreground service start then. The
  /// in-flight future is shared, because a user who taps Download on three
  /// files in quick succession must not start three services.
  Future<Result<TransfersReady>> ensureRunning(TransferNotificationText text) {
    final pending = _starting;
    if (pending != null) return pending;
    final attempt = _start(text);
    _starting = attempt;
    // Cleared so a later tap can try again after a refusal, rather than
    // being answered forever from a cached failure.
    attempt.whenComplete(() => _starting = null).ignore();
    return attempt;
  }

  Future<Result<TransfersReady>> _start(TransferNotificationText text) async {
    final started = await _host.start(text);
    if (started case Err(:final failure)) return Err(failure);
    final result = (started as Ok<BackgroundHostStart>).value;

    // Where the queue actually ended up, asked of the host rather than read
    // off its `describe` string. That string comparison was
    // `describe == 'foreground-service'`, which was true only while the
    // service was the first link in the chain; the job went in front of it and
    // made it permanently false, so every start quietly installed the local
    // controller and `inService` was always wrong.
    final placement = _host.placement;
    final inService = placement == BackgroundHostPlacement.foregroundService;
    _use(switch (placement) {
      BackgroundHostPlacement.foregroundService => _serviceControllerFactory(),
      // The job's isolate has no channel back, so the UI watches the one thing
      // they share.
      BackgroundHostPlacement.userInitiatedJob => _jobControllerFactory(),
      // The queue is this isolate's own: the UI can read it directly.
      BackgroundHostPlacement.thisIsolate => _local,
    });
    _log.info('transfers running via ${_controller.describe}');

    return Ok(
      TransfersReady(
        notificationsAllowed: result.notificationsAllowed,
        inService: inService,
      ),
    );
  }

  void _use(TransferController next) {
    if (identical(next, _controller) && _subscription != null) return;
    unawaited(_subscription?.cancel());
    // Not disposed when it is the local one: it is reused if the service is
    // refused again later, and disposing it would close its stream for good.
    if (!identical(_controller, _local) && !identical(_controller, next)) {
      unawaited(_controller.dispose());
    }
    _controller = next;
    _subscription = next.events.listen((event) {
      _latest = event;
      if (!_events.isClosed) _events.add(event);
    });
    final seed = next.latest;
    if (seed != null) {
      _latest = seed;
      if (!_events.isClosed) _events.add(seed);
    }
  }

  /// Resumes what a previous process left unfinished, once, at launch.
  ///
  /// Recovery used to live only in [TransferQueue.start], which only runs once
  /// something has started a host -- so after the process was killed, nothing
  /// resumed until the user started *another* transfer, which is when the
  /// "re-queued 1 interrupted transfer(s)" line finally appeared (QD-14).
  ///
  /// What is resumed: items left `running` (the dead process's own, which the
  /// repository puts back to `queued` with their offsets), `queued`, and
  /// `waitingForNetwork`. Not `paused`: that is the user's decision, and the
  /// same state a checkpoint leaves, which asks them to come back and choose.
  ///
  /// A host that is *already running* is left alone and nothing is touched:
  /// the job's engine can outlive the UI's, and then its `running` rows are
  /// true. Returns whether a host was started.
  ///
  /// Must be called while the app is in the foreground, for the same reason as
  /// [ensureRunning]: it is one.
  Future<bool> resumeOnLaunch(TransferNotificationText text) async {
    if (await _host.isRunning) {
      _log.info('a transfer host is already running; leaving the queue to it');
      return false;
    }
    final repository = runtime.repository;
    await repository.recoverInterrupted();
    for (final item in await repository.loadAll()) {
      if (item.state == TransferState.waitingForNetwork) {
        // Nobody is going to say the network is back: this process has not
        // seen it go. If it is in fact still down the worker fails fast and
        // the item returns here.
        await repository.transition(item.id, TransferState.queued);
      }
    }
    return await startIfWorkWaiting(text);
  }

  /// Starts a host when something is `queued` and nothing is running it.
  ///
  /// Resume, Retry and "Keep both" only write a row. With a host running, its
  /// queue picks the row up; with none -- the job ended, the platform
  /// reclaimed it, the process was restarted -- the item sat `queued` and the
  /// button did nothing (QD-15). Returns whether a host was started.
  Future<bool> startIfWorkWaiting(TransferNotificationText text) async {
    if (await _host.isRunning) return false;
    final waiting = (await runtime.repository.loadAll()).where(
      (i) => i.state == TransferState.queued,
    );
    if (waiting.isEmpty) return false;

    _log.info('starting a host for ${waiting.length} queued transfer(s)');
    final ready = await ensureRunning(text);
    if (ready case Err(:final failure)) {
      _log.warning('could not start transfers: ${failure.message}');
      return false;
    }
    await _controller.refresh();
    return true;
  }

  /// Stops the host and the queue, leaving every item resumable.
  Future<void> stop() => _host.stop();

  /// Releases everything this owns.
  Future<void> dispose() async {
    await _subscription?.cancel();
    await _events.close();
    if (!identical(_controller, _local)) await _controller.dispose();
    await _local.dispose();
    await runtime.dispose();
  }
}

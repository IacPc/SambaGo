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

/// The two things a "start a transfer" use case needs of the coordinator.
///
/// Narrow on purpose. [TransfersCoordinator] is `final` -- it owns a
/// database, a service and a subscription, and a half-built subclass of it
/// would be a liability -- so a use case that depended on the whole thing
/// could not be tested without all of that. The ordering rule those use
/// cases exist to enforce (start, *then* command) is exactly what these two
/// members express.
abstract interface class TransferHost {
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
    bool? isAndroid,
  }) : isAndroid = isAndroid ?? Platform.isAndroid,
       _serviceControllerFactory =
           serviceController ?? ServiceTransferController.new {
    _local = localController ?? LocalTransferController(queue: runtime.queue);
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

    // `describe` is how the host reports which way it went. A fallback means
    // the queue is in this isolate after all, so the local controller stays.
    final inService = _host.describe == 'foreground-service';
    _use(inService ? _serviceControllerFactory() : _local);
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

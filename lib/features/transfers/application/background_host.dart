/// The seam between the transfer queue and whatever keeps it alive.
library;

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';

/// The words a progress notification needs, already translated.
///
/// The background isolate has no `BuildContext` and so no localisations, and
/// giving it its own would mean a second copy of the ARB machinery running in
/// a service. The UI, which does have a context, hands these down instead.
/// Section 8 requires every string to come from the ARB files; this is how
/// they reach a place that cannot look them up.
@immutable
final class TransferNotificationText {
  /// Creates the notification wording.
  const new({
    required this.channelName,
    required this.channelDescription,
    required this.idle,
    required this.downloading,
    required this.waitingForNetwork,
    required this.paused,
    required this.permissionDenied,
  });

  /// The notification channel's user-visible name.
  final String channelName;

  /// What the channel is for, shown in Android's settings.
  final String channelDescription;

  /// Shown while the service is up but nothing is moving.
  final String idle;

  /// Shown while transfers run. Receives the count and the percentage.
  final String Function(int count, int? percent) downloading;

  /// Shown when everything is parked for want of a network.
  final String waitingForNetwork;

  /// Shown when the user has paused everything.
  final String paused;

  /// Told to the user when notifications are blocked but transfers still run.
  final String permissionDenied;
}

/// How a start attempt went.
final class BackgroundHostStart {
  /// Creates a result.
  const new({required this.started, this.notificationsAllowed = true});

  /// Whether the host is now running.
  final bool started;

  /// Whether a progress notification will actually be shown.
  ///
  /// Section 6.2: "If it's denied the service still runs, but tell the user
  /// the progress notification will be hidden." So this is false, not a
  /// failure -- the transfer is more important than the notification.
  final bool notificationsAllowed;
}

/// Where a host actually runs the queue.
///
/// Asked of a host instead of reading [BackgroundHost.describe], which is a
/// line of prose for a diagnostics export and was never meant to be
/// load-bearing. `TransfersCoordinator` used to pick its controller with
/// `describe == 'foreground-service'`, and that held only while the foreground
/// service was the first link in the chain. The job went in front of it and
/// made the comparison permanently false: every start installed the local
/// controller, `inService` was always false, and the transfers list sat on
/// "Queued" while a job finished the work in another isolate.
///
/// An enum rather than a bool because there are three answers and the
/// difference between the last two matters -- a foreground service has a
/// command channel back to the UI and a job does not.
enum BackgroundHostPlacement {
  /// The queue runs in the isolate that asked for it.
  ///
  /// iOS, desktop, tests, and Android's last resort. The UI can watch the
  /// queue directly, because it is the same object.
  thisIsolate,

  /// The queue runs in `flutter_foreground_task`'s service isolate.
  ///
  /// Reachable over that plugin's data channel, which is how progress gets
  /// back to the UI.
  foregroundService,

  /// The queue runs in a user-initiated data transfer job's isolate.
  ///
  /// No channel back: the job's engine is hosted by a `JobService` and has
  /// nothing on the other end. The database is the only thing the two
  /// isolates share.
  userInitiatedJob,
}

/// Keeps the transfer queue running independently of the UI.
///
/// Section 3.3 requires long-lived work not to depend on the Activity or the
/// FlutterView being alive, and requires the platform difference to sit
/// behind an interface so feature code stays platform-agnostic. This is that
/// interface: on Android it is a foreground service owning its own isolate,
/// and on iOS it is the main isolate (section 7).
abstract interface class BackgroundHost {
  /// A short name for diagnostics.
  ///
  /// Prose, for a log a human reads. Nothing branches on it -- see
  /// [BackgroundHostPlacement] for the question code should ask.
  String get describe;

  /// Where this host runs the queue, once started.
  ///
  /// A host that delegates must answer for whoever is really running, not for
  /// itself: a job host that fell back to the foreground service is a
  /// [BackgroundHostPlacement.foregroundService], because that is where the
  /// queue is and what the UI has to talk to.
  BackgroundHostPlacement get placement;

  /// Whether the host is running.
  Future<bool> get isRunning;

  /// Starts the host, so transfers run.
  ///
  /// Must be called from a user action while the app is in the foreground:
  /// section 6.2 notes that Android only permits a foreground service to
  /// start then.
  Future<Result<BackgroundHostStart>> start(TransferNotificationText text);

  /// Stops the host. Transfers stop with it, in a resumable state.
  Future<void> stop();

  /// Reflects [snapshot] onto whatever surface the platform offers.
  Future<void> publishProgress(QueueSnapshot snapshot);
}

/// A host that runs the queue in the isolate that created it.
///
/// Correct on iOS, where section 7 puts the queue in the main isolate, and on
/// desktop and in tests. On Android it is the fallback when a foreground
/// service cannot be started, and it carries that platform's limitation: the
/// work stops when the process is frozen, about ten seconds after the app is
/// cached.
final class InProcessBackgroundHost implements BackgroundHost {
  /// Creates a host around [queue].
  new({required this.queue});

  /// The queue this host runs.
  final TransferQueue queue;

  static final _log = Logger('transfers.host.inprocess');

  @override
  String get describe => 'in-process';

  @override
  BackgroundHostPlacement get placement => BackgroundHostPlacement.thisIsolate;

  @override
  Future<bool> get isRunning async => queue.isStarted;

  @override
  Future<Result<BackgroundHostStart>> start(
    TransferNotificationText text,
  ) async {
    await queue.start();
    _log.info('transfer queue started in-process');
    // No notification surface here, so nothing is hidden by its absence.
    return const Ok(BackgroundHostStart(started: true));
  }

  @override
  Future<void> stop() => queue.stop();

  @override
  Future<void> publishProgress(QueueSnapshot snapshot) async {
    // Nothing to publish to: the UI watches the queue directly.
  }
}

/// Asks for `POST_NOTIFICATIONS`, answering whether transfers may be
/// announced.
///
/// Shared by both Android hosts. The foreground service always asked; the job
/// did not, on the reasoning that the platform attaches a user-initiated
/// job's notification itself and so no permission was needed. That is wrong
/// twice over. A notification the app may not post is not shown, whoever
/// attaches it -- and because the job is the *preferred* link in the chain,
/// the fallback that used to do the asking never runs on a device new enough
/// to have a job. The permission was therefore never requested at all on
/// exactly the devices that take the job path.
///
/// The cost was not cosmetic. A user-initiated job's visible notification is
/// the platform's half of the quota exemption, and `notificationsAllowed`
/// came back `true` regardless, so the UI never showed
/// `transfersNotificationsHidden` -- the string written for this exact case.
/// A transfer ran to completion with nothing on screen to say so and nothing
/// to explain the silence.
Future<bool> requestTransferNotificationPermission() async {
  final status = await Permission.notification.status;
  if (status.isGranted) return true;
  if (status.isPermanentlyDenied) return false;
  final result = await Permission.notification.request();
  if (!result.isGranted) {
    Logger('transfers.notifications')
        .info('notifications refused; transfers will run unannounced');
  }
  return result.isGranted;
}

/// Formats the one line a progress notification gets.
///
/// Separate from any host so it can be tested without a platform, and shared
/// by every host so the Android notification and an iOS equivalent cannot
/// drift apart.
abstract final class TransferNotificationBody {
  /// The bar's position for [snapshot], or null when none can be drawn.
  ///
  /// Null covers two different cases that look the same from here: nothing is
  /// running, and something is running whose size has not come back from
  /// `stat` yet. Neither has a position that could be drawn honestly, and
  /// Android has a separate indeterminate bar for saying so.
  static int? percentOf(QueueSnapshot snapshot) {
    if (snapshot.running.isEmpty) return null;
    final fraction = snapshot.fraction;
    return fraction == null ? null : (fraction * 100).round();
  }

  /// The text for [snapshot], given the translated [text].
  static String of(QueueSnapshot snapshot, TransferNotificationText text) {
    if (snapshot.running.isNotEmpty) {
      return text.downloading(
        snapshot.running.length + snapshot.queued,
        percentOf(snapshot),
      );
    }
    if (snapshot.waitingForNetwork > 0) return text.waitingForNetwork;
    if (snapshot.paused > 0) return text.paused;
    return text.idle;
  }
}

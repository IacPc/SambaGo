/// The seam between the transfer queue and whatever keeps it alive.
library;

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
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

/// Keeps the transfer queue running independently of the UI.
///
/// Section 3.3 requires long-lived work not to depend on the Activity or the
/// FlutterView being alive, and requires the platform difference to sit
/// behind an interface so feature code stays platform-agnostic. This is that
/// interface: on Android it is a foreground service owning its own isolate,
/// and on iOS it is the main isolate (section 7).
abstract interface class BackgroundHost {
  /// A short name for diagnostics.
  String get describe;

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

/// Formats the one line a progress notification gets.
///
/// Separate from any host so it can be tested without a platform, and shared
/// by every host so the Android notification and an iOS equivalent cannot
/// drift apart.
abstract final class TransferNotificationBody {
  /// The text for [snapshot], given the translated [text].
  static String of(QueueSnapshot snapshot, TransferNotificationText text) {
    if (snapshot.running.isNotEmpty) {
      final percent = snapshot.fraction == null
          ? null
          : (snapshot.fraction! * 100).round();
      return text.downloading(
        snapshot.running.length + snapshot.queued,
        percent,
      );
    }
    if (snapshot.waitingForNetwork > 0) return text.waitingForNetwork;
    if (snapshot.paused > 0) return text.paused;
    return text.idle;
  }
}

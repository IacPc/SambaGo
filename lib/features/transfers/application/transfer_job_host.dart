/// Section 6.2's user-initiated data transfer job, as a [BackgroundHost].
library;

import 'dart:io';
import 'dart:ui';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/platform/transfer_job.g.dart';

/// The platform side of a user-initiated data transfer job.
///
/// An interface so the host can be tested without a channel, and so a device
/// that has no such job -- every device below API 34, and every non-Android
/// platform -- can be represented by a value rather than by a failure.
abstract interface class TransferJobGate {
  /// Whether this device can run one: API 34+ with the permission held.
  Future<bool> isSupported();

  /// Schedules it, answering why not if it could not be scheduled.
  Future<TransferJobRefusal> schedule(TransferJobRequest request);

  /// Whether a job of ours is scheduled or running.
  Future<bool> isScheduled();

  /// Cancels it.
  Future<void> cancel();

  /// Updates the mandatory notification.
  ///
  /// [percent] draws the bar; null means there is no honest position to draw,
  /// either because nothing is running or because no size is known yet.
  Future<void> updateNotification(String title, String text, int? percent);
}

/// The real gate, over the Pigeon channel.
final class PlatformTransferJobGate implements TransferJobGate {
  /// Creates the gate.
  new([TransferJobHost? host]) : _host = host ?? TransferJobHost();

  final TransferJobHost _host;

  static final _log = Logger('transfers.host.job');

  /// Every call degrades to "no job" rather than throwing.
  ///
  /// The same decision as `PlatformLocalNetworkAccess`: a channel that is
  /// missing, or a platform exception from a framework this app does not
  /// control, must not stop a user downloading a file. The foreground service
  /// is behind this, and it works.
  Future<T> _orElse<T>(
    String what,
    Future<T> Function() body,
    T fallback,
  ) async {
    try {
      return await body();
    } on Object catch (error) {
      // The type, not the message: a platform message can name the app, the
      // job and the device's state, and this log is exportable (section 5).
      _log.warning('$what failed (${error.runtimeType}); treating as no job');
      return fallback;
    }
  }

  @override
  Future<bool> isSupported() =>
      _orElse('isSupported', _host.isSupported, false);

  @override
  Future<TransferJobRefusal> schedule(TransferJobRequest request) => _orElse(
    'schedule',
    () => _host.schedule(request),
    TransferJobRefusal.schedulerRefused,
  );

  @override
  Future<bool> isScheduled() =>
      _orElse('isScheduled', _host.isScheduled, false);

  @override
  Future<void> cancel() => _orElse('cancel', _host.cancel, null);

  @override
  Future<void> updateNotification(String title, String text, int? percent) =>
      _orElse(
        'updateNotification',
        () => _host.updateNotification(title, text, percent),
        null,
      );
}

/// A gate for platforms with no such job. Not a stub: this is the answer.
@immutable
final class NoTransferJobGate implements TransferJobGate {
  /// Creates the gate.
  const new();

  @override
  Future<bool> isSupported() async => false;

  @override
  Future<TransferJobRefusal> schedule(TransferJobRequest request) async =>
      TransferJobRefusal.tooOld;

  @override
  Future<bool> isScheduled() async => false;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> updateNotification(
    String title,
    String text,
    int? percent,
  ) async {}
}

/// Runs the queue in a user-initiated data transfer job, or delegates.
///
/// Section 6.2's stretch, and additive rather than a replacement: the job is
/// tried first on devices that have one, and [fallback] -- the `dataSync`
/// foreground service -- runs everywhere else and whenever the job is
/// refused. The chain is job → foreground service → in-process, and the user
/// gets the strongest one their device will give.
///
/// Why bother, when the foreground service works? The 6 h / 24 h cap. A
/// `dataSync` service targeting API 35+ is stopped after six hours in any
/// twenty-four, and the app handles that correctly -- `Service.onTimeout`
/// checkpoints and marks items "paused" -- but handling it gracefully is not
/// the same as not hitting it. A user-initiated job is exempt from that
/// quota, so a 200 GB library copies in one go rather than in six-hour
/// instalments the user has to restart.
///
/// Why not a replacement? Because the cap is the only thing it fixes, and
/// below API 34 there is no job at all. Deleting the foreground service would
/// leave every device older than Android 14 with nothing.
final class TransferJobHostAdapter implements BackgroundHost {
  /// Creates the host.
  new({
    required this.gate,
    required this.fallback,
    required this.entryPoint,
    this.notificationIconName = 'ic_transfer_notification',
    this.estimatedBytes = 0,
    bool? isAndroid,
    Future<bool> Function()? requestNotificationPermission,
  }) : isAndroid = isAndroid ?? Platform.isAndroid,
       _requestNotificationPermission =
           requestNotificationPermission ??
           requestTransferNotificationPermission;

  /// The platform side.
  final TransferJobGate gate;

  /// Where the queue runs when there is no job to be had.
  final BackgroundHost fallback;

  /// The top-level function the job's engine should run.
  ///
  /// Passed in rather than named here so a test can supply one without
  /// `PluginUtilities` -- which returns null under `flutter test`, there
  /// being no AOT snapshot to look a handle up in.
  final Function entryPoint;

  /// The drawable for the mandatory notification.
  ///
  /// A name, resolved on the Kotlin side, and only consulted if the manifest
  /// does not declare one under
  /// `com.example.samba_go.TRANSFER_NOTIFICATION_ICON`. The default was
  /// `ic_bg_service_small`, which is `flutter_foreground_task`'s own drawable
  /// and is not in this APK -- so it resolved to nothing and the job's
  /// notification silently wore the platform's generic download arrow.
  final String notificationIconName;

  /// Roughly how many bytes the queue will move. Zero means unknown.
  final int estimatedBytes;

  /// Whether this is Android, where such a job can exist at all.
  ///
  /// Injected rather than read from [Platform] at each use, for the same
  /// reason `TransfersCoordinator` takes it: the test runner is Linux, so a
  /// direct `Platform.isAndroid` would make the job path -- the whole point
  /// of this class -- unreachable from every test.
  final bool isAndroid;

  /// Asks the user for `POST_NOTIFICATIONS`.
  ///
  /// Injected for the same reason as [isAndroid]: the test runner has no
  /// plugin to answer a permission request, and [isAndroid] being injectable
  /// means the tests do reach this line.
  final Future<bool> Function() _requestNotificationPermission;

  static final _log = Logger('transfers.host.job');

  var _usingFallback = false;
  TransferNotificationText? _text;

  @override
  String get describe => _usingFallback
      ? 'user-initiated-job (fallback: ${fallback.describe})'
      : 'user-initiated-job';

  @override
  BackgroundHostPlacement get placement => _usingFallback
      ? fallback.placement
      : BackgroundHostPlacement.userInitiatedJob;

  @override
  Future<bool> get isRunning async =>
      _usingFallback ? await fallback.isRunning : await gate.isScheduled();

  @override
  Future<Result<BackgroundHostStart>> start(
    TransferNotificationText text,
  ) async {
    if (!isAndroid || !await gate.isSupported()) {
      return await _delegate(text, because: 'no job on this device');
    }

    final handle = PluginUtilities.getCallbackHandle(entryPoint);
    if (handle == null) {
      // Debug builds and `flutter test` have no AOT snapshot to look a
      // handle up in. Degrading rather than throwing keeps a debug build
      // usable, and the foreground service is what it would have used anyway.
      return await _delegate(text, because: 'no callback handle');
    }

    _text = text;
    final refusal = await gate.schedule(
      TransferJobRequest(
        callbackHandle: handle.toRawHandle(),
        notificationTitle: text.channelName,
        notificationText: text.idle,
        notificationIconName: notificationIconName,
        estimatedBytes: estimatedBytes,
      ),
    );

    if (refusal != TransferJobRefusal.none) {
      return await _delegate(text, because: 'refused: ${refusal.name}');
    }

    _usingFallback = false;
    _log.info('transfer job scheduled');
    // A user-initiated job must show a notification for its whole life --
    // that is the platform's half of the quota exemption -- and the platform
    // attaching it is not the same as the app being allowed to post it. This
    // used to be skipped here on the grounds that the platform owns the
    // notification, which left the permission never requested at all on any
    // device new enough to take the job path, since the fallback that asked
    // for it no longer runs. Asked for *after* scheduling succeeds, so a
    // device that was never going to give us a job does not get a permission
    // prompt it has no use for.
    return Ok(
      BackgroundHostStart(
        started: true,
        notificationsAllowed: await _requestNotificationPermission(),
      ),
    );
  }

  @override
  Future<void> stop() async {
    if (_usingFallback) {
      await fallback.stop();
      _usingFallback = false;
      return;
    }
    await gate.cancel();
  }

  @override
  Future<void> publishProgress(QueueSnapshot snapshot) async {
    if (_usingFallback) {
      await fallback.publishProgress(snapshot);
      return;
    }
    final text = _text;
    if (text == null) return;
    await gate.updateNotification(
      text.channelName,
      TransferNotificationBody.of(snapshot, text),
      TransferNotificationBody.percentOf(snapshot),
    );
  }

  /// Hands over to [fallback], recording why.
  Future<Result<BackgroundHostStart>> _delegate(
    TransferNotificationText text, {
    required String because,
  }) async {
    _log.info('using ${fallback.describe} instead of a job ($because)');
    _usingFallback = true;
    return await fallback.start(text);
  }
}

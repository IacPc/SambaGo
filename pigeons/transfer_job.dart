/// The Pigeon definition of §6.2's user-initiated data transfer job.
///
/// Section 6.2's stretch: "migrate to user-initiated data transfer jobs
/// (`JobInfo.Builder.setUserInitiated(true)`, `RUN_USER_INITIATED_JOBS`,
/// mandatory notification). This is Android's recommended path for
/// user-started transfers and is exempt from regular job quotas. There is no
/// Jetpack wrapper, so it's custom Kotlin."
///
/// Its own channel rather than a method on the streaming service's, because
/// the two have nothing to do with each other and §6.2 keeps them apart
/// deliberately: this one carries the 6 h / 24 h exemption, that one carries
/// `specialUse`.
///
/// Regenerate after editing:
///
///     dart run pigeon --input pigeons/transfer_job.dart
library;

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/platform/transfer_job.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/app/src/main/kotlin/com/example/samba_go/TransferJob.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.example.samba_go',
      errorClassName: 'TransferJobFlutterError',
    ),
    dartPackageName: 'samba_go',
  ),
)
/// Why a job could not be scheduled.
///
/// A refusal is ordinary rather than exceptional -- the quota exemption is
/// generous but not unconditional -- so it is a value the caller switches on,
/// not an exception. Every one of these means "fall back to the foreground
/// service", which is why the host degrades rather than failing.
enum TransferJobRefusal {
  /// Scheduled. Not a refusal; the success case.
  none,

  /// Below API 34, where `setUserInitiated` does not exist.
  tooOld,

  /// `RUN_USER_INITIATED_JOBS` is not held. Normal-level, so this means the
  /// manifest entry is missing rather than that the user said no.
  permissionMissing,

  /// The app was not in the foreground. Android requires a user-initiated job
  /// to be scheduled from a visible app, the same rule foreground services
  /// follow.
  notInForeground,

  /// `JobScheduler` said no for a reason it does not break down: too many
  /// jobs, a device in a restricted state, or the app in a restricted bucket.
  schedulerRefused,
}

/// What a job needs in order to run and to show its mandatory notification.
class TransferJobRequest {
  /// Creates a request.
  new({
    required this.callbackHandle,
    required this.notificationTitle,
    required this.notificationText,
    required this.notificationIconName,
    required this.estimatedBytes,
  });

  /// The raw handle of the Dart entry point the job's engine should run.
  ///
  /// Passed from Dart rather than named in Kotlin because only the Dart VM
  /// can turn a function into a handle, and the job's engine is a fresh one
  /// where nothing has run.
  final int callbackHandle;

  /// The notification's title, already translated.
  final String notificationTitle;

  /// The notification's body, already translated.
  final String notificationText;

  /// The drawable to show, without a path or extension.
  final String notificationIconName;

  /// Roughly how many bytes the queue will move, for
  /// `setEstimatedNetworkBytes`.
  ///
  /// An estimate, and Android treats it as one: it informs scheduling and the
  /// system's own "this will use data" messaging. Zero means unknown.
  final int estimatedBytes;
}

/// Android's user-initiated data transfer job, as the app needs to see it.
@HostApi()
abstract class TransferJobHost {
  /// Whether this device can run one at all: API 34+ and the permission held.
  ///
  /// Separate from [schedule] so the UI can choose a host before a user has
  /// asked for anything, without scheduling a job to find out.
  bool isSupported();

  /// Schedules the job, returning why not if it could not be.
  TransferJobRefusal schedule(TransferJobRequest request);

  /// Whether our job is running now. A pending one does not count: scheduling
  /// again replaces it, which is how a user's action starts it at once.
  bool isRunning();

  /// Cancels the job. The queue stops with it, in a resumable state.
  void cancel();

  /// Updates the mandatory notification.
  ///
  /// A user-initiated job must show one for its whole life, so this is not
  /// optional decoration: it is part of the contract with the platform.
  ///
  /// [percent] draws the progress bar, and is null when no size is known yet
  /// -- a transfer whose total has not come back from `stat` has a position
  /// that cannot be honestly drawn, and Android has a separate indeterminate
  /// bar for saying so. The percentage is in the text as well, because the
  /// bar is not readable by a screen reader and the collapsed notification
  /// may show only one line.
  void updateNotification(String title, String text, int? percent);
}

/// Told to the job's own isolate when the platform takes the job away.
@FlutterApi()
abstract class TransferJobEvents {
  /// `onStopJob` fired: checkpoint and get out.
  ///
  /// The same situation as `Service.onTimeout` and iOS's expiring background
  /// task -- seconds, not minutes -- and so the same response: write down
  /// where each transfer got to. Unlike those two the job is rescheduled, so
  /// what was running is left runnable rather than paused (ADR 0030).
  ///
  /// [connectivityLost] is the platform's stop reason being the network
  /// constraint: it decides what a checkpointed item says it is waiting for.
  void onStopJob(bool connectivityLost);
}

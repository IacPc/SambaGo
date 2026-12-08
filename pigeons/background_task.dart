/// The Pigeon definition of iOS background execution.
///
/// Section 7: "`beginBackgroundTask` for a short grace period; on iOS 26+,
/// `BGContinuedProcessingTask` for user-initiated transfers (with system
/// progress UI). Treat it as best effort: it can expire, so checkpoint and
/// resume on the next foreground."
///
/// Android is not here. It has a foreground service (section 6.2), which is a
/// different mechanism with a different contract -- it keeps running until
/// stopped, rather than being a grace period that expires. Sharing one
/// abstraction between them would mean an interface whose guarantees are the
/// weaker of the two everywhere.
///
/// Regenerate after editing:
///
///     dart run pigeon --input pigeons/background_task.dart
library;

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/platform/background_task.g.dart',
    dartOptions: DartOptions(),
    swiftOut: 'ios/Runner/BackgroundTask.g.swift',
    swiftOptions: SwiftOptions(errorClassName: 'BackgroundTaskPigeonError'),
    dartPackageName: 'samba_go',
  ),
)
/// What kind of reprieve the platform gave.
enum BackgroundGrant {
  /// None. Transfers will pause when the app is suspended (section 7: "Below
  /// iOS 26, transfers pause when the app is suspended and resume on
  /// return").
  none,

  /// `beginBackgroundTask`: a short grace period, typically under 30 seconds,
  /// ended by the system without warning.
  graceOnly,

  /// `BGContinuedProcessingTask`, iOS 26+: minutes rather than seconds, with
  /// the system showing its own progress UI.
  continued,
}

/// iOS background execution for a user-initiated transfer.
@HostApi()
abstract class BackgroundTaskHost {
  /// Asks for whatever reprieve this OS version allows.
  ///
  /// [title] and [detail] are shown by the system in the iOS 26+ progress UI,
  /// so they are passed down already translated -- the platform side has no
  /// localisations.
  BackgroundGrant begin(String title, String detail);

  /// Updates the system progress UI. Ignored when the grant is not
  /// [BackgroundGrant.continued].
  void progress(double fraction);

  /// Ends the task. Must be called, or iOS terminates the app.
  void end();

  /// What the current grant is, without asking for a new one.
  BackgroundGrant grant();
}

/// Told when the platform takes the reprieve away.
@FlutterApi()
abstract class BackgroundTaskEvents {
  /// The grace period or continued task is ending now.
  ///
  /// Section 7's "it can expire, so checkpoint and resume on the next
  /// foreground". There is no time left to finish anything: the only correct
  /// response is to write down where the transfer got to.
  void onExpiring();
}

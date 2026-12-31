/// The Pigeon definition of receiving files from the Android share sheet.
///
/// Why this is the app's own, and not `receive_sharing_intent`'s, is ADR 0032.
///
/// Regenerate after editing:
///
///     dart run pigeon --input pigeons/share.dart
library;

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/platform/share.g.dart',
    dartOptions: DartOptions(),
    kotlinOut: 'android/app/src/main/kotlin/com/example/samba_go/Share.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.example.samba_go',
      errorClassName: 'ShareFlutterError',
    ),
    dartPackageName: 'samba_go',
  ),
)
/// What Dart asks of the Activity.
@HostApi()
abstract class ShareIntentHost {
  /// Copies whatever was shared and not yet taken into the app's cache, and
  /// returns the copies' paths. A file that cannot be read is left out.
  @async
  List<String> take();
}

/// What the Activity tells Dart.
@FlutterApi()
abstract class ShareIntentEvents {
  /// Something new was shared into an Activity that is already running.
  void onShared();
}

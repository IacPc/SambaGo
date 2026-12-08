/// The Pigeon definition of Android's `ACCESS_LOCAL_NETWORK` permission.
///
/// Section 6.4: "Apps targeting API 37 need the runtime permission
/// `ACCESS_LOCAL_NETWORK` (in the NEARBY_DEVICES group) to reach LAN hosts; on
/// Android 16 it was opt-in only. Implement the flow now, gated on SDK/target
/// checks."
///
/// Its own channel rather than a method on an existing one, and not through
/// `permission_handler`, for a reason that will date: the plugin has no
/// constant for this permission, because Android 17 is not out. Writing the
/// string ourselves is the only way to implement the flow now, and keeping it
/// in one small file makes it easy to delete when the plugin catches up.
///
/// Regenerate after editing:
///
///     dart run pigeon --input pigeons/local_network.dart
library;

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/platform/local_network.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/app/src/main/kotlin/com/example/samba_go/LocalNetwork.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.example.samba_go',
      errorClassName: 'LocalNetworkFlutterError',
    ),
    dartPackageName: 'samba_go',
  ),
)
/// Whether the app may reach the local network, and why not.
enum LocalNetworkAccess {
  /// This build does not need the permission: either the platform is not
  /// Android, or the device is below Android 16, or the app targets below 37
  /// and the device has not opted in. Section 6.4's "gated on SDK/target
  /// checks" is this value.
  notRequired,

  /// Granted. LAN hosts are reachable.
  granted,

  /// Not granted, and the system will show a dialog if asked.
  denied,

  /// Not granted, and the system will no longer ask. Only Settings can fix
  /// it, which is why this is distinct from [denied]: the two need different
  /// words and a different button.
  permanentlyDenied,
}

/// Android's local-network permission, as the app needs to see it.
@HostApi()
abstract class LocalNetworkPermission {
  /// The current state, without prompting.
  LocalNetworkAccess status();

  /// Asks the user, showing the system dialog when one is still available.
  ///
  /// Returns the state afterwards. [LocalNetworkAccess.permanentlyDenied] is
  /// the answer when the user has refused twice, or ticked "don't ask again".
  LocalNetworkAccess request();

  /// Opens this app's page in system Settings.
  ///
  /// The only route out of [LocalNetworkAccess.permanentlyDenied], and the
  /// reason that state is reported separately.
  bool openSettings();
}

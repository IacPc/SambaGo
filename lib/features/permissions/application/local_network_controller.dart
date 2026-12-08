/// The local-network permission as state, with the re-request path.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/features/permissions/application/local_network_access.dart';
import 'package:samba_go/platform/local_network.g.dart';

part 'local_network_controller.g.dart';

/// Which gate to use.
///
/// Overridden in tests. The real one is chosen here rather than in the gate
/// itself so that a test never reaches a platform channel by accident.
@Riverpod(keepAlive: true)
LocalNetworkAccessGate localNetworkGate(Ref ref) =>
    PlatformLocalNetworkAccess();

/// The permission's state, refreshed when the app comes back to the front.
///
/// `keepAlive`, because every connection attempt consults it and a provider
/// rebuilt per attempt would prompt twice.
@Riverpod(keepAlive: true)
class LocalNetworkController extends _$LocalNetworkController {
  @override
  Future<LocalNetworkAccess> build() =>
      ref.watch(localNetworkGateProvider).status();

  /// Asks the user, and reports the state afterwards.
  ///
  /// The Android side fires the system dialog and cannot await it -- Pigeon's
  /// signature is synchronous -- so the answer here is usually still
  /// `denied`. [refresh] is what actually observes the grant, called when the
  /// app resumes. This method's return value is useful for the one case the
  /// platform can answer at once: a permanent denial, where no dialog is
  /// shown at all.
  Future<LocalNetworkAccess> ask() async {
    final result = await ref.read(localNetworkGateProvider).request();
    state = AsyncData(result);
    return result;
  }

  /// Re-reads the state. Section 6.4's "re-request path".
  ///
  /// Called on resume, which covers both the system dialog closing and the
  /// user changing the setting in Settings -- one path rather than two, and
  /// the only way to see a grant that happened outside the app.
  Future<void> refresh() async {
    final result = await ref.read(localNetworkGateProvider).status();
    if (result != state.value) state = AsyncData(result);
  }

  /// Opens Settings, the only route out of a permanent denial.
  Future<bool> openSettings() =>
      ref.read(localNetworkGateProvider).openSettings();

  /// Whether a connection attempt should be allowed to proceed.
  ///
  /// `notRequired` is permission to proceed, not a missing answer: below
  /// Android 17, and on every other platform, there is nothing to ask for.
  static bool allows(LocalNetworkAccess access) =>
      access == LocalNetworkAccess.granted ||
      access == LocalNetworkAccess.notRequired;
}

/// Whether this session can keep a server's password.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/core/secret_service.dart';
import 'package:samba_go/smb/smb_failure.dart';

/// False when there is no keyring, so a password typed in the form is dropped.
///
/// `UnavailableCredentialStore` is chosen at start-up when the session has no
/// Secret Service. Before this, that fact reached the log and nowhere else:
/// the form accepted a password, saved the server, and the next connection
/// failed with "access denied" and no hint why (QD-12).
final keyringAvailableProvider = Provider<bool>(
  (ref) => ref.watch(credentialStoreProvider) is! UnavailableCredentialStore,
);

/// Whether the server `profileId` is waiting for a password nobody can supply.
///
/// True with no keyring, for an account that is not a guest, until the user has
/// typed one at the prompt. The prompt and its explanation are offered on this.
// The family type is not exported by Riverpod 3, so it cannot be written down.
// ignore: specify_nonobvious_property_types
final needsPasswordProvider = FutureProvider.autoDispose.family<bool, String>((
  ref,
  profileId,
) async {
  if (ref.watch(keyringAvailableProvider)) return false;
  final profile = await ref.watch(serverProfileProvider(profileId).future);
  if (profile == null || profile.useGuest) return false;
  final password = await ref
      .watch(serverRepositoryProvider)
      .passwordFor(profileId);
  return password == null;
});

/// Whether [failure] is the server refusing the credentials it was given.
///
/// Both kinds, because which one a server sends for "no password" varies: a
/// Samba account given an empty password answers `STATUS_ACCESS_DENIED`, which
/// is `SmbFailureKind.accessDenied` and reads "Access denied", where a Windows
/// host sends a logon failure.
bool isCredentialFailure(Failure failure) =>
    failure is SmbFailure &&
    (failure.kind == SmbFailureKind.authenticationFailed ||
        failure.kind == SmbFailureKind.accessDenied);

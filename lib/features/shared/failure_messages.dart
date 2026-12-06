/// Turns a [Failure] into the two sentences the UI shows for it.
library;

import 'package:meta/meta.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';

/// A failure as the user should read it.
@immutable
final class FailureMessage {
  /// Creates a message.
  const new({required this.title, required this.remedy, this.technicalDetail});

  /// What went wrong, in one short line.
  final String title;

  /// What the user can do about it. Empty when there is nothing useful to say.
  ///
  /// Section 4.1 asks for "actionable" messages, and a title alone is rarely
  /// actionable: "Access denied" tells a user they have a problem, not which
  /// of the four plausible causes it is or where to look.
  final String remedy;

  /// Developer-facing detail for the "Details" expander, when there is any.
  ///
  /// Safe to show and to export: failures are built with credentials and
  /// stream tokens already kept out (see [Failure]).
  final String? technicalDetail;

  /// Whether there is a remedy worth rendering.
  bool get hasRemedy => remedy.trim().isNotEmpty;
}

/// Localised text for failures.
///
/// This is the single place that decides what a failure says to a user, so a
/// new [SmbFailureKind] shows up here as a missing switch arm rather than as a
/// silent fallback to "Something went wrong".
abstract final class FailureMessages {
  /// The message for [failure] in [l10n]'s locale.
  static FailureMessage of(AppL10n l10n, Failure failure) => switch (failure) {
    SmbFailure() => _smb(l10n, failure),
    CancelledFailure() => FailureMessage(
      title: l10n.errCancelledTitle,
      remedy: l10n.errCancelledFix,
    ),
    InvalidPathFailure() => FailureMessage(
      title: l10n.browserNameNotOpenable,
      remedy: failure.message,
      technicalDetail: failure.technicalDetail,
    ),
    // Everything else -- storage problems, unknown errors, and the failures
    // feature code defines for itself -- carries a message written for a
    // person already. Using it is better than overriding it with a generic
    // line, and it is why `Failure.message` exists.
    _ => FailureMessage(
      title: failure.message,
      remedy: failure.isRetryable ? l10n.errUnknownFix : '',
      technicalDetail: failure.technicalDetail,
    ),
  };

  static FailureMessage _smb(AppL10n l10n, SmbFailure failure) {
    final (title, remedy) = _smbText(l10n, failure.kind);
    return FailureMessage(
      title: title,
      remedy: remedy,
      technicalDetail: _detail(failure),
    );
  }

  /// The title and remedy for [kind].
  ///
  /// Exhaustive on purpose: no `default` arm, so adding a kind without adding
  /// its message is a compile error rather than a shrug at runtime.
  static (String, String) _smbText(AppL10n l10n, SmbFailureKind kind) =>
      switch (kind) {
        SmbFailureKind.hostNotFound => (
          l10n.errHostNotFoundTitle,
          l10n.errHostNotFoundFix,
        ),
        SmbFailureKind.hostUnreachable => (
          l10n.errHostUnreachableTitle,
          l10n.errHostUnreachableFix,
        ),
        SmbFailureKind.dialectUnsupported => (
          l10n.errDialectUnsupportedTitle,
          l10n.errDialectUnsupportedFix,
        ),
        SmbFailureKind.signingRequired => (
          l10n.errSigningRequiredTitle,
          l10n.errSigningRequiredFix,
        ),
        SmbFailureKind.guestDisabled => (
          l10n.errGuestDisabledTitle,
          l10n.errGuestDisabledFix,
        ),
        SmbFailureKind.authenticationFailed => (
          l10n.errAuthenticationFailedTitle,
          l10n.errAuthenticationFailedFix,
        ),
        SmbFailureKind.accessDenied => (
          l10n.errAccessDeniedTitle,
          l10n.errAccessDeniedFix,
        ),
        SmbFailureKind.accountUnusable => (
          l10n.errAccountUnusableTitle,
          l10n.errAccountUnusableFix,
        ),
        SmbFailureKind.shareNotFound => (
          l10n.errShareNotFoundTitle,
          l10n.errShareNotFoundFix,
        ),
        SmbFailureKind.notFound => (l10n.errNotFoundTitle, l10n.errNotFoundFix),
        SmbFailureKind.alreadyExists => (
          l10n.errAlreadyExistsTitle,
          l10n.errAlreadyExistsFix,
        ),
        SmbFailureKind.directoryNotEmpty => (
          l10n.errDirectoryNotEmptyTitle,
          l10n.errDirectoryNotEmptyFix,
        ),
        SmbFailureKind.noSpace => (l10n.errNoSpaceTitle, l10n.errNoSpaceFix),
        SmbFailureKind.sharingViolation => (
          l10n.errSharingViolationTitle,
          l10n.errSharingViolationFix,
        ),
        SmbFailureKind.readOnly => (l10n.errReadOnlyTitle, l10n.errReadOnlyFix),
        SmbFailureKind.dfsReferralNotSupported => (
          l10n.errDfsTitle,
          l10n.errDfsFix,
        ),
        SmbFailureKind.timeout => (l10n.errTimeoutTitle, l10n.errTimeoutFix),
        SmbFailureKind.connectionLost => (
          l10n.errConnectionLostTitle,
          l10n.errConnectionLostFix,
        ),
        SmbFailureKind.localNetworkDenied => (
          l10n.errLocalNetworkDeniedTitle,
          l10n.errLocalNetworkDeniedFix,
        ),
        SmbFailureKind.cancelled => (
          l10n.errCancelledTitle,
          l10n.errCancelledFix,
        ),
        SmbFailureKind.unknown => (l10n.errUnknownTitle, l10n.errUnknownFix),
      };

  /// The "Details" text: the NT status and the step, when they are known.
  ///
  /// These are the two facts that make a bug report useful and that a user
  /// cannot be expected to describe. They are deliberately not in the title:
  /// `STATUS_BAD_NETWORK_NAME` means nothing to the person reading it.
  static String? _detail(SmbFailure failure) {
    final parts = <String>[
      ?failure.ntStatus,
      if (failure.step case final step?) 'step: ${step.name}',
      ?failure.technicalDetail,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// The name of [step] as the connection test should read it.
  static String stepLabel(AppL10n l10n, ConnectionStep step) => switch (step) {
    ConnectionStep.dns => l10n.stepDns,
    ConnectionStep.tcp => l10n.stepTcp,
    ConnectionStep.dialect => l10n.stepDialect,
    ConnectionStep.authentication => l10n.stepAuthentication,
    ConnectionStep.treeConnect => l10n.stepTreeConnect,
  };
}

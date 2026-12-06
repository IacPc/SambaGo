/// SMB failures, and the mapping from NT status codes to actionable messages.
///
/// Section 4.1 of the spec requires that "Test connection" name the step that
/// failed, and that the Windows 11 24H2 defaults -- signing required on
/// Pro/Enterprise/Education, guest access disabled on Pro -- produce their own
/// distinct messages rather than a generic "access denied".
library;

import 'package:samba_go/core/result.dart';

/// The stages of bringing up an SMB session, in order.
///
/// "Test connection" reports the first one that fails, so a user can tell a
/// typo in the hostname from a wrong password.
enum ConnectionStep {
  /// Resolving the hostname to an address.
  dns,

  /// Opening a TCP connection to the port.
  tcp,

  /// Negotiating an SMB dialect of 2.0.2 or later.
  dialect,

  /// Authenticating the user, or being accepted as guest.
  authentication,

  /// Attaching to the share itself.
  treeConnect;

  /// The next step after this one, or `null` after [treeConnect].
  ConnectionStep? get next {
    const all = ConnectionStep.values;
    final i = all.indexOf(this);
    return i + 1 < all.length ? all[i + 1] : null;
  }
}

/// What kind of SMB failure occurred.
///
/// The UI picks a localised title and remedy from this, so the set is written
/// for what a user can act on rather than mirroring NT status codes one to one.
enum SmbFailureKind {
  /// The hostname did not resolve.
  hostNotFound,

  /// The host did not accept a TCP connection.
  hostUnreachable,

  /// The host refused SMB 2 or later; it is probably SMB1-only.
  dialectUnsupported,

  /// The server requires signing and the session could not be signed.
  signingRequired,

  /// The server rejected an anonymous or guest session.
  guestDisabled,

  /// The username, password, domain or workgroup was wrong.
  authenticationFailed,

  /// The account is valid but may not do this.
  accessDenied,

  /// The account is locked, disabled, expired, or must change its password.
  accountUnusable,

  /// No share by that name exists on the server.
  shareNotFound,

  /// The path does not exist.
  notFound,

  /// The target already exists and the caller asked not to overwrite.
  alreadyExists,

  /// A directory could not be removed because it still has entries.
  directoryNotEmpty,

  /// The server or the share is out of space.
  noSpace,

  /// The file or directory is locked by another client.
  sharingViolation,

  /// The share or file is read-only.
  readOnly,

  /// The server returned a DFS referral, which v1 does not follow.
  dfsReferralNotSupported,

  /// The request timed out.
  timeout,

  /// The connection dropped and could not be re-established in time.
  connectionLost,

  /// The platform denied access to the local network (iOS prompt, or
  /// `ACCESS_LOCAL_NETWORK` on Android 17+).
  localNetworkDenied,

  /// The operation was cancelled.
  cancelled,

  /// Anything not recognised.
  unknown;

  /// Whether retrying the same request unchanged could plausibly work.
  bool get isRetryable => switch (this) {
        timeout ||
        connectionLost ||
        sharingViolation ||
        hostUnreachable =>
          true,
        _ => false,
      };

  /// Whether the user must supply different credentials to get further.
  bool get needsCredentials => switch (this) {
        authenticationFailed || guestDisabled || accountUnusable => true,
        _ => false,
      };
}

/// An SMB operation failed.
final class SmbFailure extends Failure {
  /// Creates an SMB failure of [kind].
  const new({
    required this.kind,
    required super.message,
    this.step,
    this.ntStatus,
    super.technicalDetail,
    super.cause,
  }) : super(isRetryable: false);

  /// Creates an SMB failure whose retryability follows [kind].
  factory of(
    SmbFailureKind kind, {
    ConnectionStep? step,
    String? ntStatus,
    String? technicalDetail,
    Object? cause,
  }) =>
      SmbFailure._retryable(
        kind: kind,
        message: _defaultMessage(kind),
        step: step,
        ntStatus: ntStatus,
        technicalDetail: technicalDetail,
        cause: cause,
        isRetryable: kind.isRetryable,
      );

  const new _retryable({
    required this.kind,
    required super.message,
    required super.isRetryable,
    this.step,
    this.ntStatus,
    super.technicalDetail,
    super.cause,
  });

  /// What kind of failure this is.
  final SmbFailureKind kind;

  /// Which stage of connecting failed, when the failure came from one.
  final ConnectionStep? step;

  /// The server's NT status name, for the details expander. Never a path.
  final String? ntStatus;

  /// The fallback English message for [kind]. The UI prefers an ARB string.
  static String _defaultMessage(SmbFailureKind kind) => switch (kind) {
        SmbFailureKind.hostNotFound => "Can't find that host",
        SmbFailureKind.hostUnreachable => "Can't reach that host",
        SmbFailureKind.dialectUnsupported =>
          'That server only speaks SMB1, which this app refuses',
        SmbFailureKind.signingRequired =>
          'That server requires SMB signing',
        SmbFailureKind.guestDisabled =>
          'Guest access is disabled on that server',
        SmbFailureKind.authenticationFailed =>
          'Wrong user name or password',
        SmbFailureKind.accessDenied =>
          "That account isn't allowed to do this",
        SmbFailureKind.accountUnusable =>
          'That account cannot sign in right now',
        SmbFailureKind.shareNotFound => 'No share by that name',
        SmbFailureKind.notFound => "That file or folder doesn't exist",
        SmbFailureKind.alreadyExists => 'Something by that name exists',
        SmbFailureKind.directoryNotEmpty => 'That folder is not empty',
        SmbFailureKind.noSpace => 'The server is out of space',
        SmbFailureKind.sharingViolation =>
          'Another program is using that file',
        SmbFailureKind.readOnly => 'That share is read-only',
        SmbFailureKind.dfsReferralNotSupported =>
          'That share is a DFS namespace, which this app does not support',
        SmbFailureKind.timeout => 'The server stopped responding',
        SmbFailureKind.connectionLost => 'The connection dropped',
        SmbFailureKind.localNetworkDenied =>
          'This app may not reach the local network',
        SmbFailureKind.cancelled => 'Cancelled',
        SmbFailureKind.unknown => 'The server reported an error',
      };

  @override
  String toString() {
    final buffer = StringBuffer('SmbFailure(${kind.name}');
    if (step != null) buffer.write(', step: ${step!.name}');
    if (ntStatus != null) buffer.write(', status: $ntStatus');
    return (buffer..write(')')).toString();
  }
}

/// Translates NT status codes into an [SmbFailureKind].
///
/// libsmb2 surfaces the server's status as a name such as
/// `STATUS_LOGON_FAILURE`, sometimes with the `NT_` prefix or as a bare
/// number, so all three spellings are accepted.
abstract final class NtStatus {
  /// Every status this app maps, by canonical name.
  static const Map<String, SmbFailureKind> byName = {
    'STATUS_SUCCESS': SmbFailureKind.unknown,
    // Authentication and authorisation.
    'STATUS_LOGON_FAILURE': SmbFailureKind.authenticationFailed,
    'STATUS_WRONG_PASSWORD': SmbFailureKind.authenticationFailed,
    'STATUS_NO_SUCH_USER': SmbFailureKind.authenticationFailed,
    'STATUS_ACCESS_DENIED': SmbFailureKind.accessDenied,
    'STATUS_ACCOUNT_DISABLED': SmbFailureKind.accountUnusable,
    'STATUS_ACCOUNT_LOCKED_OUT': SmbFailureKind.accountUnusable,
    'STATUS_ACCOUNT_EXPIRED': SmbFailureKind.accountUnusable,
    'STATUS_PASSWORD_EXPIRED': SmbFailureKind.accountUnusable,
    'STATUS_PASSWORD_MUST_CHANGE': SmbFailureKind.accountUnusable,
    'STATUS_LOGON_TYPE_NOT_GRANTED': SmbFailureKind.accessDenied,
    'STATUS_INVALID_LOGON_HOURS': SmbFailureKind.accountUnusable,
    'STATUS_INVALID_WORKSTATION': SmbFailureKind.accessDenied,
    // Guest refused: Windows 11 Pro 24H2 disables insecure guest logons.
    'STATUS_ACCOUNT_RESTRICTION': SmbFailureKind.guestDisabled,
    'STATUS_NOLOGON_WORKSTATION_TRUST_ACCOUNT':
        SmbFailureKind.guestDisabled,
    // Signing: Windows 11 24H2 Pro/Enterprise/Education require it.
    'STATUS_INVALID_SIGNATURE': SmbFailureKind.signingRequired,
    'STATUS_ACCESS_VIOLATION_SIGNING': SmbFailureKind.signingRequired,
    // Shares and paths.
    'STATUS_BAD_NETWORK_NAME': SmbFailureKind.shareNotFound,
    'STATUS_BAD_NETWORK_PATH': SmbFailureKind.shareNotFound,
    'STATUS_NETWORK_NAME_DELETED': SmbFailureKind.shareNotFound,
    'STATUS_OBJECT_NAME_NOT_FOUND': SmbFailureKind.notFound,
    'STATUS_OBJECT_PATH_NOT_FOUND': SmbFailureKind.notFound,
    'STATUS_NO_SUCH_FILE': SmbFailureKind.notFound,
    'STATUS_OBJECT_NAME_COLLISION': SmbFailureKind.alreadyExists,
    'STATUS_OBJECT_NAME_INVALID': SmbFailureKind.notFound,
    'STATUS_OBJECT_PATH_SYNTAX_BAD': SmbFailureKind.notFound,
    'STATUS_DIRECTORY_NOT_EMPTY': SmbFailureKind.directoryNotEmpty,
    'STATUS_NOT_A_DIRECTORY': SmbFailureKind.notFound,
    'STATUS_FILE_IS_A_DIRECTORY': SmbFailureKind.notFound,
    // Storage and locking.
    'STATUS_DISK_FULL': SmbFailureKind.noSpace,
    'STATUS_QUOTA_EXCEEDED': SmbFailureKind.noSpace,
    'STATUS_SHARING_VIOLATION': SmbFailureKind.sharingViolation,
    'STATUS_LOCK_NOT_GRANTED': SmbFailureKind.sharingViolation,
    'STATUS_FILE_LOCK_CONFLICT': SmbFailureKind.sharingViolation,
    'STATUS_MEDIA_WRITE_PROTECTED': SmbFailureKind.readOnly,
    'STATUS_ACCESS_DENIED_READ_ONLY': SmbFailureKind.readOnly,
    // Dialect and protocol.
    'STATUS_NOT_SUPPORTED': SmbFailureKind.dialectUnsupported,
    'STATUS_INVALID_DEVICE_REQUEST': SmbFailureKind.dialectUnsupported,
    'STATUS_SMB_BAD_UID': SmbFailureKind.connectionLost,
    'STATUS_USER_SESSION_DELETED': SmbFailureKind.connectionLost,
    'STATUS_CONNECTION_RESET': SmbFailureKind.connectionLost,
    'STATUS_CONNECTION_DISCONNECTED': SmbFailureKind.connectionLost,
    'STATUS_CONNECTION_ABORTED': SmbFailureKind.connectionLost,
    'STATUS_PIPE_BROKEN': SmbFailureKind.connectionLost,
    'STATUS_IO_TIMEOUT': SmbFailureKind.timeout,
    'STATUS_NETWORK_UNREACHABLE': SmbFailureKind.hostUnreachable,
    'STATUS_HOST_UNREACHABLE': SmbFailureKind.hostUnreachable,
    'STATUS_BAD_NETWORK_RESPONSE': SmbFailureKind.connectionLost,
    // DFS.
    'STATUS_PATH_NOT_COVERED': SmbFailureKind.dfsReferralNotSupported,
    'STATUS_DFS_UNAVAILABLE': SmbFailureKind.dfsReferralNotSupported,
    'STATUS_NOT_FOUND_DFS': SmbFailureKind.dfsReferralNotSupported,
    'STATUS_CANCELLED': SmbFailureKind.cancelled,
  };

  /// The numeric NT status values this app recognises.
  ///
  /// libsmb2 reports a status it has no name for as a bare number, so the
  /// ones that matter are listed here too.
  static const Map<int, SmbFailureKind> byCode = {
    0xC000006D: SmbFailureKind.authenticationFailed, // LOGON_FAILURE
    0xC000006E: SmbFailureKind.accountUnusable, // ACCOUNT_RESTRICTION
    0xC0000022: SmbFailureKind.accessDenied, // ACCESS_DENIED
    0xC0000008: SmbFailureKind.connectionLost, // INVALID_HANDLE
    0xC00000CC: SmbFailureKind.shareNotFound, // BAD_NETWORK_NAME
    0xC0000034: SmbFailureKind.notFound, // OBJECT_NAME_NOT_FOUND
    0xC000003A: SmbFailureKind.notFound, // OBJECT_PATH_NOT_FOUND
    0xC0000035: SmbFailureKind.alreadyExists, // OBJECT_NAME_COLLISION
    0xC0000101: SmbFailureKind.directoryNotEmpty, // DIRECTORY_NOT_EMPTY
    0xC000007F: SmbFailureKind.noSpace, // DISK_FULL
    0xC0000043: SmbFailureKind.sharingViolation, // SHARING_VIOLATION
    0xC000A000: SmbFailureKind.signingRequired, // INVALID_SIGNATURE
    0xC00000B5: SmbFailureKind.timeout, // IO_TIMEOUT
    0xC000013C: SmbFailureKind.connectionLost, // CONNECTION_RESET
    0xC0000257: SmbFailureKind.dfsReferralNotSupported, // PATH_NOT_COVERED
    0xC0000120: SmbFailureKind.cancelled, // CANCELLED
  };

  /// Canonicalises [raw] to the `STATUS_...` spelling used by [byName].
  static String canonicalName(String raw) {
    var name = raw.trim().toUpperCase().replaceAll('-', '_');
    if (name.startsWith('NT_STATUS_')) {
      name = name.substring('NT_'.length);
    }
    if (!name.startsWith('STATUS_') && name.isNotEmpty) {
      name = 'STATUS_$name';
    }
    return name;
  }

  /// The failure kind for an NT status given as a name or a number.
  ///
  /// Returns [SmbFailureKind.unknown] for anything unrecognised, so that an
  /// unmapped status still produces a usable error rather than an exception.
  static SmbFailureKind kindOf(String raw) {
    final trimmed = raw.trim();
    final numeric = _parseStatusNumber(trimmed);
    if (numeric != null) {
      final byNumber = byCode[numeric];
      if (byNumber != null) return byNumber;
    }
    return byName[canonicalName(trimmed)] ?? SmbFailureKind.unknown;
  }

  static int? _parseStatusNumber(String raw) {
    final hex = RegExp(r'^(?:0[xX])?([0-9a-fA-F]{8})$').firstMatch(raw);
    if (hex != null) return int.tryParse(hex.group(1)!, radix: 16);
    return null;
  }

  /// Builds an [SmbFailure] from an NT status reported during [step].
  static SmbFailure toFailure(
    String raw, {
    ConnectionStep? step,
    String? technicalDetail,
    Object? cause,
  }) {
    final kind = kindOf(raw);
    return SmbFailure.of(
      kind,
      step: step,
      ntStatus: canonicalName(raw),
      technicalDetail: technicalDetail,
      cause: cause,
    );
  }
}

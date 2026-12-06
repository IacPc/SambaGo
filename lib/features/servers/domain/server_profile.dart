/// The saved-server model and the rules for turning one into a connection.
library;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

part 'server_profile.freezed.dart';

/// A server the user has saved, with everything needed to connect except the
/// password.
///
/// The password is deliberately absent. It lives in
/// `CredentialStore` keyed by [id], so that a profile can be held in memory,
/// passed between layers, logged and persisted without any risk of carrying a
/// credential with it (section 5).
@freezed
abstract class ServerProfile with _$ServerProfile {
  /// Creates a profile.
  const factory({
    required String id,
    required String displayName,
    required String host,
    @Default(SmbTarget.defaultPort) int port,
    String? domain,
    String? username,
    @Default(false) bool useGuest,
    String? defaultShare,
    @Default(SmbDialect.smb2) SmbDialect minimumDialect,
    @Default(true) bool signing,
    @Default(false) bool encryption,
    @Default(false) bool showAdministrativeShares,
    @Default(0) int sortOrder,
  }) = _ServerProfile;

  /// A new, empty profile with [id], for the "add server" form.
  factory blank(String id) => ServerProfile(id: id, displayName: '', host: '');
}

/// Connection-shaped views of a [ServerProfile].
extension ServerProfileTargets on ServerProfile {
  /// The security options this profile asks for.
  SmbSecurityOptions get security => SmbSecurityOptions(
    minimumDialect: minimumDialect,
    signing: signing,
    encryption: encryption,
  );

  /// A target for [share] on this server, with [password] when one is known.
  ///
  /// Guest profiles pass no credentials at all: [SmbTarget] treats a guest
  /// target as anonymous and, per ADR 0007, does not require signing for it.
  SmbTarget target({required String share, String? password}) => SmbTarget(
    host: host,
    share: share,
    port: port,
    username: useGuest ? null : _blankToNull(username),
    password: useGuest ? null : password,
    domain: _blankToNull(domain),
    useGuest: useGuest,
    security: security,
  );

  /// A target for probing the server itself rather than one of its shares.
  ///
  /// Share enumeration and a reachability test both need a session but no
  /// particular share. `IPC$` is the share every SMB server exposes for
  /// exactly this purpose, and it is what the library's own share-listing
  /// call attaches to.
  SmbTarget probeTarget({String? password}) =>
      target(share: _probeShare, password: password);

  /// The share a "test connection" should attach to.
  ///
  /// A profile with a default share tests *that*, because a server which
  /// accepts a session but refuses the one share the user cares about has
  /// not, in any sense the user recognises, passed a connection test.
  String get shareToTest => _blankToNull(defaultShare) ?? _probeShare;

  /// Whether this profile has enough filled in to attempt a connection.
  bool get isConnectable =>
      host.trim().isNotEmpty &&
      port > 0 &&
      port <= 65535 &&
      (useGuest || _blankToNull(username) != null);

  /// The label to show when [displayName] has been left empty.
  String get effectiveName =>
      displayName.trim().isEmpty ? host.trim() : displayName.trim();
}

/// `IPC$` is present on every SMB server and is what share enumeration uses.
const _probeShare = r'IPC$';

/// Treats an empty or whitespace-only field as absent.
///
/// A text field yields `''` rather than `null` when cleared, and `''` is a
/// meaningfully different thing to send as a username or a domain than
/// "nothing" -- the first authenticates as the empty user, the second lets
/// the library decide. The form has no way to express the first, so every
/// blank is normalised to absent here instead of at each call site.
String? _blankToNull(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Validation for the server form, independent of any widget.
///
/// Kept out of the UI so that it can be unit-tested without pumping a widget,
/// and so that the same rules apply to a profile arriving from anywhere else.
abstract final class ServerProfileValidator {
  /// Why [host] is unacceptable, or `null` when it is fine.
  ///
  /// Deliberately permissive about *shape*: hostnames, `.local` mDNS names,
  /// IPv4 and bracketed or bare IPv6 literals are all valid here, and telling
  /// them apart is the resolver's job, not the form's. What it does reject is
  /// input that cannot be a host at all, and -- importantly -- a host with a
  /// port or a scheme glued to it, because those are separate fields and
  /// silently ignoring them would connect somewhere the user did not ask for.
  static HostProblem? host(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return HostProblem.empty;
    if (trimmed.contains('://')) return HostProblem.hasScheme;
    if (trimmed.contains(r'\') || trimmed.contains('/')) {
      return HostProblem.hasPath;
    }
    if (trimmed.contains(' ')) return HostProblem.hasSpace;
    // A bare IPv6 literal contains colons of its own, so a port can only be
    // detected after the bracketed form is accounted for.
    if (!trimmed.startsWith('[') && _looksLikeHostWithPort(trimmed)) {
      return HostProblem.hasPort;
    }
    return null;
  }

  /// Whether [value] is `host:port` rather than a bare IPv6 literal.
  static bool _looksLikeHostWithPort(String value) {
    final colon = value.indexOf(':');
    if (colon < 0) return false;
    // Two or more colons means IPv6, which is a host and not a port suffix.
    if (value.indexOf(':', colon + 1) >= 0) return false;
    final suffix = value.substring(colon + 1);
    return suffix.isNotEmpty && int.tryParse(suffix) != null;
  }

  /// Why [value] is not a usable port, or `null` when it is.
  static PortProblem? port(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null; // falls back to 445
    final parsed = int.tryParse(trimmed);
    if (parsed == null) return PortProblem.notANumber;
    if (parsed < 1 || parsed > 65535) return PortProblem.outOfRange;
    return null;
  }

  /// Why [value] is not a usable share name, or `null` when it is.
  ///
  /// The default share is optional, so blank is valid.
  static ShareProblem? share(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('/') || trimmed.contains(r'\')) {
      return ShareProblem.hasSeparator;
    }
    if (SmbPath.firstForbiddenCharacter(trimmed) != null) {
      return ShareProblem.illegalCharacter;
    }
    return null;
  }

  /// Whether a username is required and missing.
  static bool needsUsername({
    required bool useGuest,
    required String username,
  }) => !useGuest && username.trim().isEmpty;
}

/// What is wrong with a host field.
enum HostProblem {
  /// Nothing was entered.
  empty,

  /// The value carries a `scheme://` prefix.
  hasScheme,

  /// The value carries a path or a UNC share.
  hasPath,

  /// The value contains a space.
  hasSpace,

  /// The value carries a `:port` suffix, which belongs in the port field.
  hasPort,
}

/// What is wrong with a port field.
enum PortProblem {
  /// The value is not an integer.
  notANumber,

  /// The value is outside 1-65535.
  outOfRange,
}

/// What is wrong with a share-name field.
enum ShareProblem {
  /// The value contains a path separator.
  hasSeparator,

  /// The value contains a character SMB cannot express in a name.
  illegalCharacter,
}

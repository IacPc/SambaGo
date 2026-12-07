/// The only seam between this app and an SMB implementation.
///
/// Section 3.4 requires that swapping `dart_smb2` for a native implementation
/// (Android `smbj`, iOS `AMSMB2`) change nothing but the class that implements
/// this interface. So nothing here mentions the library's types: cancellation
/// is a [CancelToken], failures are [SmbFailure]s, and no method throws.
library;

import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';

/// The lowest SMB dialect a connection may negotiate.
///
/// SMB1 is absent on purpose: section 2 lists it as a non-goal and section 5
/// requires it be refused.
enum SmbDialect {
  /// SMB 2.0.2 and later. The default.
  smb2,

  /// SMB 3.0 and later only, for users who want to require modern security.
  smb3;

  /// A stable string for persistence.
  String get wireName => switch (this) {
    SmbDialect.smb2 => '2.0.2+',
    SmbDialect.smb3 => '3.0+',
  };
}

/// The security posture for a connection.
@immutable
final class SmbSecurityOptions {
  /// Creates security options. Signing is on by default, per section 5.
  const new({
    this.minimumDialect = SmbDialect.smb2,
    this.signing = true,
    this.encryption = false,
  });

  /// The lowest dialect to accept.
  final SmbDialect minimumDialect;

  /// Whether to sign the session. On by default.
  final bool signing;

  /// Whether to require SMB3 encryption (libsmb2 calls this "seal").
  final bool encryption;

  /// A copy with the given fields replaced.
  SmbSecurityOptions copyWith({
    SmbDialect? minimumDialect,
    bool? signing,
    bool? encryption,
  }) => SmbSecurityOptions(
    minimumDialect: minimumDialect ?? this.minimumDialect,
    signing: signing ?? this.signing,
    encryption: encryption ?? this.encryption,
  );

  @override
  bool operator ==(Object other) =>
      other is SmbSecurityOptions &&
      other.minimumDialect == minimumDialect &&
      other.signing == signing &&
      other.encryption == encryption;

  @override
  int get hashCode => Object.hash(minimumDialect, signing, encryption);

  @override
  String toString() =>
      'SmbSecurityOptions(${minimumDialect.wireName}, '
      'signing: $signing, encryption: $encryption)';
}

/// Everything needed to open one connection to one share.
///
/// [password] is held in memory only for as long as a pool needs it. It is
/// excluded from [toString] so that a target can be logged safely, and it is
/// registered with the secret registry by whoever reads it out of secure
/// storage.
@immutable
final class SmbTarget {
  /// Creates a connection target.
  const new({
    required this.host,
    required this.share,
    this.port = defaultPort,
    this.username,
    this.password,
    this.domain,
    this.useGuest = false,
    this.security = const SmbSecurityOptions(),
  });

  /// The IANA port for SMB over TCP.
  static const defaultPort = 445;

  /// An IPv4 or IPv6 address, a hostname, or an mDNS `.local` name.
  final String host;

  /// The share to attach to.
  final String share;

  /// The TCP port, normally [defaultPort].
  final int port;

  /// The user to authenticate as, or `null` when [useGuest] is set.
  final String? username;

  /// The password. Never logged, never put in a URL or an intent.
  final String? password;

  /// The domain or workgroup, when the server wants one.
  final String? domain;

  /// Whether to connect as guest.
  ///
  /// Section 5 requires a one-time warning when this is used, and section 4.1
  /// requires a distinct message when a server refuses it.
  final bool useGuest;

  /// The security posture for this connection.
  final SmbSecurityOptions security;

  /// Whether this target can require SMB signing.
  ///
  /// [SmbSecurityOptions.signing] is on by default, as section 5 requires, but
  /// it cannot apply to a guest session. An anonymous session has no session
  /// key, so there is nothing to compute a signature with: requiring signing
  /// does not yield an unsigned session, it yields no session at all. Measured
  /// against Samba in M0, the server answered "Signing required by server" and
  /// the tree connect failed with ACCESS_DENIED -- which looked exactly like a
  /// permissions problem and was not one.
  ///
  /// Returning `false` here drops only *this client's* demand. The server's
  /// own requirement is untouched and still enforced, which is why a guest
  /// session against a signing-mandatory server is still refused. Section
  /// 4.2's one-time guest warning is what tells the user that a guest session
  /// is both unauthenticated and unsigned.
  bool get signingRequired => !useGuest && security.signing;

  /// A key identifying the (server, share) pair this target connects to.
  ///
  /// Section 3.4 keeps one pool per pair; this is that pool's identity. It
  /// deliberately excludes credentials so that editing a password reuses the
  /// same pool slot rather than leaking a second pool.
  String get poolKey => '$host:$port/${SmbPath.normalizeName(share)}';

  /// A copy with the given fields replaced.
  SmbTarget copyWith({
    String? host,
    String? share,
    int? port,
    String? username,
    String? password,
    String? domain,
    bool? useGuest,
    SmbSecurityOptions? security,
  }) => SmbTarget(
    host: host ?? this.host,
    share: share ?? this.share,
    port: port ?? this.port,
    username: username ?? this.username,
    password: password ?? this.password,
    domain: domain ?? this.domain,
    useGuest: useGuest ?? this.useGuest,
    security: security ?? this.security,
  );

  @override
  String toString() =>
      'SmbTarget($host:$port/$share, '
      'user: ${useGuest ? 'guest' : username ?? '<none>'}, '
      'password: ${password == null ? '<none>' : '<redacted>'})';
}

/// What to do when an upload's destination already exists.
enum ConflictPolicy {
  /// Replace the existing file.
  overwrite,

  /// Write alongside it as `name (1).ext`.
  keepBoth,

  /// Leave the existing file and report the item as skipped.
  skip,

  /// Fail with [SmbFailureKind.alreadyExists] and let the caller ask.
  fail;

  /// The stable string stored in the database.
  ///
  /// A name rather than the enum index, for the reason given on
  /// `TransferDirection.wireName`: an index is a promise about declaration
  /// order that a later edit would quietly break. A queued upload outlives
  /// the process, so the policy the user chose has to be stored.
  String get wireName => switch (this) {
    ConflictPolicy.overwrite => 'overwrite',
    ConflictPolicy.keepBoth => 'keep_both',
    ConflictPolicy.skip => 'skip',
    ConflictPolicy.fail => 'fail',
  };

  /// Parses [value], or returns `null` when this build does not know it.
  static ConflictPolicy? fromWire(String value) => switch (value) {
    'overwrite' => ConflictPolicy.overwrite,
    'keep_both' => ConflictPolicy.keepBoth,
    'skip' => ConflictPolicy.skip,
    'fail' => ConflictPolicy.fail,
    _ => null,
  };

  /// Whether this policy settles the collision without asking the user.
  ///
  /// [ConflictPolicy.fail] is the only one that does not: it is how an
  /// upload reports a collision back so the UI can offer the dialog section
  /// 4.3 requires.
  bool get isDecided => this != ConflictPolicy.fail;
}

/// What an `upload` did.
///
/// A class rather than a bare [SmbPath] because [ConflictPolicy.skip] and a
/// clean write both end at the path that was asked for, and the caller has no
/// other way to tell them apart -- section 4.3 requires that a skip be
/// *reported* as one, not counted as a successful transfer of zero bytes.
@immutable
final class UploadReceipt {
  /// Creates a receipt.
  const new({required this.path, required this.skipped, this.replaced = false});

  /// A receipt for bytes written to [path], over nothing.
  const new written(SmbPath path) : this(path: path, skipped: false);

  /// A receipt for bytes written to [path], over a file that was there.
  const new replacedFile(SmbPath path)
    : this(path: path, skipped: false, replaced: true);

  /// A receipt for a file left alone at [path].
  const new skipped(SmbPath path) : this(path: path, skipped: true);

  /// Where the bytes went, or what was left alone.
  final SmbPath path;

  /// Whether the destination already existed and the policy was to leave it.
  final bool skipped;

  /// Whether a file at [path] was replaced.
  ///
  /// Only [ConflictPolicy.overwrite] permits it. Recorded because the
  /// alternative is for the caller to guess from the policy, and a UI that
  /// says "replaced" when nothing was there is simply wrong.
  final bool replaced;

  @override
  bool operator ==(Object other) =>
      other is UploadReceipt &&
      other.path == path &&
      other.skipped == skipped &&
      other.replaced == replaced;

  @override
  int get hashCode => Object.hash(path, skipped, replaced);

  @override
  String toString() {
    final what = skipped
        ? 'skipped'
        : replaced
        ? 'replaced'
        : 'wrote';
    return 'UploadReceipt($what ${path.display})';
  }
}

/// How far "Test connection" got, and why it stopped.
@immutable
final class ConnectionReport {
  /// Creates a report of a successful test.
  const new success({
    required this.negotiatedDialect,
    required this.signed,
    required this.encrypted,
    required this.elapsed,
  }) : failure = null,
       reachedStep = ConnectionStep.treeConnect;

  /// Creates a report of a test that failed at [reachedStep].
  const new failed({
    required this.reachedStep,
    required this.failure,
    required this.elapsed,
  }) : negotiatedDialect = null,
       signed = false,
       encrypted = false;

  /// The last step that was attempted.
  final ConnectionStep reachedStep;

  /// Why the test stopped, or `null` when it succeeded.
  final SmbFailure? failure;

  /// The dialect the server agreed to, such as `3.1.1`.
  final String? negotiatedDialect;

  /// Whether the session ended up signed.
  final bool signed;

  /// Whether the session ended up encrypted.
  final bool encrypted;

  /// How long the test took, for the diagnostics screen.
  final Duration elapsed;

  /// Whether every step succeeded.
  bool get isSuccess => failure == null;

  @override
  String toString() => isSuccess
      ? 'ConnectionReport(ok, dialect: $negotiatedDialect, '
            'signed: $signed, encrypted: $encrypted)'
      : 'ConnectionReport(failed at ${reachedStep.name}: $failure)';
}

/// Progress of a byte-moving operation.
typedef ProgressCallback = void Function(int bytesDone, int bytesTotal);

/// Reads and writes one SMB share.
///
/// Every method returns a [Result] rather than throwing, and every method that
/// can take more than a few milliseconds accepts a [CancelToken].
///
/// Implementations are expected to be safe to call from any isolate, because
/// the background host (section 3.3) and the UI both use one.
abstract interface class SmbRepository {
  /// Tries each stage of connecting to [target] and reports how far it got.
  ///
  /// Unlike every other method this never returns an [Err]: a failed
  /// connection is a successful test with a [ConnectionReport.failed] result.
  Future<ConnectionReport> testConnection(
    SmbTarget target, {
    CancelToken? cancel,
  });

  /// Lists the shares [target]'s server advertises.
  ///
  /// [SmbTarget.share] is ignored. A server that denies enumeration produces
  /// [SmbFailureKind.accessDenied], and section 4.2 then lets the user type a
  /// share name instead.
  Future<Result<List<SmbShare>>> listShares(
    SmbTarget target, {
    CancelToken? cancel,
  });

  /// Lists the entries of [path] within the connected share.
  Future<Result<List<SmbEntry>>> listDirectory(
    SmbPath path, {
    CancelToken? cancel,
  });

  /// Reads the metadata of one path.
  Future<Result<SmbStat>> stat(SmbPath path, {CancelToken? cancel});

  /// How much space the share has.
  Future<Result<SmbShareSpace>> shareSpace({CancelToken? cancel});

  /// Streams [length] bytes of [path] starting at [offset].
  ///
  /// A `null` [length] reads to the end of the file. The stream must stop
  /// issuing SMB reads promptly when [cancel] fires or when the subscription
  /// is cancelled -- the streaming server depends on it (section 4.4.1).
  ///
  /// Errors are delivered as a [SmbFailure] on the stream's error channel,
  /// which is the one place a failure does not travel in a [Result]: a stream
  /// that has already emitted bytes cannot retroactively become an [Err].
  Stream<Uint8List> openRead(
    SmbPath path, {
    int offset = 0,
    int? length,
    CancelToken? cancel,
  });

  /// Reads [path] whole. For small files only; large ones stream or download.
  Future<Result<Uint8List>> readAll(SmbPath path, {CancelToken? cancel});

  /// Copies [remote] to the local file at [localPath].
  ///
  /// Implementations write to a temporary name and rename on completion, so a
  /// cancelled or failed download never leaves a plausible-looking file.
  /// Returns the number of bytes written.
  Future<Result<int>> download(
    SmbPath remote,
    String localPath, {
    ProgressCallback? onProgress,
    CancelToken? cancel,
  });

  /// Copies the local file at [localPath] to [remote].
  ///
  /// Implementations upload to a hidden temporary name and rename into place,
  /// per section 4.3. The receipt names the path actually written, which
  /// differs from [remote] when [conflict] is [ConflictPolicy.keepBoth], and
  /// says whether anything was written at all.
  Future<Result<UploadReceipt>> upload(
    String localPath,
    SmbPath remote, {
    ConflictPolicy conflict = ConflictPolicy.fail,
    ProgressCallback? onProgress,
    CancelToken? cancel,
  });

  /// Creates the directory [path], and its parents when [recursive].
  Future<Result<void>> mkdir(
    SmbPath path, {
    bool recursive = false,
    CancelToken? cancel,
  });

  /// Renames or moves [from] to [to].
  ///
  /// `rename` is not retried after a reconnect, so implementations must `stat`
  /// the target to find out what actually happened before reporting a result
  /// (section 3.4).
  Future<Result<void>> rename(
    SmbPath from,
    SmbPath to, {
    bool overwrite = false,
    CancelToken? cancel,
  });

  /// Deletes [path]; a directory only when [recursive].
  ///
  /// Like `rename`, not safe to retry blindly after a reconnect.
  Future<Result<void>> delete(
    SmbPath path, {
    bool recursive = false,
    CancelToken? cancel,
  });

  /// Whether [path] exists.
  Future<Result<bool>> exists(SmbPath path, {CancelToken? cancel});

  /// Closes every connection this repository holds.
  ///
  /// Safe to call more than once. Must not throw even if the network is gone.
  Future<void> disconnect();
}

/// The `dart_smb2` implementation of [SmbRepository].
///
/// This is the only file in the app that imports `dart_smb2`. Everything the
/// library does differently from the rest of the app is reconciled here:
///
/// * Its `Smb2Exception` becomes an [SmbFailure].
/// * Its `Smb2CancelToken` is driven by the app's [CancelToken].
/// * `mkdir`, `rename`, `deleteFile` and `rmdir` are not retried after a
///   reconnect, so each one re-checks the target before reporting a result
///   (section 3.4).
/// * Handles are closed in a `finally`, because an unclosed handle is only
///   freed when the Dart object is collected.
///
/// Verified against `dart_smb2` 0.5.2 by reading the package's own source;
/// see `docs/decisions/0002-smb-library.md` for what was checked.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:dart_smb2/dart_smb2.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/conflict_naming.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Reads and writes one SMB share through a `dart_smb2` worker pool.
///
/// One instance owns one pool, which owns one connection per worker to one
/// (server, share) pair. Connecting is lazy: the pool is created by the first
/// call that needs it and dropped again after [idleTimeout] with no calls.
class DartSmb2Repository implements SmbRepository {
  /// Creates a repository for [target].
  new({
    required this.target,
    this.workers = 4,
    this.interactiveWorkers = 1,
    this.chunkSize = defaultChunkSize,
    this.idleTimeout = const Duration(minutes: 2),
    this.requestTimeout = const Duration(seconds: 30),
    this.connectDeadline = const Duration(seconds: 30),
    this.pipelined = true,
  });

  /// The default read chunk size.
  ///
  /// Section 3.4 asks for 1-4 MiB; 1 MiB is the floor of that range and is
  /// also what `dart_smb2`'s pipelined mode keeps in flight, so a chunk maps
  /// to one pipeline window rather than straddling two.
  static const int defaultChunkSize = 1024 * 1024;

  static final Logger _log = Logger('smb.dart_smb2');

  /// Which server and share this repository talks to.
  final SmbTarget target;

  /// How many worker isolates, and therefore connections, the pool holds.
  final int workers;

  /// How many of [workers] are reserved for short calls such as `stat`.
  ///
  /// Without a reserved worker a `stat` issued while a transfer is running
  /// queues behind a whole chunk, which makes the browser feel stalled during
  /// a download.
  final int interactiveWorkers;

  /// How many bytes each read asks the server for.
  final int chunkSize;

  /// How long the pool may sit unused before it is disconnected.
  final Duration idleTimeout;

  /// Per-request timeout handed to the library.
  final Duration requestTimeout;

  /// How long a connect may take before it is abandoned as a timeout.
  ///
  /// [requestTimeout] is libsmb2's, and covers a request it has sent. It does
  /// not cover everything that happens before one: name resolution is a
  /// blocking native call, and a connect on a link that has just changed can
  /// sit in it for as long as the OS lets it. This is the app's own bound, and
  /// it is what turns "connecting..." forever into a failure the queue can
  /// show and retry (QD-15). The native call itself cannot be interrupted, so
  /// a pool that finally connects after the deadline is disconnected at once
  /// rather than leaked.
  final Duration connectDeadline;

  /// Whether to use the library's pipelined mode.
  ///
  /// Pipelining is what makes SMB fast (section 3.4: never loop over small
  /// sequential reads), and it is experimental in 0.5.2, so it is a flag that
  /// M0's throughput measurements can turn off for comparison.
  final bool pipelined;

  Smb2Pool? _pool;
  Future<Smb2Pool>? _connecting;
  Timer? _idleTimer;
  var _inFlight = 0;
  var _disposed = false;

  /// Whether a pool is currently connected.
  bool get isConnected => _pool != null;

  // ------------------------------------------------------------- connection

  /// The connected pool, connecting first if necessary.
  ///
  /// Concurrent callers share one in-flight connect rather than racing to
  /// create several pools to the same share.
  ///
  /// A caller that is cancelled stops *waiting*. The connect itself carries on
  /// -- it is a blocking native call and cannot be interrupted -- so other
  /// callers sharing it, and the next attempt, are unaffected.
  Future<Smb2Pool> _ensurePool({CancelToken? cancel}) {
    if (_disposed) {
      throw StateError('DartSmb2Repository used after disconnect()');
    }
    final existing = _pool;
    if (existing != null) return Future.syncValue(existing);
    final connecting = _connecting ??= _connect().whenComplete(
      () => _connecting = null,
    );
    if (cancel == null) return connecting;
    if (cancel.isCancelled) return Future.error(const CancelledException());
    return Future.any<Smb2Pool>([
      connecting,
      cancel.whenCancelled.then<Smb2Pool>(
        (_) => throw const CancelledException(),
      ),
    ]);
  }

  Future<Smb2Pool> _connect() async {
    final security = target.security;
    // Encryption is an SMB3 feature, so requiring it also raises the floor.
    final version =
        security.encryption || security.minimumDialect == SmbDialect.smb3
        ? Smb2Version.any3
        : Smb2Version.any;
    _log.info(
      'connecting to ${Redact.host(target.host)} '
      '(signing: ${target.signingRequired}, seal: ${security.encryption}, '
      'dialect: ${version.name})',
    );
    final attempt = Smb2Pool.connect(
      host: _hostForLibrary(),
      share: target.share,
      user: target.useGuest ? '' : target.username,
      password: target.useGuest ? '' : target.password,
      domain: target.domain,
      workers: workers,
      interactiveWorkers: workers > 1
          ? interactiveWorkers.clamp(0, workers - 1)
          : 0,
      timeout: requestTimeout,
      seal: security.encryption,
      signing: target.signingRequired,
      version: version,
      pipelined: pipelined,
    );
    final Smb2Pool pool;
    try {
      pool = await attempt.timeout(connectDeadline);
    } on TimeoutException {
      _log.warning(
        'connecting to ${Redact.host(target.host)} gave no answer in '
        '${connectDeadline.inSeconds}s; giving up on it',
      );
      // The native connect is still blocked somewhere. Whenever it returns,
      // nobody is waiting for it, so its pool is closed instead of leaked.
      unawaited(
        attempt.then<void>((late) => late.disconnect(), onError: (Object _) {}),
      );
      throw const Smb2Exception(
        'Connecting timed out',
        type: Smb2ErrorType.timeout,
      );
    }
    if (_disposed) {
      // Disconnected while connecting: the caller that wanted this is gone.
      unawaited(pool.disconnect());
      throw const CancelledException();
    }
    _pool = pool;
    return pool;
  }

  /// The host string handed to the library.
  ///
  /// `dart_smb2` 0.5.2 has no `port` parameter: it passes this string straight
  /// to libsmb2's `smb2_connect_share`, which parses a `host:port` suffix
  /// itself. An IPv6 literal must therefore be bracketed before a port is
  /// appended, or the last colon of the address would be read as the
  /// separator. See `docs/decisions/0003-custom-ports.md`.
  String _hostForLibrary() {
    if (target.port == SmbTarget.defaultPort) return target.host;
    final host = target.host;
    final isBareIpv6 = host.contains(':') && !host.startsWith('[');
    return isBareIpv6 ? '[$host]:${target.port}' : '$host:${target.port}';
  }

  /// Runs [body] with a connected pool, mapping every failure to a [Failure].
  Future<Result<T>> _guard<T>(
    Future<T> Function(Smb2Pool pool) body, {
    ConnectionStep? step,
    CancelToken? cancel,
  }) async {
    _idleTimer?.cancel();
    _inFlight++;
    try {
      final pool = await _ensurePool(cancel: cancel);
      return Ok(await body(pool));
    } on Smb2Exception catch (e, st) {
      return Err(_mapException(e, st, step: step));
    } on CancelledException {
      return Err(SmbFailure.of(SmbFailureKind.cancelled));
    } on Object catch (e, st) {
      _log.warning('unexpected SMB error', e, st);
      return Err(UnknownFailure(cause: e));
    } finally {
      _inFlight--;
      _scheduleIdleDisconnect();
    }
  }

  void _scheduleIdleDisconnect() {
    _idleTimer?.cancel();
    if (_inFlight > 0 || _pool == null || _disposed) return;
    if (idleTimeout <= Duration.zero) return;
    _idleTimer = Timer(idleTimeout, () async {
      if (_inFlight > 0 || _disposed) return;
      _log.fine('idle for ${idleTimeout.inSeconds}s, disconnecting');
      final pool = _pool;
      _pool = null;
      await pool?.disconnect();
    });
  }

  // --------------------------------------------------------- error mapping

  /// Turns an [Smb2Exception] into an [SmbFailure].
  ///
  /// The NT status is preferred when the server sent one, because it
  /// distinguishes cases the library's coarser [Smb2ErrorType] merges -- most
  /// importantly `STATUS_INVALID_SIGNATURE` (Windows 11 24H2 requires
  /// signing) and `STATUS_ACCOUNT_RESTRICTION` (guest refused), which both
  /// arrive as [Smb2ErrorType.auth] or [Smb2ErrorType.accessDenied].
  SmbFailure _mapException(
    Smb2Exception e,
    StackTrace st, {
    ConnectionStep? step,
  }) {
    final status = e.ntStatus;
    if (status != null) {
      final byCode = NtStatus.byCode[status];
      if (byCode != null) {
        return SmbFailure.of(
          byCode,
          step: step,
          ntStatus: '0x${status.toRadixString(16).toUpperCase()}',
          technicalDetail: e.type.name,
          cause: e,
        );
      }
    }
    return SmbFailure.of(
      _kindOfErrorType(e.type, step),
      step: step,
      ntStatus: status == null
          ? null
          : '0x${status.toRadixString(16).toUpperCase()}',
      technicalDetail: e.errno == null
          ? e.type.name
          : '${e.type.name} (errno ${e.errno})',
      cause: e,
    );
  }

  /// Maps the library's coarse error type to an app failure kind.
  ///
  /// [step] matters for `Smb2ErrorType.connection`, which the library reports
  /// for every transport problem from "that name does not resolve" through to
  /// "the server hung up mid-session". `Smb2Exception.errno` is null in
  /// practice, so the step is the only thing that distinguishes them -- and it
  /// has to, because section 4.1 requires "can't find that host", "can't
  /// reach that host" and "the connection dropped" to be three different
  /// messages leading to three different remedies:
  ///
  /// * at [ConnectionStep.dns] the name never resolved, so the address is
  ///   wrong or DNS/mDNS is not answering;
  /// * at [ConnectionStep.tcp] the name resolved but no session was ever
  ///   established, so the port is wrong, a firewall is in the way, or file
  ///   sharing is off;
  /// * past that point a session existed and was lost, which is the only case
  ///   where "the connection dropped" is true and where retrying is sensible.
  static SmbFailureKind _kindOfErrorType(
    Smb2ErrorType type, [
    ConnectionStep? step,
  ]) => switch (type) {
    Smb2ErrorType.connection => switch (step) {
      ConnectionStep.dns => SmbFailureKind.hostNotFound,
      ConnectionStep.tcp => SmbFailureKind.hostUnreachable,
      _ => SmbFailureKind.connectionLost,
    },
    Smb2ErrorType.timeout => SmbFailureKind.timeout,
    Smb2ErrorType.auth => SmbFailureKind.authenticationFailed,
    Smb2ErrorType.notFound => SmbFailureKind.notFound,
    Smb2ErrorType.accessDenied => SmbFailureKind.accessDenied,
    Smb2ErrorType.notADirectory => SmbFailureKind.notFound,
    Smb2ErrorType.isADirectory => SmbFailureKind.notFound,
    Smb2ErrorType.alreadyExists => SmbFailureKind.alreadyExists,
    Smb2ErrorType.notEmpty => SmbFailureKind.directoryNotEmpty,
    Smb2ErrorType.inUse => SmbFailureKind.sharingViolation,
    Smb2ErrorType.diskFull => SmbFailureKind.noSpace,
    Smb2ErrorType.io => SmbFailureKind.unknown,
    Smb2ErrorType.invalidParam => SmbFailureKind.unknown,
    Smb2ErrorType.notSupported => SmbFailureKind.dialectUnsupported,
    Smb2ErrorType.state => SmbFailureKind.connectionLost,
    Smb2ErrorType.cancelled => SmbFailureKind.cancelled,
    Smb2ErrorType.unknown => SmbFailureKind.unknown,
  };

  /// Bridges an app [CancelToken] to the library's own token.
  ///
  /// The returned record carries a dispose function that unregisters the
  /// listener, so a long-lived app token does not accumulate one listener per
  /// request it outlives.
  static ({Smb2CancelToken token, void Function() dispose}) _bridge(
    CancelToken? cancel,
  ) {
    final libraryToken = Smb2CancelToken();
    if (cancel == null) {
      return (token: libraryToken, dispose: () {});
    }
    if (cancel.isCancelled) {
      libraryToken.cancel();
      return (token: libraryToken, dispose: () {});
    }
    void forward() => libraryToken.cancel();
    cancel.addListener(forward);
    return (token: libraryToken, dispose: () => cancel.removeListener(forward));
  }

  // ------------------------------------------------------------- read paths

  @override
  Future<ConnectionReport> testConnection(
    SmbTarget probe, {
    CancelToken? cancel,
  }) async {
    final watch = Stopwatch()..start();
    final security = probe.security;
    final version =
        security.encryption || security.minimumDialect == SmbDialect.smb3
        ? Smb2Version.any3
        : Smb2Version.any;
    final bridge = _bridge(cancel);
    Smb2Pool? pool;
    try {
      pool = await Smb2Pool.connect(
        host: _hostForProbe(probe),
        share: probe.share,
        user: probe.useGuest ? '' : probe.username,
        password: probe.useGuest ? '' : probe.password,
        domain: probe.domain,
        workers: 1,
        timeout: requestTimeout,
        seal: security.encryption,
        signing: probe.signingRequired,
        version: version,
      );
      // A successful connect already did dialect negotiation, authentication
      // and tree connect; a listing proves the share is really usable.
      await pool.listDirectory('', cancelToken: bridge.token);
      watch.stop();
      return ConnectionReport.success(
        negotiatedDialect: version == Smb2Version.any3 ? '3.x' : '2.x or 3.x',
        signed: probe.signingRequired,
        encrypted: security.encryption,
        elapsed: watch.elapsed,
      );
    } on Smb2Exception catch (e, st) {
      watch.stop();
      final failure = _mapException(e, st, step: _stepOf(e));
      return ConnectionReport.failed(
        reachedStep: failure.step ?? ConnectionStep.tcp,
        failure: failure,
        elapsed: watch.elapsed,
      );
    } on Object catch (e) {
      watch.stop();
      return ConnectionReport.failed(
        reachedStep: ConnectionStep.tcp,
        failure: SmbFailure.of(SmbFailureKind.unknown, cause: e),
        elapsed: watch.elapsed,
      );
    } finally {
      bridge.dispose();
      await pool?.disconnect();
    }
  }

  String _hostForProbe(SmbTarget probe) {
    if (probe.port == SmbTarget.defaultPort) return probe.host;
    final isBareIpv6 = probe.host.contains(':') && !probe.host.startsWith('[');
    return isBareIpv6
        ? '[${probe.host}]:${probe.port}'
        : '${probe.host}:${probe.port}';
  }

  /// Guesses which connection step an exception came from.
  ///
  /// libsmb2 does not label its failures by stage, so this reads the type and
  /// NT status: a name that did not resolve and a refused socket both arrive
  /// as [Smb2ErrorType.connection], and only the message distinguishes them.
  static ConnectionStep _stepOf(Smb2Exception e) {
    final status = e.ntStatus;
    if (status != null) {
      final kind = NtStatus.byCode[status];
      switch (kind) {
        case SmbFailureKind.authenticationFailed:
        case SmbFailureKind.guestDisabled:
        case SmbFailureKind.accountUnusable:
        case SmbFailureKind.signingRequired:
          return ConnectionStep.authentication;
        case SmbFailureKind.shareNotFound:
        case SmbFailureKind.accessDenied:
          return ConnectionStep.treeConnect;
        case SmbFailureKind.dialectUnsupported:
          return ConnectionStep.dialect;
        case _:
          break;
      }
    }
    return switch (e.type) {
      Smb2ErrorType.auth => ConnectionStep.authentication,
      Smb2ErrorType.accessDenied => ConnectionStep.treeConnect,
      Smb2ErrorType.notSupported => ConnectionStep.dialect,
      Smb2ErrorType.notFound => ConnectionStep.treeConnect,
      _ =>
        _looksLikeDnsFailure(e.message)
            ? ConnectionStep.dns
            : ConnectionStep.tcp,
    };
  }

  static bool _looksLikeDnsFailure(String message) {
    final lower = message.toLowerCase();
    return lower.contains('resolve') ||
        lower.contains('not known') ||
        lower.contains('nodename') ||
        lower.contains('no address');
  }

  @override
  Future<Result<List<SmbShare>>> listShares(
    SmbTarget server, {
    CancelToken? cancel,
  }) async {
    final security = server.security;
    try {
      final shares = await Smb2Pool.listSharesOn(
        host: _hostForProbe(server),
        user: server.useGuest ? '' : server.username,
        password: server.useGuest ? '' : server.password,
        domain: server.domain,
        timeout: requestTimeout,
        seal: security.encryption,
        signing: server.signingRequired,
        version:
            security.encryption || security.minimumDialect == SmbDialect.smb3
            ? Smb2Version.any3
            : Smb2Version.any,
      );
      return Ok(shares.map(_toShare).toList());
    } on Smb2Exception catch (e, st) {
      return Err(_mapException(e, st, step: ConnectionStep.treeConnect));
    } on Object catch (e) {
      return Err(UnknownFailure(cause: e));
    }
  }

  /// The share-type values from the SRVSVC `SHARE_TYPE` enumeration.
  static SmbShare _toShare(Smb2ShareInfo info) {
    // The top bit marks a special/hidden share; the low bits are the type.
    const typeMask = 0x0F;
    final kind = switch (info.type & typeMask) {
      0 => SmbShareType.disk,
      1 => SmbShareType.printer,
      2 => SmbShareType.other, // device
      3 => SmbShareType.ipc,
      _ => SmbShareType.other,
    };
    return SmbShare(
      name: info.name,
      type: kind,
      comment: info.remark.isEmpty ? null : info.remark,
    );
  }

  @override
  Future<Result<List<SmbEntry>>> listDirectory(
    SmbPath path, {
    CancelToken? cancel,
  }) {
    final bridge = _bridge(cancel);
    return _guard<List<SmbEntry>>(cancel: cancel, (pool) async {
      try {
        final entries = await pool.listDirectory(
          path.libraryPath,
          cancelToken: bridge.token,
        );
        return entries
            .where((e) => e.name != '.' && e.name != '..')
            .map(_toEntry)
            .toList();
      } finally {
        bridge.dispose();
      }
    });
  }

  static SmbEntry _toEntry(Smb2DirEntry entry) => SmbEntry(
    name: entry.name,
    type: _toEntryType(entry.stat.type),
    size: entry.size,
    modified: entry.stat.modified,
    created: entry.stat.created,
    isHidden: entry.stat.isHidden || entry.name.startsWith('.'),
    isReadOnly: entry.stat.attributes & 0x1 != 0,
  );

  static SmbEntryType _toEntryType(Smb2FileType type) => switch (type) {
    Smb2FileType.file => SmbEntryType.file,
    Smb2FileType.directory => SmbEntryType.directory,
    Smb2FileType.link => SmbEntryType.link,
  };

  @override
  Future<Result<SmbStat>> stat(SmbPath path, {CancelToken? cancel}) {
    final bridge = _bridge(cancel);
    return _guard<SmbStat>(cancel: cancel, (pool) async {
      try {
        final stat = await pool.stat(
          path.libraryPath,
          cancelToken: bridge.token,
        );
        return SmbStat(
          path: path,
          entry: SmbEntry(
            name: path.name,
            type: _toEntryType(stat.type),
            size: stat.size,
            modified: stat.modified,
            created: stat.created,
            isHidden: stat.isHidden,
            isReadOnly: stat.attributes & 0x1 != 0,
          ),
        );
      } finally {
        bridge.dispose();
      }
    });
  }

  @override
  Future<Result<SmbShareSpace>> shareSpace({CancelToken? cancel}) {
    final bridge = _bridge(cancel);
    return _guard<SmbShareSpace>(cancel: cancel, (pool) async {
      try {
        final vfs = await pool.statvfs('', cancelToken: bridge.token);
        return SmbShareSpace(
          totalBytes: vfs.totalBlocks * vfs.fragmentSize,
          freeBytes: vfs.availableBlocks * vfs.fragmentSize,
        );
      } finally {
        bridge.dispose();
      }
    });
  }

  @override
  Stream<Uint8List> openRead(
    SmbPath path, {
    int offset = 0,
    int? length,
    CancelToken? cancel,
  }) async* {
    final bridge = _bridge(cancel);
    _inFlight++;
    _idleTimer?.cancel();
    Smb2Pool? connected;
    Smb2PoolHandle? handle;
    try {
      // Inside the `try`: a connect that fails or times out has to arrive as
      // an [SmbFailure] like every other error on this path, and the counters
      // above have to be put back.
      final pool = connected = await _ensurePool(cancel: cancel);
      final opened = await pool.openFileWithSize(
        path.libraryPath,
        cancelToken: bridge.token,
      );
      handle = opened.$1;
      final size = opened.$2;
      if (offset >= size) return;
      final end = length == null ? size : (offset + length).clamp(0, size);
      var position = offset;
      while (position < end) {
        // A cancelled subscription resumes this body at the `finally` below,
        // but an app token that fires between chunks must stop it too.
        if (cancel?.isCancelled ?? false) {
          throw const CancelledException();
        }
        final want = (end - position).clamp(0, chunkSize);
        final chunk = await pool.readFromHandle(
          handle,
          offset: position,
          length: want,
          cancelToken: bridge.token,
        );
        if (chunk.isEmpty) break;
        yield chunk;
        position += chunk.length;
      }
    } on Smb2Exception catch (e, st) {
      throw _mapException(e, st);
    } finally {
      // Section 3.4: a handle that is not closed explicitly is only freed on
      // GC, so it must be closed on every exit path -- including the one
      // taken when the HTTP client disconnects mid-response.
      bridge.token.cancel();
      bridge.dispose();
      if (handle != null && connected != null) {
        await connected.closeHandle(handle);
      }
      _inFlight--;
      _scheduleIdleDisconnect();
    }
  }

  @override
  Future<Result<Uint8List>> readAll(SmbPath path, {CancelToken? cancel}) {
    final bridge = _bridge(cancel);
    return _guard<Uint8List>(cancel: cancel, (pool) async {
      try {
        return await pool.readFile(path.libraryPath, cancelToken: bridge.token);
      } finally {
        bridge.dispose();
      }
    });
  }

  @override
  Future<Result<int>> download(
    SmbPath remote,
    String localPath, {
    ProgressCallback? onProgress,
    CancelToken? cancel,
  }) {
    final bridge = _bridge(cancel);
    return _guard<int>(cancel: cancel, (pool) async {
      try {
        return await pool.downloadToFile(
          remote.libraryPath,
          localPath,
          chunkSize: chunkSize,
          onProgress: onProgress == null
              ? null
              : (received, total) => onProgress(received, total),
          cancelToken: bridge.token,
        );
      } finally {
        bridge.dispose();
      }
    });
  }

  @override
  Future<Result<UploadReceipt>> upload(
    String localPath,
    SmbPath remote, {
    ConflictPolicy conflict = ConflictPolicy.fail,
    ProgressCallback? onProgress,
    CancelToken? cancel,
  }) {
    final bridge = _bridge(cancel);
    return _guard<UploadReceipt>(cancel: cancel, (pool) async {
      try {
        // Asked for before the policy is applied, because `overwrite`
        // leaves nothing afterwards to tell the caller what it displaced.
        final existed = await pool.exists(
          remote.libraryPath,
          cancelToken: bridge.token,
        );
        final destination = await _resolveConflict(
          pool,
          remote,
          conflict,
          existing: existed,
          cancel: bridge.token,
        );
        if (destination == null) return UploadReceipt.skipped(remote);
        await pool.uploadFile(
          localPath,
          destination.libraryPath,
          chunkSize: chunkSize,
          onProgress: onProgress == null
              ? null
              : (sent, total) => onProgress(sent, total),
          cancelToken: bridge.token,
        );
        // Replaced only when the write went to the path that was taken.
        return existed && destination.libraryPath == remote.libraryPath
            ? UploadReceipt.replacedFile(destination)
            : UploadReceipt.written(destination);
      } finally {
        bridge.dispose();
      }
    });
  }

  /// Applies [conflict] to [remote], returning the path to write.
  ///
  /// Returns `null` when the policy is [ConflictPolicy.skip] and the target
  /// exists, and throws an [Smb2Exception] shaped like a collision when the
  /// policy is [ConflictPolicy.fail].
  Future<SmbPath?> _resolveConflict(
    Smb2Pool pool,
    SmbPath remote,
    ConflictPolicy conflict, {
    required bool existing,
    required Smb2CancelToken cancel,
  }) async {
    if (!existing) return remote;
    switch (conflict) {
      case ConflictPolicy.overwrite:
        return remote;
      case ConflictPolicy.skip:
        return null;
      case ConflictPolicy.fail:
        throw Smb2Exception(
          'Destination exists',
          type: Smb2ErrorType.alreadyExists,
          path: remote.libraryPath,
        );
      case ConflictPolicy.keepBoth:
        return await _nextFreeName(pool, remote, cancel: cancel);
    }
  }

  /// Finds `name (1).ext`, `name (2).ext` and so on, per section 4.3.
  Future<SmbPath> _nextFreeName(
    Smb2Pool pool,
    SmbPath remote, {
    required Smb2CancelToken cancel,
  }) async {
    final parent = remote.parent ?? SmbPath.root;
    final candidates = ConflictNaming.candidates(remote.name);
    for (final candidate in candidates) {
      final child = parent.child(candidate);
      final path = switch (child) {
        Ok<SmbPath>(:final value) => value,
        Err<SmbPath>() => null,
      };
      if (path == null) continue;
      final taken = await pool.exists(path.libraryPath, cancelToken: cancel);
      if (!taken) return path;
    }
    throw Smb2Exception(
      'Cannot find a free name for the upload',
      type: Smb2ErrorType.alreadyExists,
      path: remote.libraryPath,
    );
  }

  // ------------------------------------------------------------ mutations

  @override
  Future<Result<void>> mkdir(
    SmbPath path, {
    bool recursive = false,
    CancelToken? cancel,
  }) {
    final bridge = _bridge(cancel);
    return _guard<void>(cancel: cancel, (pool) async {
      try {
        await pool.mkdir(
          path.libraryPath,
          recursive: recursive,
          cancelToken: bridge.token,
        );
      } on Smb2Exception catch (e) {
        // Not repeated after a reconnect: find out what actually happened.
        if (!e.isNetworkFailure) rethrow;
        await _confirmMutation(
          pool,
          path,
          shouldExist: true,
          original: e,
          cancel: bridge.token,
        );
      } finally {
        bridge.dispose();
      }
    });
  }

  @override
  Future<Result<void>> rename(
    SmbPath from,
    SmbPath to, {
    bool overwrite = false,
    CancelToken? cancel,
  }) {
    final bridge = _bridge(cancel);
    return _guard<void>(cancel: cancel, (pool) async {
      try {
        await pool.rename(
          from.libraryPath,
          to.libraryPath,
          overwrite: overwrite,
          cancelToken: bridge.token,
        );
      } on Smb2Exception catch (e) {
        if (!e.isNetworkFailure) rethrow;
        // A rename that was in flight when the connection dropped may have
        // been applied by the server. The destination existing and the source
        // being gone is the only state that proves it succeeded.
        final arrived = await pool.exists(
          to.libraryPath,
          cancelToken: bridge.token,
        );
        final sourceGone = !await pool.exists(
          from.libraryPath,
          cancelToken: bridge.token,
        );
        if (!(arrived && sourceGone)) rethrow;
        _log.info('rename completed despite a dropped connection');
      } finally {
        bridge.dispose();
      }
    });
  }

  @override
  Future<Result<void>> delete(
    SmbPath path, {
    bool recursive = false,
    CancelToken? cancel,
  }) {
    final bridge = _bridge(cancel);
    return _guard<void>(cancel: cancel, (pool) async {
      try {
        final stat = await pool.stat(
          path.libraryPath,
          cancelToken: bridge.token,
        );
        if (stat.isDirectory) {
          await pool.rmdir(
            path.libraryPath,
            recursive: recursive,
            cancelToken: bridge.token,
          );
        } else {
          await pool.deleteFile(path.libraryPath, cancelToken: bridge.token);
        }
      } on Smb2Exception catch (e) {
        if (!e.isNetworkFailure) rethrow;
        await _confirmMutation(
          pool,
          path,
          shouldExist: false,
          original: e,
          cancel: bridge.token,
        );
      } finally {
        bridge.dispose();
      }
    });
  }

  /// Re-checks [path] after a non-idempotent call hit a network failure.
  ///
  /// Rethrows [original] when the target is not in the state the call was
  /// trying to produce, and returns normally when it is -- the call did land
  /// before the connection dropped.
  Future<void> _confirmMutation(
    Smb2Pool pool,
    SmbPath path, {
    required bool shouldExist,
    required Smb2Exception original,
    required Smb2CancelToken cancel,
  }) async {
    final exists = await pool.exists(path.libraryPath, cancelToken: cancel);
    if (exists != shouldExist) throw original;
    _log.info(
      'mutation on ${Redact.path(path.libraryPath)} completed despite a '
      'dropped connection',
    );
  }

  @override
  Future<Result<bool>> exists(SmbPath path, {CancelToken? cancel}) {
    final bridge = _bridge(cancel);
    return _guard<bool>(cancel: cancel, (pool) async {
      try {
        return await pool.exists(path.libraryPath, cancelToken: bridge.token);
      } finally {
        bridge.dispose();
      }
    });
  }

  @override
  Future<void> disconnect() async {
    _disposed = true;
    _idleTimer?.cancel();
    final pool = _pool;
    _pool = null;
    try {
      await pool?.disconnect();
    } on Object catch (e) {
      // Section: disconnect must not throw even when the network is gone.
      _log.fine('disconnect ignored an error: $e');
    }
  }
}

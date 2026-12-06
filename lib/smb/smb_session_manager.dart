/// Keeps one SMB session per (server, share) and drops them when they go stale.
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Builds a repository for [target]; injected so tests need no real server.
typedef SmbRepositoryFactory = SmbRepository Function(SmbTarget target);

/// Owns the app's live SMB sessions.
///
/// Section 3.4 asks for one pool per (server, share), lazy connect, idle
/// disconnect, reconnect on network change and on app resume, and a
/// per-request timeout. The per-instance half of that already lives in
/// [DartSmb2Repository], which connects on first use and drops the pool after
/// its idle timeout. What is missing, and what this adds, is the part that
/// cannot be decided by one session on its own:
///
/// * **Sharing.** Two screens browsing the same share must not open two
///   pools. Keyed by [SmbTarget.poolKey], so a profile's shares each get one
///   session and a second visit reuses it.
/// * **Invalidation.** A session that survives a network change is worse than
///   no session: its socket is dead but it does not know yet, so the next
///   request waits for a timeout before failing. Dropping sessions when the
///   network changes turns that delay into an immediate, honest reconnect.
///
/// Sessions are dropped rather than reconnected eagerly. Reconnecting would
/// open a pool the user may never use, on a network that may be metered,
/// and the next real request reconnects anyway.
class SmbSessionManager {
  /// Creates a manager, optionally over an injected [factory] and
  /// [connectivity] for tests.
  new({SmbRepositoryFactory? factory, Connectivity? connectivity})
    : _factory = factory ?? _defaultFactory,
      _connectivity = connectivity ?? Connectivity();

  final SmbRepositoryFactory _factory;
  final Connectivity _connectivity;

  static final Logger _log = Logger('smb.sessions');

  final Map<String, SmbRepository> _sessions = <String, SmbRepository>{};
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  List<ConnectivityResult>? _lastResult;
  var _disposed = false;

  static SmbRepository _defaultFactory(SmbTarget target) =>
      DartSmb2Repository(target: target);

  /// How many sessions are currently held. Exposed for diagnostics and tests.
  int get sessionCount => _sessions.length;

  /// Starts watching for network changes.
  ///
  /// Separate from the constructor so that a test can build a manager without
  /// subscribing to anything, and so the app can start watching only once the
  /// first connection is made.
  void startWatchingNetwork() {
    if (_disposed || _connectivitySubscription != null) return;
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      _onConnectivityChanged,
    );
  }

  /// The session for [target], connecting lazily on its first use.
  SmbRepository sessionFor(SmbTarget target) {
    if (_disposed) {
      throw StateError('SmbSessionManager used after dispose');
    }
    return _sessions.putIfAbsent(target.poolKey, () {
      _log.fine('opening a session for ${Redact.host(target.host)}');
      return _factory(target);
    });
  }

  /// Drops the session for [target], disconnecting it.
  ///
  /// Safe to call for a target that has no session.
  Future<void> close(SmbTarget target) => _closeKey(target.poolKey);

  /// Drops every session belonging to the server at [host] on [port].
  ///
  /// Used when a profile is edited or deleted: its credentials or security
  /// options may have changed, and a live session negotiated under the old
  /// ones must not be reused.
  Future<void> closeServer({required String host, required int port}) async {
    final prefix = '$host:$port/';
    final keys = _sessions.keys
        .where((k) => k.startsWith(prefix))
        .toList(growable: false);
    for (final key in keys) {
      await _closeKey(key);
    }
  }

  /// Drops every session.
  Future<void> closeAll() async {
    final keys = _sessions.keys.toList(growable: false);
    for (final key in keys) {
      await _closeKey(key);
    }
  }

  /// Called when the app returns to the foreground.
  ///
  /// An SMB socket does not survive a long suspension -- on iOS the whole
  /// process is frozen (section 7) and on Android the cached-apps freezer
  /// does much the same. The pool cannot tell a frozen socket from an idle
  /// one, so the sessions go rather than being trusted.
  Future<void> onAppResumed() async {
    if (_sessions.isEmpty) return;
    _log.fine('app resumed; dropping ${_sessions.length} session(s)');
    await closeAll();
  }

  Future<void> _closeKey(String key) async {
    final session = _sessions.remove(key);
    if (session == null) return;
    try {
      await session.disconnect();
    } on Object catch (e) {
      // Disconnect is best-effort cleanup. The session is already out of the
      // map, so nothing will reach it again; a failure here must not stop the
      // remaining sessions from being closed.
      _log.fine('error while disconnecting a session: $e');
    }
  }

  Future<void> _onConnectivityChanged(List<ConnectivityResult> result) async {
    // connectivity_plus re-emits the current state on subscribe, and emits
    // again for changes that do not affect reachability at all. Dropping
    // every session on each event would tear down a working browse session
    // while the user is scrolling it, so only a genuine change counts.
    final previous = _lastResult;
    _lastResult = result;
    if (previous == null || _sameConnectivity(previous, result)) return;
    if (_sessions.isEmpty) return;
    _log.info(
      'network changed; dropping ${_sessions.length} SMB session(s) '
      'so the next request reconnects',
    );
    await closeAll();
  }

  static bool _sameConnectivity(
    List<ConnectivityResult> a,
    List<ConnectivityResult> b,
  ) {
    if (a.length != b.length) return false;
    final aSet = a.toSet();
    return b.every(aSet.contains);
  }

  /// Disconnects everything and stops watching the network.
  Future<void> dispose() async {
    _disposed = true;
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    await closeAll();
  }
}

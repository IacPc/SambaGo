/// Section 6.4's local-network permission, as the app sees it.
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:samba_go/platform/local_network.g.dart';

/// Whether the app may reach LAN hosts, and what to do when it may not.
///
/// An interface, because the behaviour under test is the *flow* -- a rationale
/// before the first connection, a dedicated error, a re-request path -- and
/// none of it can be exercised against a real platform channel. Android 17 is
/// also not released, so even a device would not test the interesting branch.
abstract interface class LocalNetworkAccessGate {
  /// The current state, without prompting.
  Future<LocalNetworkAccess> status();

  /// Asks the user.
  Future<LocalNetworkAccess> request();

  /// Opens this app's page in system Settings.
  Future<bool> openSettings();
}

/// The real gate, over the Pigeon channel.
final class PlatformLocalNetworkAccess implements LocalNetworkAccessGate {
  /// Creates the gate.
  new({LocalNetworkPermission? api})
    : _api = api ?? LocalNetworkPermission(),
      // Read once: a build's platform does not change, and the check is on
      // every connection attempt.
      _isAndroid = !Platform.isIOS && Platform.isAndroid;

  static final _log = Logger('permissions.localnetwork');

  final LocalNetworkPermission _api;
  final bool _isAndroid;

  @override
  Future<LocalNetworkAccess> status() async {
    if (!_isAndroid) return LocalNetworkAccess.notRequired;
    try {
      return await _api.status();
    } on Object {
      // A platform without the channel, which is every build before this one.
      // `notRequired` rather than `denied`: a missing channel must not stop a
      // user connecting, and section 6.4's gate is exactly "this does not
      // apply here".
      _log.fine('the local-network channel is unavailable');
      return LocalNetworkAccess.notRequired;
    }
  }

  @override
  Future<LocalNetworkAccess> request() async {
    if (!_isAndroid) return LocalNetworkAccess.notRequired;
    try {
      return await _api.request();
    } on Object {
      _log.fine('could not request the local-network permission');
      return LocalNetworkAccess.notRequired;
    }
  }

  @override
  Future<bool> openSettings() async {
    if (!_isAndroid) return false;
    try {
      return await _api.openSettings();
    } on Object {
      return false;
    }
  }
}

/// A gate with a fixed answer, for iOS, desktop and tests.
///
/// iOS needs its own treatment and gets it elsewhere: section 7 says "there is
/// no reliable API to query the status", so the permission is discovered by a
/// connection failing, not by asking. Returning `notRequired` here is
/// therefore correct rather than a stub -- there is nothing to query.
final class NoLocalNetworkGate implements LocalNetworkAccessGate {
  /// Creates the gate.
  const new();

  @override
  Future<LocalNetworkAccess> status() async => LocalNetworkAccess.notRequired;

  @override
  Future<LocalNetworkAccess> request() async => LocalNetworkAccess.notRequired;

  @override
  Future<bool> openSettings() async => false;
}

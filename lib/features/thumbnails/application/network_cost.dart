/// Whether the network the user is on costs them money.
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:logging/logging.dart';

/// Reports whether the current network is metered.
///
/// An interface for one reason: the answer gates a feature (section 4.2's
/// "disabled on metered networks by default") and a test cannot change the
/// phone's network.
abstract interface class NetworkCost {
  /// Whether the active network is believed to be metered.
  Future<bool> isMetered();
}

/// The real answer, from `connectivity_plus`.
///
/// Deliberately approximate, and the approximation is worth stating because it
/// errs in the user's favour in one direction and against them in the other:
///
/// - mobile data is treated as metered. Correct almost always.
/// - Wi-Fi and Ethernet are treated as unmetered. **Wrong** on a phone
///   hotspot, on a hotel connection with a data cap, and on metered home
///   broadband. Android exposes `NET_CAPABILITY_NOT_METERED` for exactly this,
///   and `connectivity_plus` does not surface it.
/// - no connectivity at all is treated as metered, so nothing is fetched
///   speculatively on the way to failing.
///
/// The consequence of the wrong case is thumbnails fetched over a tethered
/// connection the user is paying for. That is the reason the setting has an
/// explicit "off", rather than only "on" and "unmetered only": a user who
/// knows their Wi-Fi is metered has a way to say so.
final class PlatformNetworkCost implements NetworkCost {
  /// Creates the reporter.
  new({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  static final _log = Logger('thumbnails.network');

  final Connectivity _connectivity;

  @override
  Future<bool> isMetered() async {
    final List<ConnectivityResult> results;
    try {
      results = await _connectivity.checkConnectivity();
    } on Object {
      // No plugin, or a platform that will not say. Metered is the answer
      // that errs towards not spending the user's data: thumbnails are a
      // convenience, and a folder listing works without them.
      _log.fine('could not determine the network cost');
      return true;
    }
    if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) {
      return true;
    }
    return !results.any(
      (r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.ethernet ||
          r == ConnectivityResult.vpn,
    );
  }
}

/// A reporter with a fixed answer, for tests and for platforms without one.
final class FixedNetworkCost implements NetworkCost {
  /// Creates a reporter that always says [metered].
  const new({required this.metered});

  /// The answer.
  final bool metered;

  @override
  Future<bool> isMetered() async => metered;
}

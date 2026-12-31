/// Connectivity a test drives by hand.
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Stands in for the plugin, which needs a platform channel and a binding.
///
/// Shared rather than redefined per file because the integration tests need it
/// too: a [Connectivity] built by the queue itself reaches for
/// `ServicesBinding.instance` when its subscription is cancelled, which throws
/// "Binding has not yet been initialized" in a plain `test`.
class FakeConnectivity implements Connectivity {
  final _controller = StreamController<List<ConnectivityResult>>.broadcast();

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      _controller.stream;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [
    ConnectivityResult.wifi,
  ];

  /// Emits the baseline the real plugin sends on subscribe.
  void emitBaseline() => _controller.add([ConnectivityResult.wifi]);

  /// Reports that the device lost its network.
  void goOffline() => _controller.add([ConnectivityResult.none]);

  /// Reports that the network came back.
  void goOnline() => _controller.add([ConnectivityResult.wifi]);

  /// Reports a move to mobile data, still online.
  void goMobile() => _controller.add([ConnectivityResult.mobile]);

  /// Closes the stream. Safe to call once.
  void dispose() => _controller.close();
}

/// Discovery as Riverpod state, with a timeout and an honest empty state.
library;

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/features/discovery/application/service_browser.dart';
import 'package:samba_go/features/discovery/domain/discovered_server.dart';

part 'discovery_controller.g.dart';

/// Where a browse has got to.
enum DiscoveryPhase {
  /// Not started.
  idle,

  /// Browsing, and nothing found yet.
  searching,

  /// Browsing, with results.
  found,

  /// Stopped after [DiscoveryController.searchWindow] with nothing found.
  foundNothing,

  /// mDNS is unavailable or was refused.
  unavailable,
}

/// What the discovery sheet renders.
@immutable
final class DiscoveryState {
  /// Creates a state.
  const new({
    this.phase = DiscoveryPhase.idle,
    this.servers = const [],
    this.isSearching = false,
  });

  /// Where the browse has got to.
  final DiscoveryPhase phase;

  /// What has been found, in the order it arrived.
  final List<DiscoveredServer> servers;

  /// Whether the browse is still running, and so whether a spinner belongs on
  /// screen.
  ///
  /// Stored rather than derived from [phase], because `found` does not say:
  /// a browse that has found two servers is still running -- mDNS has no
  /// "that is all" -- but a browse the user stopped has also found two. The
  /// first wants a spinner and the second does not.
  final bool isSearching;
}

/// Which browser to use.
///
/// Overridden in tests and on platforms without mDNS.
@Riverpod(keepAlive: true)
ServiceBrowser serviceBrowser(Ref ref) {
  final browser = BonsoirServiceBrowser();
  ref.onDispose(browser.dispose);
  return browser;
}

/// Runs a browse and reports what it finds.
///
/// Not `keepAlive`: a browse holds a multicast lock, and holding one for the
/// life of the app would cost battery for a feature the user visits for a few
/// seconds. The provider is disposed when the sheet closes, which stops the
/// browse.
@riverpod
class DiscoveryController extends _$DiscoveryController {
  /// How long to keep looking before saying nothing was found.
  ///
  /// mDNS has no "that is all": a server that is off simply never answers. So
  /// "nothing found" is a decision about how long to wait, and it has to be
  /// long enough for a NAS that is slow to respond and short enough that the
  /// user does not think the app has hung. Five seconds, and the list keeps
  /// updating if something arrives later.
  static const searchWindow = Duration(seconds: 5);

  StreamSubscription<List<DiscoveredServer>>? _subscription;
  Timer? _deadline;

  @override
  DiscoveryState build() {
    ref.onDispose(() {
      _deadline?.cancel();
      unawaited(_subscription?.cancel());
    });
    return const DiscoveryState();
  }

  /// Starts, or restarts, the browse.
  void start() {
    _deadline?.cancel();
    unawaited(_subscription?.cancel());
    state = const DiscoveryState(
      phase: DiscoveryPhase.searching,
      isSearching: true,
    );

    _subscription = ref
        .read(serviceBrowserProvider)
        .browse()
        .listen(
          _onServers,
          onError: (Object _) {
            // Section 4.1: manual entry always works. A failed browse is a
            // missing convenience, not an error worth a dialog.
            state = const DiscoveryState(phase: DiscoveryPhase.unavailable);
            _deadline?.cancel();
          },
        );

    _deadline = Timer(searchWindow, () {
      if (state.servers.isEmpty && state.phase == DiscoveryPhase.searching) {
        state = const DiscoveryState(phase: DiscoveryPhase.foundNothing);
      }
    });
  }

  void _onServers(List<DiscoveredServer> servers) {
    if (servers.isEmpty) {
      // Everything went away again. Back to searching rather than to
      // "nothing found": the window may still have time left on it.
      state = DiscoveryState(
        phase: state.phase == DiscoveryPhase.foundNothing
            ? DiscoveryPhase.foundNothing
            : DiscoveryPhase.searching,
        isSearching: state.isSearching,
      );
      return;
    }
    state = DiscoveryState(
      phase: DiscoveryPhase.found,
      servers: servers,
      isSearching: true,
    );
  }

  /// Stops the browse, releasing the multicast lock.
  void stop() {
    _deadline?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
    state = DiscoveryState(
      phase: state.servers.isEmpty
          ? DiscoveryPhase.foundNothing
          : DiscoveryPhase.found,
      servers: state.servers,
    );
  }
}

/// The mDNS browse, behind an interface.
library;

import 'dart:async';

import 'package:bonsoir/bonsoir.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/features/discovery/domain/discovered_server.dart';

/// The service type section 4.1 names.
const smbServiceType = '_smb._tcp';

/// Browses the LAN for SMB servers.
///
/// An interface, because the only way to test the discovery *logic* -- dedupe,
/// losing a service, the empty state, the timeout -- is to not involve mDNS.
/// A widget test has no multicast, and a real browse on a developer machine
/// finds whatever happens to be on that network.
abstract interface class ServiceBrowser {
  /// Servers as they appear and disappear, newest state each time.
  ///
  /// A stream of *snapshots* rather than events: the UI wants a list, and
  /// turning found/lost events into a list in the widget would put the dedupe
  /// in the one place it cannot be tested.
  ///
  /// **Cancelling the subscription stops the browse**, and with it releases
  /// the Wi-Fi multicast lock (section 4.1). That is the contract the UI
  /// relies on: the sheet's provider is not `keepAlive`, so closing the sheet
  /// cancels, and holding a multicast lock for the life of the app would cost
  /// battery for a feature visited for a few seconds. An implementation that
  /// keeps browsing after a cancel is wrong.
  Stream<List<DiscoveredServer>> browse();

  /// Stops browsing and releases the platform resources.
  Future<void> dispose();
}

/// The real browse, over `bonsoir`.
final class BonsoirServiceBrowser implements ServiceBrowser {
  /// Creates a browser.
  new({this.type = smbServiceType});

  /// The service type to look for.
  final String type;

  static final _log = Logger('discovery');

  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _events;
  StreamController<List<DiscoveredServer>>? _snapshots;

  /// Everything seen so far, by [DiscoveredServer.key].
  final Map<String, DiscoveredServer> _found = {};

  @override
  Stream<List<DiscoveredServer>> browse() {
    final existing = _snapshots;
    if (existing != null) return existing.stream;

    final controller = StreamController<List<DiscoveredServer>>.broadcast(
      onCancel: () => unawaited(dispose()),
    );
    _snapshots = controller;
    unawaited(_start(controller));
    return controller.stream;
  }

  Future<void> _start(
    StreamController<List<DiscoveredServer>> controller,
  ) async {
    try {
      // `printLogs: false`: bonsoir's own logging prints hostnames, and
      // section 5 keeps those out of the log.
      final discovery = BonsoirDiscovery(type: type, printLogs: false);
      _discovery = discovery;
      await discovery.initialize();

      _events = discovery.eventStream?.listen(
        (event) => _onEvent(event, controller),
        onError: (Object error) {
          // Not fatal: a failed browse means an empty list and a manual-entry
          // prompt, which is section 4.1's "manual entry always works".
          _log.warning('the mDNS browse failed');
          if (!controller.isClosed) controller.addError(error);
        },
      );

      await discovery.start();
    } on Object catch (error) {
      // A platform without mDNS, or a denied permission. Reported, not
      // thrown: discovery is a convenience and must never block adding a
      // server by hand.
      _log.warning('discovery could not start');
      if (!controller.isClosed) controller.addError(error);
    }
  }

  void _onEvent(
    BonsoirDiscoveryEvent event,
    StreamController<List<DiscoveredServer>> controller,
  ) {
    switch (event) {
      case BonsoirDiscoveryServiceFoundEvent(:final service):
        // Found is not resolved: there is no address yet, so asking for one
        // is the whole point of this branch. Fire-and-forget -- the answer
        // arrives as a resolved event, not as this future.
        unawaited(
          Future<void>.sync(() => service.resolve(_discovery!.serviceResolver)),
        );
      case BonsoirDiscoveryServiceResolvedEvent(:final service):
      case BonsoirDiscoveryServiceUpdatedEvent(:final service):
        final server = _toServer(service);
        if (server != null) _found[server.key] = server;
      case BonsoirDiscoveryServiceLostEvent(:final service):
        final server = _toServer(service);
        if (server != null) _found.remove(server.key);
      default:
        return;
    }
    if (!controller.isClosed) controller.add(_found.values.toList());
  }

  /// Converts [service] to a [DiscoveredServer], or null when unusable.
  ///
  /// An unresolved service has no address, and an entry the user cannot
  /// connect to is worse than no entry: they would tap it and get a failure
  /// that looks like the server being down.
  static DiscoveredServer? _toServer(BonsoirService service) {
    final host = service.hostname ?? service.hostAddresses.firstOrNull;
    if (host == null || host.isEmpty) return null;
    return DiscoveredServer(
      name: service.name,
      // The trailing dot an SRV target carries is valid DNS and not something
      // libsmb2 accepts in a hostname.
      host: host.endsWith('.') ? host.substring(0, host.length - 1) : host,
      port: service.port,
      hostname: service.hostname,
      addresses: List.unmodifiable(service.hostAddresses),
    );
  }

  @override
  Future<void> dispose() async {
    await _events?.cancel();
    _events = null;
    await _discovery?.stop();
    _discovery = null;
    _found.clear();
    final controller = _snapshots;
    _snapshots = null;
    await controller?.close();
  }
}

/// A browser that finds nothing, for platforms and tests without mDNS.
final class NoServiceBrowser implements ServiceBrowser {
  /// Creates the browser.
  const new();

  @override
  Stream<List<DiscoveredServer>> browse() =>
      Stream.value(const <DiscoveredServer>[]);

  @override
  Future<void> dispose() async {}
}

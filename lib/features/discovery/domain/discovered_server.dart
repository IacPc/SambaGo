/// A server mDNS told us about.
library;

import 'package:meta/meta.dart';

/// An SMB server advertising itself on the LAN.
///
/// Section 4.1: "LAN discovery via mDNS `_smb._tcp` ... Manual entry always
/// works; discovery never auto-connects." So this is a *suggestion*: it fills
/// in the add-server form and nothing more. Nothing here is trusted enough to
/// connect with on its own.
@immutable
final class DiscoveredServer {
  /// Creates a discovered server.
  const new({
    required this.name,
    required this.host,
    required this.port,
    this.hostname,
    this.addresses = const [],
  });

  /// The advertised service name, which is what a user recognises.
  ///
  /// Usually the NAS's own friendly name, e.g. "Living room NAS". Not unique
  /// and not a hostname.
  final String name;

  /// The address or hostname to connect to.
  final String host;

  /// The advertised port. 445 unless the server says otherwise.
  final int port;

  /// The SRV target hostname, when the platform exposed one.
  ///
  /// Android only exposes this when `NsdServiceInfo.hostname` is populated,
  /// which it often is not -- hence nullable, and hence [host] falling back to
  /// an IP address.
  final String? hostname;

  /// Every address the service resolved to.
  ///
  /// Kept whole rather than reduced to one, because a NAS with both IPv4 and
  /// IPv6 advertises both and the user may be on a network where only one
  /// works.
  final List<String> addresses;

  /// Whether this is on a non-standard port, which the form must show.
  bool get isCustomPort => port != 445;

  /// How this server is identified for deduplication.
  ///
  /// Name *and* host: one NAS advertising twice (once per interface) is one
  /// entry, but two servers that happen to share a friendly name are two.
  String get key => '$name|$host|$port';

  @override
  bool operator ==(Object other) =>
      other is DiscoveredServer &&
      other.name == name &&
      other.host == host &&
      other.port == port;

  @override
  int get hashCode => Object.hash(name, host, port);

  @override
  String toString() => 'DiscoveredServer($name at $host:$port)';
}

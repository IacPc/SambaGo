/// The access control and identity map for the loopback streaming server.
///
/// Any app on the device can reach `127.0.0.1`, so the token in the URL is the
/// only thing standing between a user's private share and every other app
/// installed (section 4.4.1). That makes three rules load-bearing:
///
/// * The token is 128 bits of cryptographically secure randomness.
/// * It is regenerated every time the server starts, so a URL handed to a
///   player in a previous session is dead.
/// * An unknown token or id is a flat `404`, with no hint which of the two
///   was wrong.
///
/// The token is registered with [secretRegistry] so that it cannot reach the
/// log even by accident.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// One file the streaming server is willing to serve.
@immutable
final class MediaResource {
  /// Creates a resource.
  const new({
    required this.id,
    required this.path,
    required this.size,
    required this.modified,
    required this.repository,
    this.poolKey = '',
  });

  /// The opaque id that appears in the URL. Not secret; the token is.
  final String id;

  /// Where the file lives on the share.
  final SmbPath path;

  /// The file's size, used for `Content-Length` and range resolution.
  final int size;

  /// The file's last-modified time, used for `Last-Modified` and the `ETag`.
  final DateTime modified;

  /// Which repository reads it.
  final SmbRepository repository;

  /// Identifies the (server, share) the file belongs to.
  ///
  /// Part of the `ETag` so that the same path on two different servers cannot
  /// share a cache entry.
  final String poolKey;

  /// The file's name, which the URL carries last so players can sniff it.
  String get filename => path.name;

  /// The `Content-Type` for this file.
  String get contentType => MimeMap.contentType(filename);

  /// A strong entity tag derived from the identity and the version of the file.
  ///
  /// Strong rather than weak (`W/`) because the bytes for a given
  /// (path, size, mtime) really are identical, which is what lets a player
  /// use `If-Range` to continue a range it started earlier. The path is
  /// hashed rather than embedded so that the tag does not leak the user's
  /// folder layout to whichever app is playing the file.
  String get etag {
    final material = '$poolKey|${path.libraryPath}|$size|'
        '${modified.toUtc().millisecondsSinceEpoch}';
    final digest = sha256.convert(utf8.encode(material));
    return '"${digest.toString().substring(0, 32)}"';
  }

  /// Whether [other] is the same file at the same version.
  bool isSameVersionAs(MediaResource other) =>
      other.size == size &&
      other.modified == modified &&
      other.path == path &&
      other.poolKey == poolKey;

  @override
  String toString() =>
      'MediaResource($id, ${Redact.path(path.libraryPath)}, $size B)';
}

/// Holds the current token and the resources the server may serve.
class TokenRegistry {
  /// Creates an empty registry with a fresh token.
  new({Random? random})
      : _random = random ?? Random.secure() {
    rotateToken();
  }

  /// How many bytes of randomness the token carries.
  static const tokenBytes = 16;

  final Random _random;
  final Map<String, MediaResource> _byId = <String, MediaResource>{};
  var _nextId = 1;
  late String _token;

  /// The current token, which every URL must carry.
  String get token => _token;

  /// How many resources are registered.
  int get length => _byId.length;

  /// Generates a new token and forgets the old one.
  ///
  /// Called on every server start. The previous token is unregistered from
  /// [secretRegistry] so the set of live secrets does not grow without bound
  /// over a long session.
  void rotateToken() {
    final previous = _tokenOrNull;
    final bytes =
        List<int>.generate(tokenBytes, (_) => _random.nextInt(256));
    _token = base64Url.encode(bytes).replaceAll('=', '');
    secretRegistry.register(_token);
    if (previous != null) secretRegistry.unregister(previous);
  }

  String? get _tokenOrNull {
    try {
      return _token;
    } on Object {
      // `_token` is late and unset during the first rotation.
      return null;
    }
  }

  /// Registers a file under a fresh id and returns its [MediaResource].
  ///
  /// A file already registered at the same version is reused, so opening the
  /// same video twice does not grow the registry.
  MediaResource register({
    required SmbPath path,
    required int size,
    required DateTime modified,
    required SmbRepository repository,
    String poolKey = '',
  }) {
    final candidate = MediaResource(
      id: '0',
      path: path,
      size: size,
      modified: modified,
      repository: repository,
      poolKey: poolKey,
    );
    for (final existing in _byId.values) {
      if (existing.isSameVersionAs(candidate)) return existing;
    }
    final id = '${_nextId++}';
    final resource = MediaResource(
      id: id,
      path: path,
      size: size,
      modified: modified,
      repository: repository,
      poolKey: poolKey,
    );
    _byId[id] = resource;
    return resource;
  }

  /// The resource for [id], or `null` when there is none.
  MediaResource? resolve(String id) => _byId[id];

  /// Whether [candidate] equals the current token.
  ///
  /// Compared in constant time so that a malicious app on the device cannot
  /// recover the token one byte at a time from response timings.
  bool isValidToken(String candidate) {
    final expected = _token;
    if (candidate.length != expected.length) return false;
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected.codeUnitAt(i) ^ candidate.codeUnitAt(i);
    }
    return difference == 0;
  }

  /// Forgets the resource with [id].
  void unregister(String id) => _byId.remove(id);

  /// Forgets every resource, keeping the token.
  void clear() => _byId.clear();

  /// Builds the URL for [resource] on a server listening at [port].
  ///
  /// The filename comes last, with its extension intact, because some players
  /// decide how to demux from the URL's extension rather than from
  /// `Content-Type` (section 4.4.1).
  Uri urlFor(MediaResource resource, int port) => Uri(
        scheme: 'http',
        host: '127.0.0.1',
        port: port,
        pathSegments: [_token, resource.id, resource.filename],
      );
}

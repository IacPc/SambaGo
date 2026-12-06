import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/streaming/token_registry.dart';

void main() {
  late TokenRegistry registry;
  late FakeSmbRepository repository;

  setUp(() {
    secretRegistry.clear();
    registry = TokenRegistry();
    repository = FakeSmbRepository();
  });

  MediaResource register({
    String path = 'Movies/clip.mkv',
    int size = 1000,
    DateTime? modified,
    String poolKey = 'nas:445/media',
  }) =>
      registry.register(
        path: SmbPath.parseOrThrow(path),
        size: size,
        modified: modified ?? DateTime.utc(2026, 5, 6),
        repository: repository,
        poolKey: poolKey,
      );

  group('token', () {
    test('is long enough to carry 128 bits', () {
      // 16 random bytes, base64url without padding.
      expect(registry.token.length, greaterThanOrEqualTo(21));
      expect(registry.token, isNot(contains('=')));
    });

    test('is registered as a secret so it cannot reach the log', () {
      expect(secretRegistry.scrub('url/${registry.token}/1/a.mkv'),
          isNot(contains(registry.token)));
    });

    test('rotating produces a new token and retires the old one', () {
      final first = registry.token;
      registry.rotateToken();
      expect(registry.token, isNot(first));
      expect(registry.isValidToken(first), isFalse);
      expect(registry.isValidToken(registry.token), isTrue);
      // The retired token is unregistered, so the live-secret set stays small
      // over a long session.
      expect(secretRegistry.length, 1);
    });

    test('two registries do not share a token', () {
      expect(TokenRegistry().token, isNot(TokenRegistry().token));
    });

    test('validation rejects a wrong token of the same length', () {
      final wrong = 'x' * registry.token.length;
      expect(registry.isValidToken(wrong), isFalse);
    });

    test('validation rejects a prefix and the empty string', () {
      expect(
        registry.isValidToken(registry.token.substring(0, 5)),
        isFalse,
      );
      expect(registry.isValidToken(''), isFalse);
    });

    test('uses the supplied randomness, so it is testable', () {
      final seeded = TokenRegistry(random: Random(42));
      final again = TokenRegistry(random: Random(42));
      expect(seeded.token, again.token);
    });
  });

  group('resources', () {
    test('ids start at 1 and increase', () {
      expect(register(path: 'a.mkv').id, '1');
      expect(register(path: 'b.mkv').id, '2');
    });

    test('resolves a registered id and nothing else', () {
      final resource = register();
      expect(registry.resolve(resource.id), resource);
      expect(registry.resolve('nope'), isNull);
      expect(registry.resolve('999'), isNull);
    });

    test('the same file at the same version reuses one id', () {
      final first = register();
      final second = register();
      expect(second.id, first.id);
      expect(registry.length, 1);
    });

    test('a changed size or mtime is a different resource', () {
      final original = register();
      expect(register(size: 2000).id, isNot(original.id));
      expect(
        register(modified: DateTime.utc(2026, 7, 8)).id,
        isNot(original.id),
      );
    });

    test('unregister forgets one resource', () {
      final resource = register();
      registry.unregister(resource.id);
      expect(registry.resolve(resource.id), isNull);
      expect(registry.length, 0);
    });

    test('clear forgets them all but keeps the token', () {
      final token = registry.token;
      register(path: 'a.mkv');
      register(path: 'b.mkv');
      registry.clear();
      expect(registry.length, 0);
      expect(registry.token, token);
    });
  });

  group('etag', () {
    test('is strong, quoted, and stable', () {
      final resource = register();
      expect(resource.etag, startsWith('"'));
      expect(resource.etag, endsWith('"'));
      expect(resource.etag, isNot(startsWith('W/')));
      expect(resource.etag, resource.etag);
    });

    test('changes with size, mtime, path and server', () {
      final base = register().etag;
      expect(register(size: 1001).etag, isNot(base));
      expect(
        register(modified: DateTime.utc(2027)).etag,
        isNot(base),
      );
      expect(register(path: 'Movies/other.mkv').etag, isNot(base));
      // The same path on a different server must not share a cache entry.
      expect(register(poolKey: 'other:445/media').etag, isNot(base));
    });

    test('does not leak the path, which goes to another app', () {
      final resource = register(path: 'Private/Taxes/2026/secret.mkv');
      expect(resource.etag, isNot(contains('secret')));
      expect(resource.etag, isNot(contains('Taxes')));
    });
  });

  group('urlFor', () {
    test('is token / id / filename, with the extension last', () {
      final url = registry.urlFor(register(), 5123);
      expect(url.scheme, 'http');
      expect(url.host, '127.0.0.1');
      expect(url.port, 5123);
      expect(url.pathSegments, [registry.token, '1', 'clip.mkv']);
    });

    test('percent-encodes a name with spaces and emoji', () {
      final url = registry.urlFor(register(path: 'a/film 🎬.mkv'), 1);
      expect(url.pathSegments.last, 'film 🎬.mkv');
      // The wire form must be encoded, but still end in the extension.
      expect(url.toString(), contains('%F0%9F%8E%AC'));
      expect(url.toString(), endsWith('.mkv'));
    });
  });

  test('contentType comes from the MIME map', () {
    expect(register(path: 'a.mkv').contentType, 'video/x-matroska');
    expect(register(path: 'b.mp4').contentType, 'video/mp4');
  });

  test('toString redacts the path', () {
    final text = register(path: 'Private/Taxes/secret.mkv').toString();
    expect(text, isNot(contains('Private')));
    expect(text, contains('secret.mkv'));
  });
}

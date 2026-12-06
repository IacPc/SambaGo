import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Section 12 of the spec: "An automated test proves that no credentials or
/// tokens reach the logs." This is that test.
void main() {
  late AppLog log;

  setUp(() {
    secretRegistry.clear();
    log = AppLog()..install(verbosity: LogVerbosity.verbose);
  });

  tearDown(() async {
    await log.dispose();
    secretRegistry.clear();
  });

  group('no credential or token reaches the log', () {
    const password = 'correct-horse-battery-staple';
    const token = 'YWJjZGVmZ2hpamtsbW5vcA';

    test('a registered password is scrubbed wherever it appears', () {
      secretRegistry.register(password);
      // Every shape a password has been seen to leak in.
      Logger('test')
        ..info('connecting with password=$password')
        ..info('url: smb://alice:$password@nas.local/share')
        ..warning('auth failed for payload {"pass":"$password"}')
        ..severe('boom', Exception('bad password: $password'));

      final text = log.exportAsText();
      expect(
        text,
        isNot(contains(password)),
        reason: 'the password must not appear anywhere in the log',
      );
      expect(text, contains(SecretRegistry.redactedMarker));
      expect(log.records, hasLength(4));
    });

    test('a registered stream token is scrubbed', () {
      secretRegistry.register(token);
      Logger('test').info(
        'serving http://127.0.0.1:5123/$token/7/clip.mkv',
      );
      expect(log.exportAsText(), isNot(contains(token)));
    });

    test('a secret registered after the fact still scrubs later records', () {
      final logger = Logger('test')..info('before: $password');
      // The early record was emitted while the registry was empty, so this
      // asserts the ordering requirement: register the secret the moment it
      // exists, which is what the credential store does.
      secretRegistry.register(password);
      logger.info('after: $password');
      final lines = log.records.map((r) => r.message).toList();
      expect(lines[1], isNot(contains(password)));
    });

    test('a longer secret containing a shorter one leaves no fragment', () {
      secretRegistry
        ..register('hunter2')
        ..register('hunter2-extended-passphrase');
      Logger('test').info('p=hunter2-extended-passphrase');
      final text = log.exportAsText();
      expect(text, isNot(contains('hunter2')));
      expect(text, isNot(contains('extended')));
    });

    test('very short secrets are not scrubbed, by design', () {
      // Scrubbing a 1-3 character password would mangle unrelated text, and
      // such a password cannot be protected by redaction anyway.
      secretRegistry.register('ab');
      expect(secretRegistry.length, 0);
    });

    test('an unregistered secret is not magically hidden', () {
      // Guards against a false sense of security: the registry is the
      // mechanism, so the credential store must actually use it.
      Logger('test').info('p=$password');
      expect(log.exportAsText(), contains(password));
    });
  });

  group('Redact helpers', () {
    test('path keeps only the last segment', () {
      expect(
        Redact.path('Movies/Private/2026/Holiday/clip.mkv'),
        '.../clip.mkv',
      );
      expect(Redact.path(r'Movies\clip.mkv'), '.../clip.mkv');
      expect(Redact.path('clip.mkv'), 'clip.mkv');
      expect(Redact.path(''), '<empty>');
      expect(Redact.path('/'), '<root>');
    });

    test('filename keeps only the extension', () {
      expect(Redact.filename('tax-return-2026.pdf'), '<file>.pdf');
      expect(Redact.filename('noextension'), '<file>');
    });

    test('secret keeps nothing at all', () {
      expect(Redact.secret('anything'), SecretRegistry.redactedMarker);
      expect(Redact.secret(null), SecretRegistry.redactedMarker);
    });

    test('identifier keeps a short correlating prefix', () {
      expect(Redact.identifier('abcdefghij'), 'abcd***');
      expect(Redact.identifier('ab'), 'ab***');
    });

    test('host keeps only the suffix', () {
      expect(Redact.host('nas.local'), '*.local');
      expect(Redact.host('files.example.com'), '*.com');
      expect(Redact.host('nas'), '<host>');
      expect(Redact.host(''), '<empty>');
    });

    test('proxyUrl removes the token segment but keeps the shape', () {
      final url = Uri.parse('http://127.0.0.1:5123/sEcReTtOkEn/7/clip.mkv');
      final redacted = Redact.proxyUrl(url);
      expect(redacted, isNot(contains('sEcReTtOkEn')));
      expect(redacted, contains('127.0.0.1:5123'));
      expect(redacted, contains('clip.mkv'));
    });
  });

  group('SmbTarget', () {
    test('never puts the password in toString', () {
      const target = SmbTarget(
        host: 'nas.local',
        share: 'media',
        username: 'alice',
        password: 'correct-horse-battery-staple',
      );
      final text = target.toString();
      expect(text, isNot(contains('correct-horse')));
      expect(text, contains('<redacted>'));
      // The non-secret parts stay legible, so a log entry is still useful.
      expect(text, contains('nas.local'));
      expect(text, contains('alice'));
    });

    test('says so when there is no password at all', () {
      const target = SmbTarget(host: 'h', share: 's', useGuest: true);
      expect(target.toString(), contains('<none>'));
      expect(target.toString(), contains('guest'));
    });
  });

  test('the export buffer is capped', () {
    final small = AppLog(bufferSize: 10)..install();
    final logger = Logger('test');
    for (var i = 0; i < 50; i++) {
      logger.info('record $i');
    }
    expect(small.records, hasLength(10));
    expect(small.records.last.message, 'record 49');
    expect(small.exportAsText(), isNot(contains('record 0')));
  });
}

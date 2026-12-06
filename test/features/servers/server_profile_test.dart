// The form's validation rules and the profile-to-target mapping. Both are
// pure, so they are tested here rather than by pumping a widget.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/smb/smb_repository.dart';

void main() {
  group('host validation', () {
    test('accepts the shapes section 4.1 lists', () {
      for (final host in [
        'nas',
        'nas.local',
        'files.example.com',
        '192.168.1.10',
        '::1',
        'fe80::1ff:fe23:4567:890a',
        '[::1]',
        '[fe80::1]',
      ]) {
        expect(
          ServerProfileValidator.host(host),
          isNull,
          reason: '$host should be accepted',
        );
      }
    });

    test('rejects an empty host', () {
      expect(ServerProfileValidator.host(''), HostProblem.empty);
      expect(ServerProfileValidator.host('   '), HostProblem.empty);
    });

    test(
      'rejects a scheme, because the port and share are separate fields',
      () {
        expect(
          ServerProfileValidator.host('smb://nas.local'),
          HostProblem.hasScheme,
        );
      },
    );

    test('rejects a UNC path or a trailing share', () {
      expect(ServerProfileValidator.host(r'\\nas\media'), HostProblem.hasPath);
      expect(
        ServerProfileValidator.host('nas.local/media'),
        HostProblem.hasPath,
      );
    });

    test('rejects a host with a port glued on', () {
      // Accepting this would connect to the port in the *other* field and
      // quietly ignore what was typed here.
      expect(
        ServerProfileValidator.host('nas.local:1445'),
        HostProblem.hasPort,
      );
      expect(
        ServerProfileValidator.host('192.168.1.10:445'),
        HostProblem.hasPort,
      );
    });

    test('does not mistake an IPv6 literal for a host with a port', () {
      // `::1:1445` is itself a valid address, which is exactly why a naive
      // "contains a colon" check gets this wrong.
      expect(ServerProfileValidator.host('::1'), isNull);
      expect(ServerProfileValidator.host('2001:db8::1'), isNull);
      expect(ServerProfileValidator.host('::1:1445'), isNull);
    });

    test('rejects a space', () {
      expect(ServerProfileValidator.host('my nas'), HostProblem.hasSpace);
    });
  });

  group('port validation', () {
    test('treats blank as "use the default"', () {
      expect(ServerProfileValidator.port(''), isNull);
      expect(ServerProfileValidator.port('  '), isNull);
    });

    test('accepts a port in range', () {
      for (final port in ['1', '445', '1445', '65535']) {
        expect(ServerProfileValidator.port(port), isNull, reason: port);
      }
    });

    test('rejects a non-number', () {
      expect(ServerProfileValidator.port('445a'), PortProblem.notANumber);
      expect(ServerProfileValidator.port('four'), PortProblem.notANumber);
    });

    test('rejects a port outside 1-65535', () {
      expect(ServerProfileValidator.port('0'), PortProblem.outOfRange);
      expect(ServerProfileValidator.port('65536'), PortProblem.outOfRange);
      expect(ServerProfileValidator.port('-1'), PortProblem.outOfRange);
    });
  });

  group('share validation', () {
    test('treats blank as absent, because a default share is optional', () {
      expect(ServerProfileValidator.share(''), isNull);
    });

    test('accepts an ordinary share name', () {
      expect(ServerProfileValidator.share('media'), isNull);
      expect(ServerProfileValidator.share(r'C$'), isNull);
    });

    test('rejects a separator', () {
      expect(
        ServerProfileValidator.share('media/films'),
        ShareProblem.hasSeparator,
      );
      expect(
        ServerProfileValidator.share(r'media\films'),
        ShareProblem.hasSeparator,
      );
    });

    test('rejects characters SMB cannot express', () {
      // Shares the rule with SmbPath rather than keeping a second copy, so
      // the form cannot promise a name the wire will refuse.
      expect(
        ServerProfileValidator.share('what?'),
        ShareProblem.illegalCharacter,
      );
      expect(
        ServerProfileValidator.share('a*b'),
        ShareProblem.illegalCharacter,
      );
    });
  });

  group('username requirement', () {
    test('is required when not a guest', () {
      expect(
        ServerProfileValidator.needsUsername(useGuest: false, username: ''),
        isTrue,
      );
      expect(
        ServerProfileValidator.needsUsername(useGuest: false, username: ' '),
        isTrue,
      );
    });

    test('is not required for a guest', () {
      expect(
        ServerProfileValidator.needsUsername(useGuest: true, username: ''),
        isFalse,
      );
    });
  });

  group('target building', () {
    const authenticated = ServerProfile(
      id: 'abc',
      displayName: 'NAS',
      host: 'nas.local',
      port: 1445,
      username: 'alice',
      domain: 'WORKGROUP',
    );

    test('carries host, port, share and credentials', () {
      final target = authenticated.target(share: 'media', password: 'pw');
      expect(target.host, 'nas.local');
      expect(target.port, 1445);
      expect(target.share, 'media');
      expect(target.username, 'alice');
      expect(target.password, 'pw');
      expect(target.domain, 'WORKGROUP');
    });

    test('sends no credentials at all for a guest profile', () {
      const guest = ServerProfile(
        id: 'g',
        displayName: '',
        host: 'nas.local',
        useGuest: true,
        username: 'left-over',
      );
      // A username left behind from before the guest switch must not be
      // sent: it would turn an anonymous session into a failed login.
      final target = guest.target(share: 'public', password: 'stale');
      expect(target.username, isNull);
      expect(target.password, isNull);
      expect(target.useGuest, isTrue);
      expect(target.signingRequired, isFalse, reason: 'ADR 0007');
    });

    test('treats a blank username or domain as absent', () {
      const blank = ServerProfile(
        id: 'b',
        displayName: '',
        host: 'nas',
        username: '  ',
        domain: '',
      );
      final target = blank.target(share: 'media');
      expect(target.username, isNull);
      expect(target.domain, isNull);
    });

    test('carries the security options through', () {
      const strict = ServerProfile(
        id: 's',
        displayName: '',
        host: 'nas',
        username: 'alice',
        minimumDialect: SmbDialect.smb3,
        encryption: true,
      );
      final target = strict.target(share: 'media');
      expect(target.security.minimumDialect, SmbDialect.smb3);
      expect(target.security.encryption, isTrue);
      expect(target.security.signing, isTrue);
      expect(target.signingRequired, isTrue);
    });

    test(r'tests the default share when there is one, and IPC$ otherwise', () {
      // A server that accepts a session but refuses the one share the user
      // cares about has not passed a connection test in any useful sense.
      expect(authenticated.shareToTest, r'IPC$');
      expect(
        authenticated.copyWith(defaultShare: 'media').shareToTest,
        'media',
      );
      expect(authenticated.copyWith(defaultShare: '  ').shareToTest, r'IPC$');
    });

    test('is connectable only with a host and either guest or a username', () {
      expect(authenticated.isConnectable, isTrue);
      expect(authenticated.copyWith(host: '').isConnectable, isFalse);
      expect(authenticated.copyWith(username: '').isConnectable, isFalse);
      expect(
        authenticated.copyWith(username: '', useGuest: true).isConnectable,
        isTrue,
      );
      expect(authenticated.copyWith(port: 0).isConnectable, isFalse);
      expect(authenticated.copyWith(port: 70000).isConnectable, isFalse);
    });

    test('falls back to the host when no display name was given', () {
      expect(authenticated.effectiveName, 'NAS');
      expect(
        authenticated.copyWith(displayName: '  ').effectiveName,
        'nas.local',
      );
    });
  });
}

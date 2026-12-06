// Section 5 wants SMB signing on by default; section 4.2 allows guest access.
// Those two requirements collide, and the collision is not obvious: a guest
// session cannot be signed at all, so requiring signing for one produces no
// session rather than an unsigned session. In M0 that cost an afternoon,
// because Samba reports it as ACCESS_DENIED at tree connect, which looks
// exactly like a permissions problem.
//
// These tests need no server, so the rule stays guarded even when the Samba
// matrix is down. The integration suite covers the same ground against a real
// server, but it skips itself when there is none -- which is precisely when a
// regression would slip through. The original bug survived its first encounter
// with the test suite for that reason: the guest integration tests existed and
// had never once run.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/smb/smb_repository.dart';

void main() {
  group('SmbTarget.signingRequired', () {
    test('is true for an authenticated target, which is the default', () {
      const target = SmbTarget(
        host: '192.0.2.10',
        share: 'media',
        username: 'someone',
        password: 'secret',
      );
      expect(target.security.signing, isTrue, reason: 'section 5 default');
      expect(target.signingRequired, isTrue);
    });

    test('is false for a guest target even though signing is on', () {
      const target = SmbTarget(
        host: '192.0.2.10',
        share: 'public',
        useGuest: true,
      );
      expect(
        target.security.signing,
        isTrue,
        reason: 'the request is unchanged; only its applicability differs',
      );
      expect(
        target.signingRequired,
        isFalse,
        reason: 'an anonymous session has no session key to sign with',
      );
    });

    // There is deliberately no separate "asks for signing explicitly" case.
    // `SmbSecurityOptions(signing: true)` *is* the default, so such a test
    // would feed `signingRequired` the identical value as the one above and
    // assert nothing new -- the analyzer said so, and it was right.

    test(
      'is false when signing is switched off for an authenticated target',
      () {
        const target = SmbTarget(
          host: '192.0.2.10',
          share: 'media',
          username: 'someone',
          password: 'secret',
          security: SmbSecurityOptions(signing: false),
        );
        expect(target.signingRequired, isFalse);
      },
    );

    test('does not leak the password when logged', () {
      const target = SmbTarget(
        host: '192.0.2.10',
        share: 'public',
        username: 'someone',
        password: 'hunter2',
      );
      expect(target.toString(), isNot(contains('hunter2')));
      expect(target.toString(), contains('<redacted>'));
    });
  });
}

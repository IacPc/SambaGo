import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/smb/smb_failure.dart';

void main() {
  group('NtStatus.kindOf', () {
    test('maps the Windows 11 24H2 defaults to their own messages', () {
      // Section 4.1 calls these out: signing required on
      // Pro/Enterprise/Education, guest refused on Pro. Both arrive looking
      // like a generic access failure, and both need their own remedy.
      expect(
        NtStatus.kindOf('STATUS_INVALID_SIGNATURE'),
        SmbFailureKind.signingRequired,
      );
      expect(
        NtStatus.kindOf('STATUS_ACCOUNT_RESTRICTION'),
        SmbFailureKind.guestDisabled,
      );
    });

    test('distinguishes a wrong password from a forbidden action', () {
      expect(
        NtStatus.kindOf('STATUS_LOGON_FAILURE'),
        SmbFailureKind.authenticationFailed,
      );
      expect(
        NtStatus.kindOf('STATUS_ACCESS_DENIED'),
        SmbFailureKind.accessDenied,
      );
    });

    test('maps a wrong share name', () {
      expect(
        NtStatus.kindOf('STATUS_BAD_NETWORK_NAME'),
        SmbFailureKind.shareNotFound,
      );
    });

    test('maps a DFS referral, which v1 does not follow', () {
      expect(
        NtStatus.kindOf('STATUS_PATH_NOT_COVERED'),
        SmbFailureKind.dfsReferralNotSupported,
      );
    });

    test('maps an unusable account separately from a wrong password', () {
      for (final status in [
        'STATUS_ACCOUNT_DISABLED',
        'STATUS_ACCOUNT_LOCKED_OUT',
        'STATUS_PASSWORD_EXPIRED',
        'STATUS_PASSWORD_MUST_CHANGE',
      ]) {
        expect(
          NtStatus.kindOf(status),
          SmbFailureKind.accountUnusable,
          reason: status,
        );
      }
    });

    test('maps the storage and locking failures', () {
      expect(NtStatus.kindOf('STATUS_DISK_FULL'), SmbFailureKind.noSpace);
      expect(
        NtStatus.kindOf('STATUS_SHARING_VIOLATION'),
        SmbFailureKind.sharingViolation,
      );
      expect(
        NtStatus.kindOf('STATUS_DIRECTORY_NOT_EMPTY'),
        SmbFailureKind.directoryNotEmpty,
      );
      expect(
        NtStatus.kindOf('STATUS_MEDIA_WRITE_PROTECTED'),
        SmbFailureKind.readOnly,
      );
    });

    test('accepts the NT_ prefix, hyphens and lower case', () {
      for (final spelling in [
        'STATUS_LOGON_FAILURE',
        'NT_STATUS_LOGON_FAILURE',
        'status_logon_failure',
        'STATUS-LOGON-FAILURE',
        'LOGON_FAILURE',
      ]) {
        expect(
          NtStatus.kindOf(spelling),
          SmbFailureKind.authenticationFailed,
          reason: spelling,
        );
      }
    });

    test('accepts a bare hex code, which is how libsmb2 reports some', () {
      expect(
        NtStatus.kindOf('0xC000006D'),
        SmbFailureKind.authenticationFailed,
      );
      expect(NtStatus.kindOf('C000006D'), SmbFailureKind.authenticationFailed);
      expect(NtStatus.kindOf('0xC00000CC'), SmbFailureKind.shareNotFound);
      expect(NtStatus.kindOf('0xC000A000'), SmbFailureKind.signingRequired);
    });

    test('an unmapped status is unknown, not an exception', () {
      expect(
        NtStatus.kindOf('STATUS_SOMETHING_NOBODY_HAS_SEEN'),
        SmbFailureKind.unknown,
      );
      expect(NtStatus.kindOf(''), SmbFailureKind.unknown);
      expect(NtStatus.kindOf('nonsense'), SmbFailureKind.unknown);
    });

    test('every mapped name canonicalises to itself', () {
      for (final name in NtStatus.byName.keys) {
        expect(NtStatus.canonicalName(name), name, reason: name);
      }
    });
  });

  group('SmbFailure', () {
    test('each kind has a distinct, non-empty message', () {
      // Section 4.1 acceptance: wrong password, wrong share, unreachable
      // host and guest-refused must each produce a *distinct* message.
      final messages = <String, SmbFailureKind>{};
      for (final kind in SmbFailureKind.values) {
        final failure = SmbFailure.of(kind);
        expect(failure.message, isNotEmpty, reason: kind.name);
        expect(
          messages.containsKey(failure.message),
          isFalse,
          reason:
              '${kind.name} shares a message with '
              '${messages[failure.message]?.name}',
        );
        messages[failure.message] = kind;
      }
      expect(messages, hasLength(SmbFailureKind.values.length));
    });

    test('the four acceptance cases differ from each other', () {
      final messages = {
        SmbFailure.of(SmbFailureKind.authenticationFailed).message,
        SmbFailure.of(SmbFailureKind.shareNotFound).message,
        SmbFailure.of(SmbFailureKind.hostUnreachable).message,
        SmbFailure.of(SmbFailureKind.guestDisabled).message,
      };
      expect(messages, hasLength(4));
    });

    test('retryability follows the kind', () {
      expect(SmbFailure.of(SmbFailureKind.timeout).isRetryable, isTrue);
      expect(SmbFailure.of(SmbFailureKind.connectionLost).isRetryable, isTrue);
      expect(
        SmbFailure.of(SmbFailureKind.authenticationFailed).isRetryable,
        isFalse,
      );
      expect(SmbFailure.of(SmbFailureKind.notFound).isRetryable, isFalse);
    });

    test('needsCredentials marks the cases that need a new password', () {
      expect(SmbFailureKind.authenticationFailed.needsCredentials, isTrue);
      expect(SmbFailureKind.guestDisabled.needsCredentials, isTrue);
      expect(SmbFailureKind.accountUnusable.needsCredentials, isTrue);
      expect(SmbFailureKind.notFound.needsCredentials, isFalse);
      expect(SmbFailureKind.accessDenied.needsCredentials, isFalse);
    });

    test('toFailure carries the step and the canonical status', () {
      final failure = NtStatus.toFailure(
        'nt_status_logon_failure',
        step: ConnectionStep.authentication,
      );
      expect(failure.kind, SmbFailureKind.authenticationFailed);
      expect(failure.step, ConnectionStep.authentication);
      expect(failure.ntStatus, 'STATUS_LOGON_FAILURE');
    });

    test('toString carries no path, only the kind and status', () {
      final text = NtStatus.toFailure(
        'STATUS_OBJECT_NAME_NOT_FOUND',
        step: ConnectionStep.treeConnect,
      ).toString();
      expect(text, contains('notFound'));
      expect(text, contains('STATUS_OBJECT_NAME_NOT_FOUND'));
      expect(text, isNot(contains('/')));
    });
  });

  group('ConnectionStep', () {
    test('runs in the order section 4.1 reports them', () {
      expect(ConnectionStep.values, [
        ConnectionStep.dns,
        ConnectionStep.tcp,
        ConnectionStep.dialect,
        ConnectionStep.authentication,
        ConnectionStep.treeConnect,
      ]);
    });

    test('next walks the sequence and stops at the end', () {
      expect(ConnectionStep.dns.next, ConnectionStep.tcp);
      expect(ConnectionStep.authentication.next, ConnectionStep.treeConnect);
      expect(ConnectionStep.treeConnect.next, isNull);
    });
  });
}

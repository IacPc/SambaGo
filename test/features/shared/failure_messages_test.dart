// Section 4.1 requires every common failure to carry a clear, actionable
// message, and names the Windows 11 24H2 defaults specifically. The mapping
// is exhaustive by construction (no default arm), so what is worth testing is
// that nothing maps to an empty or duplicated string in either locale.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:samba_go/l10n/generated/app_localizations_it.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';

void main() {
  final locales = <String, AppL10n>{'en': AppL10nEn(), 'it': AppL10nIt()};

  for (final MapEntry(key: tag, value: l10n) in locales.entries) {
    group('in $tag', () {
      test('every failure kind has a non-empty title', () {
        for (final kind in SmbFailureKind.values) {
          final message = FailureMessages.of(l10n, SmbFailure.of(kind));
          expect(
            message.title.trim(),
            isNotEmpty,
            reason: '$kind has no title',
          );
        }
      });

      test('every kind except cancelled offers a remedy', () {
        // A title alone is rarely actionable: "Access denied" tells a user
        // they have a problem, not which of four causes it is. Cancellation
        // is the one case with nothing useful to add.
        for (final kind in SmbFailureKind.values) {
          final message = FailureMessages.of(l10n, SmbFailure.of(kind));
          if (kind == SmbFailureKind.cancelled) {
            expect(message.hasRemedy, isFalse);
          } else {
            expect(message.hasRemedy, isTrue, reason: '$kind has no remedy');
          }
        }
      });

      test('titles are distinct, so two causes never read alike', () {
        // The acceptance criterion in section 4.1 is that wrong password,
        // wrong share, unreachable host and guest-refused each produce a
        // *distinct* message. Checking all of them costs nothing more.
        final titles = <String, SmbFailureKind>{};
        for (final kind in SmbFailureKind.values) {
          final title = FailureMessages.of(l10n, SmbFailure.of(kind)).title;
          expect(
            titles.containsKey(title),
            isFalse,
            reason: '$kind shares its title with ${titles[title]}',
          );
          titles[title] = kind;
        }
      });

      test('the four acceptance cases are mutually distinct', () {
        final titles = [
          SmbFailureKind.authenticationFailed,
          SmbFailureKind.shareNotFound,
          SmbFailureKind.hostUnreachable,
          SmbFailureKind.guestDisabled,
        ].map((k) => FailureMessages.of(l10n, SmbFailure.of(k)).title);
        expect(titles.toSet(), hasLength(4));
      });

      test('every connection step has a label', () {
        for (final step in ConnectionStep.values) {
          expect(
            FailureMessages.stepLabel(l10n, step).trim(),
            isNotEmpty,
            reason: '$step has no label',
          );
        }
      });

      test('step labels are distinct', () {
        // The whole point of reporting the step is that DNS, TCP and
        // authentication lead to different remedies.
        final labels = ConnectionStep.values
            .map((s) => FailureMessages.stepLabel(l10n, s))
            .toSet();
        expect(labels, hasLength(ConnectionStep.values.length));
      });
    });
  }

  group('technical detail', () {
    test('carries the NT status and the step when both are known', () {
      // These are the two facts that make a bug report useful and that a user
      // cannot be expected to describe.
      final message = FailureMessages.of(
        AppL10nEn(),
        SmbFailure.of(
          SmbFailureKind.shareNotFound,
          step: ConnectionStep.treeConnect,
          ntStatus: 'STATUS_BAD_NETWORK_NAME',
        ),
      );
      expect(message.technicalDetail, contains('STATUS_BAD_NETWORK_NAME'));
      expect(message.technicalDetail, contains('treeConnect'));
    });

    test('is absent when there is nothing to say', () {
      final message = FailureMessages.of(
        AppL10nEn(),
        SmbFailure.of(SmbFailureKind.unknown),
      );
      expect(message.technicalDetail, isNull);
    });

    test('keeps NT status out of the title, where it would mean nothing', () {
      final message = FailureMessages.of(
        AppL10nEn(),
        SmbFailure.of(
          SmbFailureKind.shareNotFound,
          ntStatus: 'STATUS_BAD_NETWORK_NAME',
        ),
      );
      expect(message.title, isNot(contains('STATUS')));
    });
  });

  group('non-SMB failures', () {
    test('a cancellation is reported as cancelled, with no remedy', () {
      final message = FailureMessages.of(AppL10nEn(), const CancelledFailure());
      expect(message.title, AppL10nEn().errCancelledTitle);
      expect(message.hasRemedy, isFalse);
    });

    test('an invalid path explains itself', () {
      final message = FailureMessages.of(
        AppL10nEn(),
        const InvalidPathFailure(
          message: 'That name is not allowed',
          technicalDetail: 'forbidden character: ?',
        ),
      );
      expect(message.title, AppL10nEn().browserNameNotOpenable);
      expect(message.remedy, 'That name is not allowed');
      expect(message.technicalDetail, contains('?'));
    });

    test('anything else uses its own message rather than a generic line', () {
      // `Failure.message` is written for a person already; overriding it
      // with "Something went wrong" would lose information.
      final message = FailureMessages.of(
        AppL10nEn(),
        const StorageFailure(message: 'Not enough space on the device'),
      );
      expect(message.title, 'Not enough space on the device');
    });

    test('offers the generic remedy only when retrying could help', () {
      expect(
        FailureMessages.of(
          AppL10nEn(),
          const StorageFailure(message: 'x', isRetryable: true),
        ).hasRemedy,
        isTrue,
      );
      expect(
        FailureMessages.of(
          AppL10nEn(),
          const StorageFailure(message: 'x'),
        ).hasRemedy,
        isFalse,
      );
    });
  });
}

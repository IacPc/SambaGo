// QD-12 / SRV-06: with no Secret Service the app must say why a password is
// not saved, and ask for it, as `UnavailableCredentialStore`'s own doc
// promises. Driven through the real screens, providers and server repository;
// only the SMB server is faked (and made to refuse a missing password the way
// a real one does).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/core/secret_service.dart';
import 'package:samba_go/features/browser/ui/shares_screen.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/servers/ui/server_form_screen.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

import 'harness.dart';

/// A server that wants the password `secret` and says so like a real one.
class _PasswordProtected extends FakeSmbRepository {
  new(this.password);

  final String? password;

  @override
  Future<Result<List<SmbShare>>> listShares(
    SmbTarget target, {
    CancelToken? cancel,
  }) async {
    if (target.password != 'secret') {
      return Err(SmbFailure.of(SmbFailureKind.authenticationFailed));
    }
    return await super.listShares(target, cancel: cancel);
  }
}

void main() {
  group('on the server form', () {
    testWidgets('says passwords will not be saved, and why', (tester) async {
      await pumpApp(
        tester,
        const ServerFormScreen(),
        surface: const Size(420, 1400),
        overrides: [
          credentialStoreProvider.overrideWithValue(
            UnavailableCredentialStore(),
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('keyring'), findsOneWidget);
    });

    testWidgets('is silent when a keyring is there', (tester) async {
      await pumpApp(
        tester,
        const ServerFormScreen(),
        surface: const Size(420, 1400),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('keyring'), findsNothing);
    });
  });

  group('on a share list that wants a password', () {
    Future<UnavailableCredentialStore> pumpShares(WidgetTester tester) async {
      final store = UnavailableCredentialStore();
      await pumpApp(
        tester,
        const SharesScreen(profileId: 'p1'),
        profiles: [aProfile()],
        sessions: (_) => _PasswordProtected('secret'),
        overrides: [credentialStoreProvider.overrideWithValue(store)],
      );
      await tester.pumpAndSettle();
      return store;
    }

    testWidgets('explains why, instead of only "access denied"', (
      tester,
    ) async {
      await pumpShares(tester);

      expect(find.textContaining('keyring'), findsOneWidget);
    });

    testWidgets('asks for the password, and uses it', (tester) async {
      await pumpShares(tester);
      expect(find.text('public'), findsNothing);

      await tester.tap(find.text('Enter password'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'secret');
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();

      expect(find.text('public'), findsOneWidget);
    });
  });

  group('the session password', () {
    test('is used for this run and never counts as a saved password', () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final store = UnavailableCredentialStore();
      final repository = DriftServerRepository(
        database: db,
        credentialStore: store,
      );
      await repository.save(
        const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
        password: 'typed-in-the-form',
      );
      // The form's password is dropped: there is nowhere to keep it.
      expect(await repository.passwordFor('s1'), isNull);

      await repository.rememberForSession('s1', 'secret');

      expect(await repository.passwordFor('s1'), 'secret');
      expect(await repository.hasPassword('s1'), isFalse);
      // A new run starts with nothing.
      final restarted = DriftServerRepository(
        database: db,
        credentialStore: UnavailableCredentialStore(),
      );
      expect(await restarted.passwordFor('s1'), isNull);
    });
  });
}

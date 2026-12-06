// The form carries section 4.1's validation rules and the guest interaction
// from ADR 0007, both of which are invisible until a user types the wrong
// thing. These are the cases that matter.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/servers/ui/server_form_screen.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';

import 'harness.dart';

void main() {
  final en = AppL10nEn();

  Future<FakeServerRepository> pumpForm(
    WidgetTester tester, {
    String? profileId,
    List<dynamic> profiles = const [],
    FakeServerRepository? repository,
  }) async {
    final repo = await pumpApp(
      tester,
      ServerFormScreen(profileId: profileId),
      repository: repository,
      surface: const Size(420, 1400),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('a new form opens clean, not covered in errors', (tester) async {
    await pumpForm(tester);
    expect(find.text(en.formNewServer), findsOne);
    expect(find.text(en.valHostEmpty), findsNothing);
  });

  group('validation', () {
    testWidgets('rejects a host with a port glued on', (tester) async {
      // Accepting it would connect to whatever the port field says and
      // silently ignore what was typed here.
      await pumpForm(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formHost),
        'nas.local:1445',
      );
      await tester.pumpAndSettle();
      expect(find.text(en.valHostPort), findsOne);
    });

    testWidgets('rejects an smb:// prefix', (tester) async {
      await pumpForm(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formHost),
        'smb://nas.local',
      );
      await tester.pumpAndSettle();
      expect(find.text(en.valHostScheme), findsOne);
    });

    testWidgets('accepts a bare IPv6 literal', (tester) async {
      // `::1` is full of colons and must not be mistaken for a host:port.
      await pumpForm(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formHost),
        '2001:db8::1',
      );
      await tester.pumpAndSettle();
      expect(find.text(en.valHostPort), findsNothing);
      expect(find.text(en.valHostEmpty), findsNothing);
    });

    testWidgets('rejects a port outside the valid range', (tester) async {
      await pumpForm(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formPort),
        '70000',
      );
      await tester.pumpAndSettle();
      expect(find.text(en.valPortRange), findsOne);
    });

    testWidgets('requires a username unless connecting as guest', (
      tester,
    ) async {
      await pumpForm(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formHost),
        'nas.local',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formUsername),
        '',
      );
      await tester.pumpAndSettle();
      expect(find.text(en.valUsernameRequired), findsOne);
    });
  });

  group('guest', () {
    testWidgets('removes the credential fields rather than greying them', (
      tester,
    ) async {
      // A greyed-out username still reads as something that will be sent.
      await pumpForm(tester);
      expect(find.widgetWithText(TextFormField, en.formUsername), findsOne);

      await tester.tap(find.widgetWithText(SwitchListTile, en.formUseGuest));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, en.formUsername), findsNothing);
      expect(find.widgetWithText(TextFormField, en.formPassword), findsNothing);
    });

    testWidgets('disables signing and explains why', (tester) async {
      // ADR 0007: an anonymous session has no key to sign with, so leaving
      // the switch on would imply a protection that is not there.
      await pumpForm(tester);
      await tester.tap(find.widgetWithText(SwitchListTile, en.formUseGuest));
      await tester.pumpAndSettle();

      final signing = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, en.formSigning),
      );
      expect(signing.onChanged, isNull, reason: 'cannot be toggled');
      expect(find.text(en.formSigningGuestHelp), findsOne);
    });
  });

  group('saving', () {
    testWidgets('will not save an invalid form', (tester) async {
      final repo = await pumpForm(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formHost),
        'smb://nas',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, en.actionSave));
      await tester.pumpAndSettle();
      expect(await repo.loadAll(), isEmpty);
    });

    testWidgets('stores the profile and the typed password', (tester) async {
      final repo = await pumpForm(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formDisplayName),
        'Media NAS',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formHost),
        'nas.local',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formPort),
        '1445',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formUsername),
        'alice',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, en.formPassword),
        'hunter2',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, en.actionSave));
      await tester.pumpAndSettle();

      final saved = (await repo.loadAll()).single;
      expect(saved.displayName, 'Media NAS');
      expect(saved.host, 'nas.local');
      expect(saved.port, 1445);
      expect(saved.username, 'alice');
      expect(repo.passwords[saved.id], 'hunter2');
    });

    testWidgets('clears a stored password when switched to guest', (
      tester,
    ) async {
      final repo = FakeServerRepository(profiles: [aProfile()]);
      repo.passwords['p1'] = 'hunter2';
      await pumpForm(tester, profileId: 'p1', repository: repo);

      await tester.tap(find.widgetWithText(SwitchListTile, en.formUseGuest));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, en.actionSave));
      await tester.pumpAndSettle();

      // A credential nothing will ever use is still a credential on the
      // device.
      expect(repo.passwords, isEmpty);
    });

    testWidgets('leaves a stored password alone when the field is untouched', (
      tester,
    ) async {
      // The form never receives the existing password, so an edit that did
      // not touch the field must not wipe it.
      final repo = FakeServerRepository(profiles: [aProfile()]);
      repo.passwords['p1'] = 'hunter2';
      await pumpForm(tester, profileId: 'p1', repository: repo);

      await tester.enterText(
        find.widgetWithText(TextFormField, en.formDisplayName),
        'Renamed',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, en.actionSave));
      await tester.pumpAndSettle();

      expect(repo.passwords['p1'], 'hunter2');
    });
  });

  group('editing an existing profile', () {
    testWidgets('fills the fields from the saved server', (tester) async {
      await pumpForm(
        tester,
        profileId: 'p1',
        repository: FakeServerRepository(profiles: [aProfile(port: 1445)]),
      );
      expect(find.text('Media NAS'), findsOne);
      expect(find.text('nas.local'), findsOne);
      expect(find.text('1445'), findsOne);
      expect(find.text('alice'), findsOne);
    });

    testWidgets('says the password is saved rather than showing it', (
      tester,
    ) async {
      final repo = FakeServerRepository(profiles: [aProfile()]);
      repo.passwords['p1'] = 'hunter2';
      await pumpForm(tester, profileId: 'p1', repository: repo);

      // The UI has no reason to hold a credential it only needs to know the
      // existence of -- but a blank field must not look like a lost password.
      expect(find.text(en.formPasswordKept), findsOne);
      expect(find.text('hunter2'), findsNothing);
    });

    testWidgets('shows a loading state while the profile is read', (
      tester,
    ) async {
      final repo = FakeServerRepository(profiles: [aProfile()])
        ..delay = const Duration(seconds: 2);
      await pumpApp(
        tester,
        const ServerFormScreen(profileId: 'p1'),
        repository: repo,
      );
      await tester.pump();
      // Opening with empty fields and filling them in under the user's
      // typing would lose whatever they typed first.
      expect(find.byType(CircularProgressIndicator), findsOne);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('nas.local'), findsOne);
    });
  });

  testWidgets('asks before discarding unsaved changes', (tester) async {
    await pumpForm(
      tester,
      profileId: 'p1',
      repository: FakeServerRepository(profiles: [aProfile()]),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, en.formDisplayName),
      'Changed',
    );
    await tester.pumpAndSettle();

    // Predictive back: PopScope reports the gesture rather than blocking it,
    // so the dialog appears after the pop has already been requested.
    final popScope = popScopeOf(tester);
    expect(popScope.canPop, isFalse, reason: 'dirty form holds the gesture');

    popScope.onPopInvokedWithResult?.call(false, null);
    await tester.pumpAndSettle();
    expect(find.text(en.formDiscardTitle), findsOne);
  });

  testWidgets('lets an unchanged form be left without asking', (tester) async {
    await pumpForm(
      tester,
      profileId: 'p1',
      repository: FakeServerRepository(profiles: [aProfile()]),
    );
    expect(popScopeOf(tester).canPop, isTrue);
  });
}

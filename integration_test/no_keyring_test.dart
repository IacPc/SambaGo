/// SRV-06 (tier L). Run with `run_linux.sh ... --no-keyring`, which hides the
/// D-Bus session; the tests FAIL if a keyring is in fact present, so they
/// cannot pass by accident under the normal run.
@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Text;
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/secret_service.dart';

import 'support/harness.dart';

Future<void> addServerWithPassword(WidgetTester tester) async {
  await tap(tester, find.text(en.actionAdd));
  await waitFor(tester, find.text(en.formNewServer));
  await enterField(tester, en.formDisplayName, 'QA bare');
  await enterField(tester, en.formHost, matrixHost);
  await enterField(tester, en.formPort, '$matrixPort');
  await enterField(tester, en.formUsername, matrixUser);
  await enterField(tester, en.formPassword, matrixPassword);
  await tap(tester, find.text(en.actionSave));
  await settle(tester, ms: 3000);
}

String screenText() => find
    .byType(Text)
    .evaluate()
    .map((e) => (e.widget as Text).data ?? '')
    .join(' | ');

void main() {
  initBinding();

  testWidgets('SRV-06a: no Secret Service: app starts, saves the server, '
      'stores no password, logs why', (tester) async {
    await requireMatrix();
    expect(await hasSecretService(), isFalse,
        reason: 'run with --no-keyring; a keyring is present');
    final logs = LogTap();
    addTearDown(logs.close);
    final c = await launchApp(tester, keyring: false);
    await waitFor(tester, find.text(en.serversEmpty));
    await addServerWithPassword(tester);

    final servers = await c.read(serverRepositoryProvider).loadAll();
    expect(servers, hasLength(1), reason: 'the server itself still saves');
    expect(await c.read(serverRepositoryProvider).passwordFor(servers.single.id), isNull);
    expect(await c.read(serverRepositoryProvider).hasPassword(servers.single.id), isFalse);
    expect(logs.contains('no keyring: the password for a server was not saved'), isTrue);
    expect(logs.lines.any((l) => l.contains(matrixPassword)), isFalse);
    // ignore: avoid_print
    print('L-RESULT| SRV-06a screen after save: ${screenText()}');
  });

  testWidgets('SRV-06b: the user is told why passwords are not saved',
      (tester) async {
    await requireMatrix();
    expect(await hasSecretService(), isFalse);
    await launchApp(tester, keyring: false);
    await waitFor(tester, find.text(en.actionAdd));
    await addServerWithPassword(tester);
    final text = screenText().toLowerCase();
    // ignore: avoid_print
    print('L-RESULT| SRV-06b screen: $text');
    expect(
      text.contains('keyring') || text.contains('saved') && text.contains('password'),
      isTrue,
      reason: 'plan SRV-06 expects the user to be told; screen shows: $text',
    );
  });
}

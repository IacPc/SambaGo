/// SRV-01, SRV-04, SRV-08 (tier L), driven through the real UI.
@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';

import 'support/harness.dart';

Future<void> addPrivateServer(WidgetTester tester, String name) async {
  await tap(tester, find.text(en.actionAdd));
  await waitFor(tester, find.text(en.formNewServer));
  await enterField(tester, en.formDisplayName, name);
  await enterField(tester, en.formHost, matrixHost);
  await enterField(tester, en.formPort, '$matrixPort');
  await enterField(tester, en.formUsername, matrixUser);
  await enterField(tester, en.formPassword, matrixPassword);
  await tap(tester, find.text(en.actionSave));
}

void main() {
  initBinding();

  testWidgets('SRV-01 + SRV-04 + SRV-08: add, restart, edit, delete', (
    tester,
  ) async {
    await requireMatrix();
    final logs = LogTap();
    addTearDown(logs.close);
    expect(await keyringPresent(), isTrue, reason: 'this test needs a keyring');

    var c = await launchApp(tester);
    await waitFor(tester, find.text(en.serversEmpty));

    await addPrivateServer(tester, 'QA private');
    // Saving lands on the share list, which has connected for real.
    await waitFor(tester, find.text('private'), what: 'the share list');
    expect(find.text('public'), findsOneWidget);

    var servers = await c.read(serverRepositoryProvider).loadAll();
    expect(servers, hasLength(1));
    final id = servers.single.id;
    expect(servers.single.host, matrixHost);
    expect(await c.read(serverRepositoryProvider).passwordFor(id), matrixPassword);

    // ---- restart: a cold start over the same files
    await closeApp(tester);
    c = await launchApp(tester);
    await waitFor(tester, find.text('QA private'));
    expect(
      find.textContaining('$matrixHost:$matrixPort'),
      findsWidgets,
      reason: 'the subtitle shows host:port and the user',
    );
    expect(
      await c.read(serverRepositoryProvider).passwordFor(id),
      matrixPassword,
      reason: 'SRV-01: the password survives a restart',
    );

    // ---- SRV-04 edit
    await tap(tester, find.byTooltip(en.actionEdit));
    await waitFor(tester, find.text(en.serversEdit));
    await enterField(tester, en.formDisplayName, 'QA renamed');
    await tap(tester, find.text(en.actionSave));
    await waitFor(tester, find.text('QA renamed'));
    servers = await c.read(serverRepositoryProvider).loadAll();
    expect(servers.single.displayName, 'QA renamed');
    expect(
      await c.read(serverRepositoryProvider).passwordFor(id),
      matrixPassword,
      reason: 'editing without touching the password keeps it',
    );

    // ---- SRV-08: nothing the app logged contains the password
    expect(
      logs.lines.any((l) => l.contains(matrixPassword)),
      isFalse,
      reason: 'SRV-08: the password is in the log',
    );

    // ---- SRV-04 delete (long press, confirm)
    await closeApp(tester);
    c = await launchApp(tester);
    await waitFor(tester, find.text('QA renamed'));
    await tester.longPress(find.text('QA renamed'));
    await settle(tester);
    await waitFor(tester, find.text(en.serverDeleteBody));
    await tap(tester, find.text(en.actionDelete));
    await waitFor(tester, find.text(en.serversEmpty));
    expect(await c.read(serverRepositoryProvider).loadAll(), isEmpty);
    expect(
      await c.read(credentialStoreProvider).has(id),
      isFalse,
      reason: 'SRV-04: deleting removes the stored password',
    );
    expect(logs.lines.any((l) => l.contains(matrixPassword)), isFalse);
  });
}

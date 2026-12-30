/// BRW-06 (tier L): pull to refresh after a change made from elsewhere.
@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import 'support/harness.dart';

void main() {
  initBinding();

  testWidgets('BRW-06 pull to refresh shows a change made elsewhere', (
    tester,
  ) async {
    await requireMatrix();
    await launchApp(tester);
    final repo = DartSmb2Repository(
      target: SmbTarget(
        host: matrixHost,
        share: 'private',
        port: matrixPort,
        username: matrixUser,
        password: matrixPassword,
      ),
    );
    addTearDown(repo.disconnect);
    final ext = SmbPath.parseOrThrow('qa-l-external.txt');
    addTearDown(() => repo.delete(ext));

    await waitFor(tester, find.text(en.serversEmpty));
    await tap(tester, find.text(en.actionAdd));
    await waitFor(tester, find.text(en.formNewServer));
    await enterField(tester, en.formDisplayName, 'QA refresh');
    await enterField(tester, en.formHost, matrixHost);
    await enterField(tester, en.formPort, '$matrixPort');
    await enterField(tester, en.formUsername, matrixUser);
    await enterField(tester, en.formPassword, matrixPassword);
    await tap(tester, find.text(en.actionSave));
    await waitFor(tester, find.text('private'));
    await tap(tester, find.text('private'));
    await waitFor(tester, find.text(en.browserFilterHint));
    await waitFor(tester, find.text('hello.txt'));

    final file = File('$sandboxHome/ext.txt')..writeAsStringSync('external');
    await repo.upload(file.path, ext, conflict: ConflictPolicy.overwrite);
    expect(find.text('qa-l-external.txt'), findsNothing);

    await tester.fling(find.text('hello.txt'), const Offset(0, 500), 1200);
    await settle(tester, ms: 2500);
    expect(
      find.text('qa-l-external.txt'),
      findsOneWidget,
      reason: 'the listing did not pick up the external file after a pull',
    );
    expect(find.byIcon(Icons.error_outline), findsNothing);
  });
}

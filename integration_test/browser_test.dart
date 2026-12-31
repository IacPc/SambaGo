/// BRW-01/02/06/07 and TRF-01 (tier L), driven through the real UI against the
/// container matrix. Files are created only under `private/qa-l-*` on the
/// container, and removed.
@Tags(['integration'])
library;

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart' show AppBar, Icons, ListTile, Text, TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import 'support/harness.dart';

SmbTarget privateTarget() => SmbTarget(
  host: matrixHost,
  share: 'private',
  port: matrixPort,
  username: matrixUser,
  password: matrixPassword,
);

Future<void> addServer(WidgetTester tester, String name) async {
  await tap(tester, find.text(en.actionAdd));
  await waitFor(tester, find.text(en.formNewServer));
  await enterField(tester, en.formDisplayName, name);
  await enterField(tester, en.formHost, matrixHost);
  await enterField(tester, en.formPort, '$matrixPort');
  await enterField(tester, en.formUsername, matrixUser);
  await enterField(tester, en.formPassword, matrixPassword);
  await tap(tester, find.text(en.actionSave));
}

Future<void> openShare(WidgetTester tester, String share) async {
  await waitFor(tester, find.text(share), what: 'share $share');
  await tap(tester, find.text(share));
}

void main() {
  initBinding();

  testWidgets('BRW-01/02/06/07 + TRF-01 through the real UI', (tester) async {
    await requireMatrix();
    final c = await launchApp(tester);
    final repo = DartSmb2Repository(target: privateTarget());
    addTearDown(repo.disconnect);
    final scratch = SmbPath.parseOrThrow('qa-l-folder');
    final results = <String>[];
    final knownDefects = <String>[];
    addTearDown(() async {
      await repo.delete(scratch, recursive: true);
      await repo.delete(SmbPath.parseOrThrow('qa-l-renamed'), recursive: true);
    });

    await waitFor(tester, find.text(en.serversEmpty));
    await addServer(tester, 'QA browse');

    // ---- BRW-01: servers -> shares -> folder; share list shows the three
    await waitFor(tester, find.text('public'));
    expect(find.text('private'), findsOneWidget);
    expect(find.text('encrypted'), findsOneWidget);
    results.add('BRW-01 shares listed: public, private, encrypted');

    await openShare(tester, 'public');
    await waitFor(tester, find.text('bigfolder'), what: 'public root listing');
    // folders first (default): 'bigfolder' row sits above the first image
    final folderY = tester.getTopLeft(find.text('bigfolder')).dy;
    final fileY = tester.getTopLeft(find.text('bench_parse.jpg')).dy;
    expect(folderY, lessThan(fileY), reason: 'BRW-02: folders first');
    results.add('BRW-01 folder listing; BRW-02 folders first');

    // ---- BRW-02: live filter
    await tester.enterText(find.byType(TextField).first, 'hello');
    await settle(tester);
    expect(find.text('hello.txt'), findsOneWidget);
    expect(find.text('bench_parse.jpg'), findsNothing, reason: 'live filter');
    await tap(tester, find.byTooltip(en.browserClearFilter));
    expect(find.text('bench_parse.jpg'), findsOneWidget);
    results.add('BRW-02 live filter and clear');

    // ---- BRW-02: sort by size, both directions: the order of two files flips
    Future<void> sortBy(String label) async {
      await tap(tester, find.byTooltip(en.browserSortBy));
      await tap(tester, find.text(label).last);
      await settle(tester);
    }

    String firstFile() {
      final hits = find
          .textContaining('.jpg')
          .evaluate()
          .where((e) => (e.widget as Text).data!.endsWith('.jpg'))
          .toList()
        ..sort((p, q) => tester.getTopLeft(find.byWidget(p.widget)).dy
            .compareTo(tester.getTopLeft(find.byWidget(q.widget)).dy));
      return (hits.first.widget as Text).data!;
    }

    await sortBy(en.browserSortSize);
    final first = firstFile();
    await sortBy(en.browserSortSize); // same key again reverses
    final second = firstFile();
    expect(first, isNot(second), reason: 'BRW-02: size sort reverses ($first vs $second)');
    results.add('BRW-02 sort by size, both directions');

    // ---- BRW-02: grid and back
    await tap(tester, find.byTooltip(en.browserViewGrid));
    expect(find.text('bench_parse.jpg'), findsOneWidget);
    await tap(tester, find.byTooltip(en.browserViewList));
    results.add('BRW-02 list/grid toggle');

    // ---- TRF-01: download a 1 MiB file through the row menu; compare hash
    await tester.enterText(find.byType(TextField).first, 'pattern-1MiB');
    await settle(tester);
    await waitFor(tester, find.text('pattern-1MiB.bin'), what: 'filtered row');
    final rowMenu = find.descendant(
      of: find.ancestor(of: find.text('pattern-1MiB.bin'), matching: find.byType(ListTile)),
      matching: find.byIcon(Icons.more_vert),
    );
    await tap(tester, rowMenu);
    await tap(tester, find.text(en.browserDownload));
    final docs = Directory('${sandboxHome}/docs');
    final landed = File('${docs.path}/pattern-1MiB.bin');
    final end = DateTime.now().add(const Duration(seconds: 40));
    while (DateTime.now().isBefore(end) &&
        !(landed.existsSync() && landed.lengthSync() == 1048576)) {
      await tester.pump(const Duration(milliseconds: 200));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(landed.existsSync(), isTrue, reason: 'TRF-01: file landed in ${docs.path}');
    final pubRepo = DartSmb2Repository(
      target: SmbTarget(host: matrixHost, share: 'public', port: matrixPort, useGuest: true),
    );
    addTearDown(pubRepo.disconnect);
    final remote = (await pubRepo.readAll(SmbPath.parseOrThrow('pattern-1MiB.bin')) as Ok).value as List<int>;
    expect(sha256.convert(landed.readAsBytesSync()), sha256.convert(remote));
    results.add('TRF-01 1 MiB downloaded via UI, SHA-256 matches, in ${docs.path}');

    // ---- BRW-07 on private: new folder, rename, delete with confirmation
    await tester.pageBack();
    await settle(tester);
    await waitFor(tester, find.text('private'));
    await openShare(tester, 'private');
    await waitFor(tester, find.text(en.browserFilterHint));
    await tap(tester, find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.more_vert)));
    await tap(tester, find.text(en.browserNewFolder));
    await waitFor(tester, find.text(en.browserNewFolderName));
    await tester.enterText(find.byType(TextField).last, 'qa-l-folder');
    await tap(tester, find.text(en.browserNewFolderCreate));
    await waitGone(tester, find.text(en.browserNewFolderName));
    await waitFor(tester, find.text('qa-l-folder'));
    expect((await repo.exists(scratch) as Ok).value, isTrue, reason: 'folder exists on the share');
    results.add('BRW-07 create folder (on the share)');

    // rename
    final folderRow = find.ancestor(of: find.text('qa-l-folder'), matching: find.byType(ListTile));
    await tap(tester, find.descendant(of: folderRow, matching: find.byIcon(Icons.more_vert)));
    await tap(tester, find.text(en.browserRename));
    await waitFor(tester, find.text(en.browserRenameTo));
    await tester.enterText(find.byType(TextField).last, 'qa-l-renamed');
    await tap(tester, find.text(en.browserRenameSave).last);
    await waitGone(tester, find.text(en.browserRenameTo));
    await waitFor(tester, find.text('qa-l-renamed'));
    expect((await repo.exists(SmbPath.parseOrThrow('qa-l-renamed')) as Ok).value, isTrue);
    expect((await repo.exists(scratch) as Ok).value, isFalse);
    results.add('BRW-07 rename (verified on the share)');

    // delete non-empty? first a plain folder: confirmation dialog
    final renamedRow = find.ancestor(of: find.text('qa-l-renamed'), matching: find.byType(ListTile));
    await tap(tester, find.descendant(of: renamedRow, matching: find.byIcon(Icons.more_vert)));
    await tap(tester, find.text(en.browserDelete));
    await waitFor(tester, find.text(en.actionDelete));
    // cancel first: nothing deleted
    await tap(tester, find.text(en.actionCancel));
    expect((await repo.exists(SmbPath.parseOrThrow('qa-l-renamed')) as Ok).value, isTrue, reason: 'cancel deletes nothing');
    await tap(tester, find.descendant(of: renamedRow, matching: find.byIcon(Icons.more_vert)));
    await tap(tester, find.text(en.browserDelete));
    await waitFor(tester, find.text(en.actionDelete));
    await tap(tester, find.text(en.actionDelete).last);
    await waitGone(tester, find.text('qa-l-renamed'));
    expect((await repo.exists(SmbPath.parseOrThrow('qa-l-renamed')) as Ok).value, isFalse);
    results.add('BRW-07 delete asks first; cancel deletes nothing; confirm deletes');

    // ignore: avoid_print
    for (final r in results) { print('L-RESULT| $r'); }
    // ignore: avoid_print
    for (final d in knownDefects.where((d) => d.isNotEmpty)) { print('L-DEFECT| $d'); }
    expect(c, isNotNull);
    expect(results.where((r) => r.contains('FAIL')), isEmpty, reason: results.join('\n'));
  });
}

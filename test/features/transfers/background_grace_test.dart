// Section 7's iOS background reprieve: "`beginBackgroundTask` for a short
// grace period; on iOS 26+, `BGContinuedProcessingTask` for user-initiated
// transfers ... Treat it as best effort: it can expire, so checkpoint and
// resume on the next foreground."
//
// Three things are worth testing and one is worth testing hard. The reprieve
// has to be taken when work starts and released when it ends, because iOS
// terminates an app that holds a background task open past its deadline -- so
// a leak here is not wasteful, it is a crash. And an expiry has to produce a
// checkpoint, because that is the entire point of being told.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/application/background_grace.dart';
import 'package:samba_go/features/transfers/application/background_grace_text.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/platform/background_task.g.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/fake_connectivity.dart';
import '../../support/platform_stubs.dart';

/// A reprieve the test grants, withdraws and counts.
class FakeGrace implements BackgroundGrace {
  new({this.granted = BackgroundGrant.graceOnly});

  /// What [begin] reports.
  BackgroundGrant granted;

  int begins = 0;
  int ends = 0;

  /// The title and detail of the last request, as iOS would show them.
  String? lastTitle;
  String? lastDetail;

  /// Progress fractions reported to the system UI.
  final progressReports = <double>[];

  final _expiring = StreamController<void>.broadcast();

  /// Whether a reprieve is outstanding.
  bool get isHeld => begins > ends;

  /// Takes the reprieve away, as iOS does without warning.
  void expire() => _expiring.add(null);

  @override
  Future<BackgroundGrant> begin({
    required String title,
    required String detail,
  }) async {
    begins++;
    lastTitle = title;
    lastDetail = detail;
    return granted;
  }

  @override
  Future<void> progress(double fraction) async => progressReports.add(fraction);

  @override
  Future<void> end() async => ends++;

  @override
  Stream<void> get expiring => _expiring.stream;
}

class _NoCredentials implements CredentialStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<bool> has(String profileId) async => false;

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _Sessions implements TransferSessions {
  new(this._repository);

  final SmbRepository _repository;

  @override
  Future<Result<SmbRepository>> sessionFor(
    String serverId,
    String share,
  ) async => Ok(_repository);

  @override
  Future<void> closeAll() async {}
}

void main() {
  late Directory root;
  late AppDatabase db;
  late DriftTransferRepository transfers;
  late FakeSmbRepository smb;
  late FakeConnectivity connectivity;
  late FakeGrace grace;
  late TransferQueue queue;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('grace');
    db = AppDatabase.memory();
    transfers = DriftTransferRepository(database: db);
    final servers = DriftServerRepository(
      database: db,
      credentialStore: _NoCredentials(),
    );
    await servers.save(
      const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
    );
    smb = FakeSmbRepository();
    connectivity = FakeConnectivity();
    grace = FakeGrace();
    queue = TransferQueue(
      repository: transfers,
      sessions: _Sessions(smb),
      partDirectory: Directory('${root.path}/parts')..createSync(),
      uploadSource: stubUploadSource(Directory('${root.path}/parts')),
      destination: () => DirectoryDestination(
        directory: Directory('${root.path}/out')..createSync(),
      ),
      connectivity: connectivity,
      background: grace,
      backgroundText: const BackgroundGraceText(
        title: 'SambaGo',
        detail: 'Scaricamento di 2 file',
      ),
    );
  });

  tearDown(() async {
    await queue.dispose();
    connectivity.dispose();
    await db.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// Bytes that depend on their position, so a resume at the wrong offset
  /// produces a file that differs rather than one that happens to match.
  Uint8List pattern(int size) =>
      Uint8List.fromList(List.generate(size, (i) => (i * 31 + 7) & 0xFF));

  Future<TransferItem> enqueue({String name = 'a.mp4', int size = 4000}) {
    smb.addNode(name, FakeNode.file(bytes: pattern(size)));
    return queue.enqueueDownload(
      serverId: 's1',
      share: 'media',
      remotePath: name,
      fileName: name,
    );
  }

  Future<void> waitFor(Future<bool> Function() test, {String? reason}) async {
    for (var i = 0; i < 400; i++) {
      if (await test()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail(reason ?? 'condition never became true');
  }

  group('taking and releasing the reprieve', () {
    test('an idle queue holds none', () async {
      await queue.start();

      expect(grace.begins, 0);
      expect(grace.isHeld, isFalse);
    });

    test('work takes one', () async {
      await enqueue();
      await queue.start();

      await waitFor(() async => grace.begins > 0);

      expect(grace.lastTitle, 'SambaGo');
      expect(grace.lastDetail, 'Scaricamento di 2 file');
    });

    test('and it is released when the work is done', () async {
      // The one that matters most: iOS terminates an app that holds a
      // background task open past its deadline, so a leak here is a crash
      // rather than a waste.
      await enqueue();
      await queue.start();

      await waitFor(
        () async =>
            (await transfers.load((await transfers.loadAll()).first.id))
                ?.state ==
            TransferState.completed,
      );
      await waitFor(() async => !grace.isHeld);

      expect(grace.ends, grace.begins);
    });

    test('two transfers take one reprieve, not two', () async {
      // The reprieve is per-queue, not per-transfer: `beginBackgroundTask`
      // hands out an identifier each time, and ending only the last would
      // leak the first.
      // Two distinct files, so the queue really has two items.
      await enqueue();
      await enqueue(name: 'b.mp4');
      await queue.start();

      await waitFor(() async => grace.begins > 0);

      expect(grace.begins, 1);
    });

    test('stopping releases it', () async {
      await enqueue();
      await queue.start();
      await waitFor(() async => grace.isHeld);

      await queue.stop();

      expect(grace.isHeld, isFalse);
    });

    test('and so does disposing', () async {
      await enqueue();
      await queue.start();
      await waitFor(() async => grace.isHeld);

      await queue.dispose();

      expect(grace.isHeld, isFalse);
    });
  });

  group('when the reprieve expires', () {
    test('the queue checkpoints rather than being killed mid-write', () async {
      // Section 7: "it can expire, so checkpoint and resume on the next
      // foreground." The checkpoint is the same `stop` that Android's
      // `Service.onTimeout` uses: two platforms taking execution away for
      // different reasons, one correct response.
      final item = await enqueue(size: 2_000_000);
      await queue.start();
      await waitFor(() async => grace.isHeld);

      grace.expire();
      await waitFor(
        () async =>
            (await transfers.load(item.id))?.state == TransferState.paused,
        reason: 'the transfer was never checkpointed',
      );

      expect(queue.isStarted, isFalse);
    });

    test('and leaves it resumable, not failed', () async {
      // Paused, not failed: section 4.3's resume depends on the row still
      // being runnable, and a user whose transfer "failed" because they
      // locked their phone would have to start again.
      final item = await enqueue(size: 2_000_000);
      await queue.start();
      await waitFor(() async => grace.isHeld);

      grace.expire();
      await waitFor(
        () async =>
            (await transfers.load(item.id))?.state == TransferState.paused,
      );

      final state = (await transfers.load(item.id))!.state;
      expect(state.isRunnable || state == TransferState.paused, isTrue);
      expect(state, isNot(TransferState.failed));
    });

    test('the reprieve is released on the way out', () async {
      await enqueue(size: 2_000_000);
      await queue.start();
      await waitFor(() async => grace.isHeld);

      grace.expire();
      await waitFor(() async => !grace.isHeld);

      expect(grace.ends, grace.begins);
    });

    test('an expiry with nothing running is harmless', () async {
      await queue.start();

      grace.expire();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(grace.ends, grace.begins);
    });
  });

  group('what the grant says', () {
    test('a refused reprieve does not stop the transfer', () async {
      // Section 7: "Below iOS 26, transfers pause when the app is suspended
      // and resume on return." In the foreground they run regardless, so a
      // grant of `none` must not be treated as a failure.
      grace.granted = BackgroundGrant.none;
      final item = await enqueue();
      await queue.start();

      await waitFor(
        () async =>
            (await transfers.load(item.id))?.state == TransferState.completed,
      );
    });

    test('and nor does a continued one change the path', () async {
      grace.granted = BackgroundGrant.continued;
      final item = await enqueue();
      await queue.start();

      await waitFor(
        () async =>
            (await transfers.load(item.id))?.state == TransferState.completed,
      );
    });
  });

  group('the platform implementations', () {
    test('Android grants nothing, which is correct and not a stub', () async {
      // Android has a foreground service (section 6.2), a stronger guarantee
      // than a reprieve: it runs until stopped rather than expiring. Sharing
      // one abstraction would mean an interface whose guarantees are the
      // weaker of the two everywhere.
      const android = NoBackgroundGrace();

      expect(
        await android.begin(title: 'a', detail: 'b'),
        BackgroundGrant.none,
      );
      await expectLater(android.end(), completes);
      expect(await android.expiring.isEmpty, isTrue);
    });

    test('the fallback text is English, for the service isolate', () {
      // Not a default anyone should reach in production: iOS renders these,
      // so untranslated text would be visible. It exists so that a test
      // constructing a queue need not carry two strings it does not care
      // about.
      const text = BackgroundGraceText.fallback();

      expect(text.title, isNotEmpty);
      expect(text.detail, isNotEmpty);
    });
  });
}

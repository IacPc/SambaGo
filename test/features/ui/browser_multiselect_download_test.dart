// QD-13: multi-select Download queued one file of N.
//
// The selection bar ended the selection (which unmounts the bar) and then kept
// using the bar's `ref` for every file after the first. This drives the real
// browser screen, the real selection controller and a real coordinator over an
// in-memory database, and counts the rows that reach the queue.
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/ui/browser_screen.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/platform_stubs.dart';
import 'harness.dart';

void main() {
  const location = BrowseLocation(profileId: 'p1', share: 'media');

  testWidgets('QD-13 multi-select Download queues every selected file', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final transfers = DriftTransferRepository(database: db);
    // Transfers reference a server row, so one has to exist in this database.
    await tester.runAsync(
      () =>
          DriftServerRepository(
            database: db,
            credentialStore: _NoCredentials(),
          ).save(
            const ServerProfile(
              id: 'p1',
              displayName: 'NAS',
              host: 'nas.local',
            ),
          ),
    );
    final parts = Directory.systemTemp.createTempSync('qd13');
    addTearDown(() => parts.deleteSync(recursive: true));
    final coordinator = TransfersCoordinator(
      runtime: TransferRuntime(
        queue: TransferQueue(
          repository: transfers,
          sessions: _NoSessions(),
          partDirectory: parts,
          uploadSource: stubUploadSource(parts),
          destination: _NowhereDestination.new,
          connectivity: _AlwaysOnline(),
        ),
        repository: transfers,
        database: null,
      ),
      host: _LocalHost(),
      isAndroid: false,
    );
    addTearDown(coordinator.dispose);

    final smb = FakeSmbRepository()
      ..addNode('a.txt', FakeNode.text('a'))
      ..addNode('b.txt', FakeNode.text('b'))
      ..addNode('c.txt', FakeNode.text('c'))
      ..addNode('d.txt', FakeNode.text('d'));
    await pumpApp(
      tester,
      const BrowserScreen(location: location),
      profiles: [aProfile()],
      sessions: (_) => smb,
      surface: const Size(500, 1000),
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        transferRepositoryProvider.overrideWithValue(transfers),
        transfersCoordinatorProvider.overrideWith((ref) async => coordinator),
      ],
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.text('a.txt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.select_all));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.download_outlined));
    await tester.pumpAndSettle();

    // The queue's database work is real async I/O; give it time to land.
    final names = <String>{};
    for (var i = 0; i < 50 && names.length < 4; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        names
          ..clear()
          ..addAll((await transfers.loadAll()).map((e) => e.fileName));
      });
      await tester.pump();
    }
    expect(names, {'a.txt', 'b.txt', 'c.txt', 'd.txt'});
    expect(tester.takeException(), isNull);
  });
}

class _NoSessions implements TransferSessions {
  @override
  Future<Result<SmbRepository>> sessionFor(
    String serverId,
    String share,
  ) async => const Err(MissingTransferServerFailure());

  @override
  Future<void> closeAll() async {}
}

class _AlwaysOnline implements Connectivity {
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => const [
    ConnectivityResult.wifi,
  ];
}

class _NowhereDestination implements DownloadDestination {
  @override
  String get describe => 'nowhere';

  @override
  Future<Result<PublishedFile>> publish({
    required File partFile,
    required String fileName,
  }) async => const Err(StorageFailure(message: 'no'));

  @override
  Future<String> uniqueName(String fileName) async => fileName;
}

class _LocalHost implements BackgroundHost {
  @override
  String get describe => 'in-process';

  @override
  BackgroundHostPlacement get placement => BackgroundHostPlacement.thisIsolate;

  @override
  Future<bool> get isRunning async => true;

  /// Takes real time, like the platform call that starts a service or asks for
  /// the notification permission: a frame lands while it is pending.
  @override
  Future<Result<BackgroundHostStart>> start(
    TransferNotificationText text,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return const Ok(BackgroundHostStart(started: true));
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> publishProgress(QueueSnapshot snapshot) async {}
}

class _NoCredentials implements CredentialStore {
  @override
  Future<String?> read(String profileId) async => null;
  @override
  Future<void> write(String profileId, String password) async {}
  @override
  Future<void> delete(String profileId) async {}
  @override
  Future<bool> has(String profileId) async => false;
}

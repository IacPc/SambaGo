// The transfer UI. Driven through the real providers with a fake coordinator,
// so the screen, the tile and the indicator are the code under test.
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/features/transfers_ui/ui/transfer_indicator.dart';
import 'package:samba_go/features/transfers_ui/ui/transfers_screen.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../support/platform_stubs.dart';
import 'harness.dart' show FakeServerRepository;

void main() {
  late AppDatabase db;
  late DriftTransferRepository transfers;
  late StreamController<TransferEvent> events;
  late List<TransferItem> items;

  setUp(() async {
    db = AppDatabase.memory();
    transfers = DriftTransferRepository(database: db);
    events = StreamController<TransferEvent>.broadcast();
    items = <TransferItem>[];
  });

  tearDown(() async {
    await events.close();
    await db.close();
  });

  /// Puts an item in the list the screen will be shown.
  ///
  /// Built rather than inserted: the screen's list comes from a provider that
  /// is overridden below, because leaving a drift stream open across the
  /// widget tear-down leaves a pending timer the test framework reports as a
  /// failure. The stored rows the screen reads are exactly these.
  TransferItem add({
    String id = 't1',
    String fileName = 'film.mkv',
    TransferState state = TransferState.running,
    int bytesDone = 0,
    int? totalBytes = 4096,
    SmbFailure? failure,
  }) {
    final item = TransferItem(
      id: id,
      direction: TransferDirection.download,
      serverId: 'p1',
      share: 'media',
      remotePath: 'films/$fileName',
      fileName: fileName,
      createdAt: DateTime.now().toUtc(),
      bytesDone: bytesDone,
      totalBytes: totalBytes,
      state: state,
      failure: failure,
    );
    items.add(item);
    return item;
  }

  /// A real coordinator over the in-memory database.
  ///
  /// `TransfersCoordinator` is final and cannot be faked, and there is no
  /// reason to: with a host that stays in-process and a queue that never
  /// opens a session, the screen drives the genuine command path.
  TransfersCoordinator buildCoordinator() {
    final parts = Directory.systemTemp.createTempSync('transfers_ui_test');
    addTearDown(() {
      if (parts.existsSync()) parts.deleteSync(recursive: true);
    });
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
    return coordinator;
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    Widget child = const TransfersScreen(),
    QueueSnapshot? snapshot,
    double textScale = 1,
    Size surface = const Size(500, 900),
  }) async {
    await tester.binding.setSurfaceSize(surface);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final coordinator = buildCoordinator();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          serverRepositoryProvider.overrideWithValue(FakeServerRepository()),
          transferRepositoryProvider.overrideWithValue(transfers),
          transfersCoordinatorProvider.overrideWith((ref) async => coordinator),
          transferListProvider.overrideWith((ref) => Stream.value(items)),
          // The screen reads live rates from the event stream and the stored
          // rows from the database, so both are supplied rather than stubbing
          // the screen's own view of them.
          transferEventsProvider.overrideWith((ref) async* {
            if (snapshot != null) {
              yield TransferEvent(revision: 1, snapshot: snapshot);
            }
            yield* events.stream;
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppL10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppL10n.supportedLocales,
          // Section 8's "text scaling to 200 %", delivered through
          // MediaQuery because that is how the platform delivers it.
          builder: (context, inner) => MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: inner ?? const SizedBox.shrink(),
          ),
          home: child,
        ),
      ),
    );
    // Three pumps, not one. The event stream is an async generator, so its
    // first value lands a microtask after the first listen, and the snapshot
    // provider that derives from it rebuilds on the frame after that.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('TransfersScreen', () {
    testWidgets('says so when there is nothing to show', (tester) async {
      await pumpScreen(tester);

      expect(find.text('No transfers yet'), findsOne);
      expect(
        find.text('Files you download from a share show up here.'),
        findsOne,
      );
    });

    testWidgets('lists an unfinished transfer under Active', (tester) async {
      add(fileName: 'a film.mkv', bytesDone: 1024);
      await pumpScreen(tester);

      expect(find.text('Active'), findsOne);
      expect(find.text('a film.mkv'), findsOne);
      expect(find.text('Finished'), findsNothing);
    });

    testWidgets('separates finished transfers from active ones', (
      tester,
    ) async {
      add(id: 'a', fileName: 'running.mkv');
      add(
        id: 'b',
        fileName: 'done.mkv',
        state: TransferState.completed,
        bytesDone: 4096,
      );
      await pumpScreen(tester);

      expect(find.text('Active'), findsOne);
      expect(find.text('Finished'), findsOne);
      expect(find.text('running.mkv'), findsOne);
      expect(find.text('done.mkv'), findsOne);
    });

    testWidgets('shows a failure reason rather than just "Failed"', (
      tester,
    ) async {
      add(
        state: TransferState.failed,
        failure: SmbFailure.of(SmbFailureKind.accessDenied),
      );
      await pumpScreen(tester);

      // "Failed" tells the user nothing they can act on; the mapped reason
      // does, and it is already localised for the error views.
      expect(find.textContaining('Access denied'), findsOne);
    });

    testWidgets('a paused transfer offers resume, not pause', (tester) async {
      add(state: TransferState.paused, bytesDone: 1024);
      await pumpScreen(tester);

      expect(find.byTooltip('Resume'), findsOne);
      expect(find.byTooltip('Pause'), findsNothing);
    });

    testWidgets('a failed transfer offers retry', (tester) async {
      add(
        state: TransferState.failed,
        failure: SmbFailure.of(SmbFailureKind.timeout),
      );
      await pumpScreen(tester);

      // Same move as resume, named for what the user is actually doing.
      expect(find.byTooltip('Retry'), findsOne);
    });

    testWidgets('a running transfer offers pause and cancel', (tester) async {
      add(bytesDone: 1024);
      await pumpScreen(tester);

      expect(find.byTooltip('Pause'), findsOne);
      expect(find.byTooltip('Cancel transfer'), findsOne);
    });

    testWidgets('a finished transfer offers nothing to steer', (tester) async {
      add(state: TransferState.completed, bytesDone: 4096);
      await pumpScreen(tester);

      expect(find.byTooltip('Pause'), findsNothing);
      expect(find.byTooltip('Resume'), findsNothing);
      expect(find.byTooltip('Cancel transfer'), findsNothing);
    });

    testWidgets('live progress overrides the stored byte count', (
      tester,
    ) async {
      add();
      await pumpScreen(
        tester,
        snapshot: QueueSnapshot(
          running: [
            RunningTransfer(
              item: TransferItem(
                id: 't1',
                direction: TransferDirection.download,
                serverId: 'p1',
                share: 'media',
                remotePath: 'films/film.mkv',
                fileName: 'film.mkv',
                createdAt: DateTime.now().toUtc(),
                bytesDone: 2048,
                totalBytes: 4096,
                state: TransferState.running,
              ),
              rate: const TransferRate(
                bytesPerSecond: 1024,
                eta: Duration(seconds: 2),
              ),
            ),
          ],
          queued: 0,
          waitingForNetwork: 0,
          paused: 0,
          failed: 0,
          bytesDone: 2048,
          bytesTotal: 4096,
          combinedRate: 1024,
        ),
      );

      // The row would otherwise step in 4 MiB jumps, which is how often the
      // worker flushes its progress to the database.
      expect(find.textContaining('2.0 KiB of 4.0 KiB'), findsOne);
      expect(find.textContaining('1.0 KiB/s'), findsOne);
      expect(find.textContaining('0:02 left'), findsOne);
    });

    testWidgets('a paused transfer claims no speed or ETA', (tester) async {
      add(state: TransferState.paused, bytesDone: 2048);
      await pumpScreen(tester);

      expect(find.textContaining('Paused'), findsOne);
      // No live row for it, so nothing to report -- and a paused transfer
      // still claiming "1 KiB/s, 0:02 left" would be a lie.
      expect(find.textContaining('/s'), findsNothing);
      expect(find.textContaining('left'), findsNothing);
    });

    testWidgets('an idle queue offers no batch actions', (tester) async {
      await pumpScreen(tester);

      expect(find.byType(PopupMenuButton<void>), findsNothing);
    });

    testWidgets('a busy queue offers batch actions', (tester) async {
      add(bytesDone: 1024);
      await pumpScreen(
        tester,
        snapshot: const QueueSnapshot(
          running: [],
          queued: 1,
          waitingForNetwork: 0,
          paused: 0,
          failed: 0,
          bytesDone: 0,
          bytesTotal: 4096,
          combinedRate: 0,
        ),
      );

      expect(find.byType(PopupMenuButton<void>), findsOne);
    });

    testWidgets('cancelling everything asks first', (tester) async {
      add(bytesDone: 1024);
      await pumpScreen(
        tester,
        snapshot: const QueueSnapshot(
          running: [],
          queued: 1,
          waitingForNetwork: 0,
          paused: 0,
          failed: 0,
          bytesDone: 0,
          bytesTotal: 4096,
          combinedRate: 0,
        ),
      );

      // Fixed pumps rather than `pumpAndSettle`: the indicator's
      // CircularProgressIndicator animates for as long as it exists, so
      // settling never happens.
      await tester.tap(find.byType(PopupMenuButton<void>));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Cancel all'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Partly downloaded files are discarded, so this one asks; a single
      // row's cancel does not.
      expect(find.text('Cancel every unfinished transfer?'), findsOne);
    });
  });

  group('TransferIndicator', () {
    testWidgets('is absent when the queue is idle', (tester) async {
      await pumpScreen(
        tester,
        child: Scaffold(appBar: AppBar(actions: const [TransferIndicator()])),
      );

      // A permanent icon showing zero transfers is noise on every screen.
      expect(find.byType(IconButton), findsNothing);
    });

    testWidgets('shows how many transfers are unfinished', (tester) async {
      await pumpScreen(
        tester,
        child: Scaffold(appBar: AppBar(actions: const [TransferIndicator()])),
        snapshot: const QueueSnapshot(
          running: [],
          queued: 2,
          waitingForNetwork: 0,
          paused: 1,
          failed: 0,
          bytesDone: 512,
          bytesTotal: 2048,
          combinedRate: 0,
        ),
      );

      expect(find.text('3'), findsOne);
      expect(find.byType(CircularProgressIndicator), findsOne);
    });

    testWidgets('reads as one thing to a screen reader', (tester) async {
      await pumpScreen(
        tester,
        child: Scaffold(appBar: AppBar(actions: const [TransferIndicator()])),
        snapshot: const QueueSnapshot(
          running: [],
          queued: 1,
          waitingForNetwork: 0,
          paused: 0,
          failed: 0,
          bytesDone: 0,
          bytesTotal: 100,
          combinedRate: 0,
        ),
      );

      // Section 8's TalkBack pass: without the wrapping label the badge is
      // read as a bare digit next to an unlabelled icon.
      expect(find.bySemanticsLabel('Transfers, 1 transfer'), findsOne);
    });
  });

  group('accessibility (section 8)', () {
    // The same four guideline checks the central audit in
    // test/features/accessibility/accessibility_test.dart applies to every
    // other screen. They live here because this screen needs a database, a
    // coordinator and an event stream, and a second copy of that scaffolding
    // would drift from this one.
    testWidgets('touch targets are at least 48 dp', (tester) async {
      add(bytesDone: 1024);
      add(id: 't2', fileName: 'photo.jpg', state: TransferState.queued);
      await pumpScreen(tester);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('text contrast is sufficient', (tester) async {
      add(bytesDone: 1024);
      await pumpScreen(tester);

      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });

    testWidgets('everything tappable is labelled', (tester) async {
      // The precondition for screen-reader traversal: an unlabelled button is
      // announced as "button" and nothing else. On this screen that would be
      // a pause or a cancel the user cannot tell apart.
      add(bytesDone: 1024);
      add(id: 't2', fileName: 'photo.jpg', state: TransferState.paused);
      await pumpScreen(tester);

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('and it survives 200 % text on a small phone', (tester) async {
      add(fileName: 'a-rather-long-file-name-for-a-film.mkv', bytesDone: 1024);

      await pumpScreen(tester, textScale: 2, surface: const Size(320, 568));

      expect(tester.takeException(), isNull);
    });
  });
}

/// Nothing connects in these tests, so no session is ever handed out.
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

/// A host that reports itself as the in-process one, so the coordinator keeps
/// the local controller and the screen's commands stay in this isolate.
class _LocalHost implements BackgroundHost {
  @override
  String get describe => 'in-process';

  @override
  BackgroundHostPlacement get placement => BackgroundHostPlacement.thisIsolate;

  @override
  Future<bool> get isRunning async => true;

  @override
  Future<Result<BackgroundHostStart>> start(
    TransferNotificationText text,
  ) async => const Ok(BackgroundHostStart(started: true));

  @override
  Future<void> stop() async {}

  @override
  Future<void> publishProgress(QueueSnapshot snapshot) async {}
}

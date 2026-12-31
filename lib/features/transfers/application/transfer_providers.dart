/// The transfer feature's dependency graph.
library;

import 'dart:async';

import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/features/transfers/application/destination_resolver.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers_ui/application/shared_files.dart';

part 'transfer_providers.g.dart';

/// The persistent transfer queue.
@Riverpod(keepAlive: true)
TransferRepository transferRepository(Ref ref) =>
    DriftTransferRepository(database: ref.watch(appDatabaseProvider));

/// Where downloads are published, and the user's choice about it.
@Riverpod(keepAlive: true)
DownloadDestinationResolver downloadDestinationResolver(Ref ref) =>
    DownloadDestinationResolver();

/// Files arriving from the system share sheet, staged out of the cache.
@Riverpod(keepAlive: true)
Future<SharedFileIntake> sharedFileIntake(Ref ref) async => SharedFileIntake(
  stagingDirectory:
      await TransferRuntimeBuilder.defaultUploadStagingDirectory(),
  source: Platform.isAndroid
      ? AndroidSharedFileSource()
      : const PluginSharedFileSource(),
);

/// The coordinator the UI commands transfers through.
///
/// Built once and kept: it owns the queue in this isolate, the background
/// host, and the subscription to whichever controller is in charge.
@Riverpod(keepAlive: true)
Future<TransfersCoordinator> transfersCoordinator(Ref ref) async {
  final runtime = await TransferRuntimeBuilder.build(
    // The UI isolate's database and repositories already exist, so the
    // runtime reuses them rather than opening a second connection inside the
    // same isolate. The service's isolate passes none of this and opens its
    // own, which is the case the builder's defaults are for.
    database: ref.watch(appDatabaseProvider),
    servers: ref.watch(serverRepositoryProvider),
    credentials: ref.watch(credentialStoreProvider),
    resolver: ref.watch(downloadDestinationResolverProvider),
  );
  final coordinator = TransfersCoordinator(runtime: runtime);
  ref.onDispose(coordinator.dispose);
  return coordinator;
}

/// Live counts and rates from the running queue.
///
/// Emits nothing until a transfer starts, so the app-bar indicator stays
/// absent rather than showing an empty one.
@Riverpod(keepAlive: true)
Stream<TransferEvent> transferEvents(Ref ref) async* {
  final coordinator = await ref.watch(transfersCoordinatorProvider.future);
  final seed = coordinator.latest;
  if (seed != null) yield seed;
  yield* coordinator.events;
}

/// The queue as the app bar's compact indicator needs it.
@Riverpod(keepAlive: true)
QueueSnapshot queueSnapshot(Ref ref) =>
    ref.watch(transferEventsProvider).value?.snapshot ?? QueueSnapshot.idle;

/// Every transfer, newest first, kept current.
///
/// Watches the database *and* the event revision. The revision matters when
/// the queue is in the foreground service: that isolate has its own database
/// connection, and drift only re-runs a stream query for writes made through
/// its own instance, so without the revision a service's progress would never
/// reach this list.
@Riverpod(keepAlive: true)
Stream<List<TransferItem>> transferList(Ref ref) {
  final repository = ref.watch(transferRepositoryProvider);
  final revision = ref.watch(transferEventsProvider).value?.revision;

  final controller = StreamController<List<TransferItem>>();
  final subscription = repository.watchAll().listen(
    controller.add,
    onError: controller.addError,
  );
  // One extra read per revision. The alternative -- polling -- would either
  // lag the notification or wake the UI when nothing had happened.
  if (revision != null) {
    repository.loadAll().then((items) {
      if (!controller.isClosed) controller.add(items);
    }).ignore();
  }
  ref.onDispose(() {
    subscription.cancel().ignore();
    controller.close().ignore();
  });
  return controller.stream;
}

// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'transfer_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The persistent transfer queue.

@ProviderFor(transferRepository)
final transferRepositoryProvider = TransferRepositoryProvider._();

/// The persistent transfer queue.

final class TransferRepositoryProvider
    extends
        $FunctionalProvider<
          TransferRepository,
          TransferRepository,
          TransferRepository
        >
    with $Provider<TransferRepository> {
  /// The persistent transfer queue.
  TransferRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'transferRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$transferRepositoryHash();

  @$internal
  @override
  $ProviderElement<TransferRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  TransferRepository create(Ref ref) {
    return transferRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TransferRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TransferRepository>(value),
    );
  }
}

String _$transferRepositoryHash() =>
    r'd9e2c6ba2470dc37049b9835d63a8451c8ade950';

/// Where downloads are published, and the user's choice about it.

@ProviderFor(downloadDestinationResolver)
final downloadDestinationResolverProvider =
    DownloadDestinationResolverProvider._();

/// Where downloads are published, and the user's choice about it.

final class DownloadDestinationResolverProvider
    extends
        $FunctionalProvider<
          DownloadDestinationResolver,
          DownloadDestinationResolver,
          DownloadDestinationResolver
        >
    with $Provider<DownloadDestinationResolver> {
  /// Where downloads are published, and the user's choice about it.
  DownloadDestinationResolverProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'downloadDestinationResolverProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$downloadDestinationResolverHash();

  @$internal
  @override
  $ProviderElement<DownloadDestinationResolver> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DownloadDestinationResolver create(Ref ref) {
    return downloadDestinationResolver(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DownloadDestinationResolver value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DownloadDestinationResolver>(value),
    );
  }
}

String _$downloadDestinationResolverHash() =>
    r'bb5c73a139213f0c745ae39e48226046093b4932';

/// Files arriving from the system share sheet, staged out of the cache.

@ProviderFor(sharedFileIntake)
final sharedFileIntakeProvider = SharedFileIntakeProvider._();

/// Files arriving from the system share sheet, staged out of the cache.

final class SharedFileIntakeProvider
    extends
        $FunctionalProvider<
          AsyncValue<SharedFileIntake>,
          SharedFileIntake,
          FutureOr<SharedFileIntake>
        >
    with $FutureModifier<SharedFileIntake>, $FutureProvider<SharedFileIntake> {
  /// Files arriving from the system share sheet, staged out of the cache.
  SharedFileIntakeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sharedFileIntakeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sharedFileIntakeHash();

  @$internal
  @override
  $FutureProviderElement<SharedFileIntake> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SharedFileIntake> create(Ref ref) {
    return sharedFileIntake(ref);
  }
}

String _$sharedFileIntakeHash() => r'348dfd1dfde89cf7638399a2234e79f9ee93ba4b';

/// The coordinator the UI commands transfers through.
///
/// Built once and kept: it owns the queue in this isolate, the background
/// host, and the subscription to whichever controller is in charge.

@ProviderFor(transfersCoordinator)
final transfersCoordinatorProvider = TransfersCoordinatorProvider._();

/// The coordinator the UI commands transfers through.
///
/// Built once and kept: it owns the queue in this isolate, the background
/// host, and the subscription to whichever controller is in charge.

final class TransfersCoordinatorProvider
    extends
        $FunctionalProvider<
          AsyncValue<TransfersCoordinator>,
          TransfersCoordinator,
          FutureOr<TransfersCoordinator>
        >
    with
        $FutureModifier<TransfersCoordinator>,
        $FutureProvider<TransfersCoordinator> {
  /// The coordinator the UI commands transfers through.
  ///
  /// Built once and kept: it owns the queue in this isolate, the background
  /// host, and the subscription to whichever controller is in charge.
  TransfersCoordinatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'transfersCoordinatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$transfersCoordinatorHash();

  @$internal
  @override
  $FutureProviderElement<TransfersCoordinator> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<TransfersCoordinator> create(Ref ref) {
    return transfersCoordinator(ref);
  }
}

String _$transfersCoordinatorHash() =>
    r'bed7b50ff9fd45874c53353526f66ed666feea4e';

/// Live counts and rates from the running queue.
///
/// Emits nothing until a transfer starts, so the app-bar indicator stays
/// absent rather than showing an empty one.

@ProviderFor(transferEvents)
final transferEventsProvider = TransferEventsProvider._();

/// Live counts and rates from the running queue.
///
/// Emits nothing until a transfer starts, so the app-bar indicator stays
/// absent rather than showing an empty one.

final class TransferEventsProvider
    extends
        $FunctionalProvider<
          AsyncValue<TransferEvent>,
          TransferEvent,
          Stream<TransferEvent>
        >
    with $FutureModifier<TransferEvent>, $StreamProvider<TransferEvent> {
  /// Live counts and rates from the running queue.
  ///
  /// Emits nothing until a transfer starts, so the app-bar indicator stays
  /// absent rather than showing an empty one.
  TransferEventsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'transferEventsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$transferEventsHash();

  @$internal
  @override
  $StreamProviderElement<TransferEvent> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<TransferEvent> create(Ref ref) {
    return transferEvents(ref);
  }
}

String _$transferEventsHash() => r'30d6df2d74f4a22d3b7624a8e09217e1d5ab8aa7';

/// The queue as the app bar's compact indicator needs it.

@ProviderFor(queueSnapshot)
final queueSnapshotProvider = QueueSnapshotProvider._();

/// The queue as the app bar's compact indicator needs it.

final class QueueSnapshotProvider
    extends $FunctionalProvider<QueueSnapshot, QueueSnapshot, QueueSnapshot>
    with $Provider<QueueSnapshot> {
  /// The queue as the app bar's compact indicator needs it.
  QueueSnapshotProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'queueSnapshotProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$queueSnapshotHash();

  @$internal
  @override
  $ProviderElement<QueueSnapshot> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  QueueSnapshot create(Ref ref) {
    return queueSnapshot(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(QueueSnapshot value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<QueueSnapshot>(value),
    );
  }
}

String _$queueSnapshotHash() => r'4f704611d2e1b9bbdc30c2ff0b97f4f77279372e';

/// Every transfer, newest first, kept current.
///
/// Watches the database *and* the event revision. The revision matters when
/// the queue is in the foreground service: that isolate has its own database
/// connection, and drift only re-runs a stream query for writes made through
/// its own instance, so without the revision a service's progress would never
/// reach this list.

@ProviderFor(transferList)
final transferListProvider = TransferListProvider._();

/// Every transfer, newest first, kept current.
///
/// Watches the database *and* the event revision. The revision matters when
/// the queue is in the foreground service: that isolate has its own database
/// connection, and drift only re-runs a stream query for writes made through
/// its own instance, so without the revision a service's progress would never
/// reach this list.

final class TransferListProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<TransferItem>>,
          List<TransferItem>,
          Stream<List<TransferItem>>
        >
    with
        $FutureModifier<List<TransferItem>>,
        $StreamProvider<List<TransferItem>> {
  /// Every transfer, newest first, kept current.
  ///
  /// Watches the database *and* the event revision. The revision matters when
  /// the queue is in the foreground service: that isolate has its own database
  /// connection, and drift only re-runs a stream query for writes made through
  /// its own instance, so without the revision a service's progress would never
  /// reach this list.
  TransferListProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'transferListProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$transferListHash();

  @$internal
  @override
  $StreamProviderElement<List<TransferItem>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<TransferItem>> create(Ref ref) {
    return transferList(ref);
  }
}

String _$transferListHash() => r'4d6377757cf8fc9571abf6abbdd44d7c11a78982';

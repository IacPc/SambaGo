// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'thumbnail_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where thumbnails are kept on disk.

@ProviderFor(thumbnailStore)
final thumbnailStoreProvider = ThumbnailStoreProvider._();

/// Where thumbnails are kept on disk.

final class ThumbnailStoreProvider
    extends $FunctionalProvider<ThumbnailStore, ThumbnailStore, ThumbnailStore>
    with $Provider<ThumbnailStore> {
  /// Where thumbnails are kept on disk.
  ThumbnailStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'thumbnailStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$thumbnailStoreHash();

  @$internal
  @override
  $ProviderElement<ThumbnailStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ThumbnailStore create(Ref ref) {
    return thumbnailStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ThumbnailStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ThumbnailStore>(value),
    );
  }
}

String _$thumbnailStoreHash() => r'310863c17e1f7e8db7d1e2192e10fdb270e01536';

/// Whether the network is metered.
///
/// Its own provider so a test, and a platform without `connectivity_plus`,
/// can answer without a platform channel.

@ProviderFor(networkCost)
final networkCostProvider = NetworkCostProvider._();

/// Whether the network is metered.
///
/// Its own provider so a test, and a platform without `connectivity_plus`,
/// can answer without a platform channel.

final class NetworkCostProvider
    extends $FunctionalProvider<NetworkCost, NetworkCost, NetworkCost>
    with $Provider<NetworkCost> {
  /// Whether the network is metered.
  ///
  /// Its own provider so a test, and a platform without `connectivity_plus`,
  /// can answer without a platform channel.
  NetworkCostProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'networkCostProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$networkCostHash();

  @$internal
  @override
  $ProviderElement<NetworkCost> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  NetworkCost create(Ref ref) {
    return networkCost(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(NetworkCost value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<NetworkCost>(value),
    );
  }
}

String _$networkCostHash() => r'0ddfea8145149bbc6ced9c0c658466ea72e52e7a';

/// The loader, shared by every folder.
///
/// One loader app-wide, not one per folder: section 4.2's concurrency limit
/// has to hold across the whole app, and a loader per folder would allow three
/// fetches for each folder the user has open in the back stack.

@ProviderFor(thumbnailLoader)
final thumbnailLoaderProvider = ThumbnailLoaderProvider._();

/// The loader, shared by every folder.
///
/// One loader app-wide, not one per folder: section 4.2's concurrency limit
/// has to hold across the whole app, and a loader per folder would allow three
/// fetches for each folder the user has open in the back stack.

final class ThumbnailLoaderProvider
    extends
        $FunctionalProvider<ThumbnailLoader, ThumbnailLoader, ThumbnailLoader>
    with $Provider<ThumbnailLoader> {
  /// The loader, shared by every folder.
  ///
  /// One loader app-wide, not one per folder: section 4.2's concurrency limit
  /// has to hold across the whole app, and a loader per folder would allow three
  /// fetches for each folder the user has open in the back stack.
  ThumbnailLoaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'thumbnailLoaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$thumbnailLoaderHash();

  @$internal
  @override
  $ProviderElement<ThumbnailLoader> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ThumbnailLoader create(Ref ref) {
    return thumbnailLoader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ThumbnailLoader value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ThumbnailLoader>(value),
    );
  }
}

String _$thumbnailLoaderHash() => r'4a5a77d7f5fd66488577a952d1f067fdf6bb25c2';

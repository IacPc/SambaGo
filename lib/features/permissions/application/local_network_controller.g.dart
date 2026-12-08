// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'local_network_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Which gate to use.
///
/// Overridden in tests. The real one is chosen here rather than in the gate
/// itself so that a test never reaches a platform channel by accident.

@ProviderFor(localNetworkGate)
final localNetworkGateProvider = LocalNetworkGateProvider._();

/// Which gate to use.
///
/// Overridden in tests. The real one is chosen here rather than in the gate
/// itself so that a test never reaches a platform channel by accident.

final class LocalNetworkGateProvider
    extends
        $FunctionalProvider<
          LocalNetworkAccessGate,
          LocalNetworkAccessGate,
          LocalNetworkAccessGate
        >
    with $Provider<LocalNetworkAccessGate> {
  /// Which gate to use.
  ///
  /// Overridden in tests. The real one is chosen here rather than in the gate
  /// itself so that a test never reaches a platform channel by accident.
  LocalNetworkGateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localNetworkGateProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localNetworkGateHash();

  @$internal
  @override
  $ProviderElement<LocalNetworkAccessGate> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  LocalNetworkAccessGate create(Ref ref) {
    return localNetworkGate(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LocalNetworkAccessGate value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LocalNetworkAccessGate>(value),
    );
  }
}

String _$localNetworkGateHash() => r'ac9911ee0c41aa7eca65dd0d1996766b071af8e8';

/// The permission's state, refreshed when the app comes back to the front.
///
/// `keepAlive`, because every connection attempt consults it and a provider
/// rebuilt per attempt would prompt twice.

@ProviderFor(LocalNetworkController)
final localNetworkControllerProvider = LocalNetworkControllerProvider._();

/// The permission's state, refreshed when the app comes back to the front.
///
/// `keepAlive`, because every connection attempt consults it and a provider
/// rebuilt per attempt would prompt twice.
final class LocalNetworkControllerProvider
    extends $AsyncNotifierProvider<LocalNetworkController, LocalNetworkAccess> {
  /// The permission's state, refreshed when the app comes back to the front.
  ///
  /// `keepAlive`, because every connection attempt consults it and a provider
  /// rebuilt per attempt would prompt twice.
  LocalNetworkControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localNetworkControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localNetworkControllerHash();

  @$internal
  @override
  LocalNetworkController create() => LocalNetworkController();
}

String _$localNetworkControllerHash() =>
    r'1f90c71a101be9126745c2915413694e39e24163';

/// The permission's state, refreshed when the app comes back to the front.
///
/// `keepAlive`, because every connection attempt consults it and a provider
/// rebuilt per attempt would prompt twice.

abstract class _$LocalNetworkController
    extends $AsyncNotifier<LocalNetworkAccess> {
  FutureOr<LocalNetworkAccess> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<LocalNetworkAccess>, LocalNetworkAccess>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<LocalNetworkAccess>, LocalNetworkAccess>,
              AsyncValue<LocalNetworkAccess>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

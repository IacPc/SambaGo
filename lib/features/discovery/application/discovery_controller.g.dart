// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'discovery_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Which browser to use.
///
/// Overridden in tests and on platforms without mDNS.

@ProviderFor(serviceBrowser)
final serviceBrowserProvider = ServiceBrowserProvider._();

/// Which browser to use.
///
/// Overridden in tests and on platforms without mDNS.

final class ServiceBrowserProvider
    extends $FunctionalProvider<ServiceBrowser, ServiceBrowser, ServiceBrowser>
    with $Provider<ServiceBrowser> {
  /// Which browser to use.
  ///
  /// Overridden in tests and on platforms without mDNS.
  ServiceBrowserProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'serviceBrowserProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$serviceBrowserHash();

  @$internal
  @override
  $ProviderElement<ServiceBrowser> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ServiceBrowser create(Ref ref) {
    return serviceBrowser(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ServiceBrowser value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ServiceBrowser>(value),
    );
  }
}

String _$serviceBrowserHash() => r'14a174e38daceba8cbc7893f3de5fff255d9f2d9';

/// Runs a browse and reports what it finds.
///
/// Not `keepAlive`: a browse holds a multicast lock, and holding one for the
/// life of the app would cost battery for a feature the user visits for a few
/// seconds. The provider is disposed when the sheet closes, which stops the
/// browse.

@ProviderFor(DiscoveryController)
final discoveryControllerProvider = DiscoveryControllerProvider._();

/// Runs a browse and reports what it finds.
///
/// Not `keepAlive`: a browse holds a multicast lock, and holding one for the
/// life of the app would cost battery for a feature the user visits for a few
/// seconds. The provider is disposed when the sheet closes, which stops the
/// browse.
final class DiscoveryControllerProvider
    extends $NotifierProvider<DiscoveryController, DiscoveryState> {
  /// Runs a browse and reports what it finds.
  ///
  /// Not `keepAlive`: a browse holds a multicast lock, and holding one for the
  /// life of the app would cost battery for a feature the user visits for a few
  /// seconds. The provider is disposed when the sheet closes, which stops the
  /// browse.
  DiscoveryControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'discoveryControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$discoveryControllerHash();

  @$internal
  @override
  DiscoveryController create() => DiscoveryController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DiscoveryState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DiscoveryState>(value),
    );
  }
}

String _$discoveryControllerHash() =>
    r'f8306e08f10c6b7a3e99402609716b0436053246';

/// Runs a browse and reports what it finds.
///
/// Not `keepAlive`: a browse holds a multicast lock, and holding one for the
/// life of the app would cost battery for a feature the user visits for a few
/// seconds. The provider is disposed when the sheet closes, which stops the
/// browse.

abstract class _$DiscoveryController extends $Notifier<DiscoveryState> {
  DiscoveryState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DiscoveryState, DiscoveryState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DiscoveryState, DiscoveryState>,
              DiscoveryState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

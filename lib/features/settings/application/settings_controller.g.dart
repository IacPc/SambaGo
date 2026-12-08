// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settings_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where the settings are stored.

@ProviderFor(settingsStore)
final settingsStoreProvider = SettingsStoreProvider._();

/// Where the settings are stored.

final class SettingsStoreProvider
    extends $FunctionalProvider<SettingsStore, SettingsStore, SettingsStore>
    with $Provider<SettingsStore> {
  /// Where the settings are stored.
  SettingsStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'settingsStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$settingsStoreHash();

  @$internal
  @override
  $ProviderElement<SettingsStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SettingsStore create(Ref ref) {
    return settingsStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SettingsStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SettingsStore>(value),
    );
  }
}

String _$settingsStoreHash() => r'9d410979354e321ba6655ce185bcbf3d495ef560';

/// The current settings, and the only way to change them.
///
/// `keepAlive`, because a setting read on one screen and changed on another
/// must not be re-read from disk in between: `MediaCache`'s cap and the
/// queue's concurrency both watch this, and a reload would briefly hand them
/// the defaults.

@ProviderFor(SettingsController)
final settingsControllerProvider = SettingsControllerProvider._();

/// The current settings, and the only way to change them.
///
/// `keepAlive`, because a setting read on one screen and changed on another
/// must not be re-read from disk in between: `MediaCache`'s cap and the
/// queue's concurrency both watch this, and a reload would briefly hand them
/// the defaults.
final class SettingsControllerProvider
    extends $AsyncNotifierProvider<SettingsController, AppSettings> {
  /// The current settings, and the only way to change them.
  ///
  /// `keepAlive`, because a setting read on one screen and changed on another
  /// must not be re-read from disk in between: `MediaCache`'s cap and the
  /// queue's concurrency both watch this, and a reload would briefly hand them
  /// the defaults.
  SettingsControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'settingsControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$settingsControllerHash();

  @$internal
  @override
  SettingsController create() => SettingsController();
}

String _$settingsControllerHash() =>
    r'606e51ddf1e2ffa51170bb580d327a003fd805f5';

/// The current settings, and the only way to change them.
///
/// `keepAlive`, because a setting read on one screen and changed on another
/// must not be re-read from disk in between: `MediaCache`'s cap and the
/// queue's concurrency both watch this, and a reload would briefly hand them
/// the defaults.

abstract class _$SettingsController extends $AsyncNotifier<AppSettings> {
  FutureOr<AppSettings> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<AppSettings>, AppSettings>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<AppSettings>, AppSettings>,
              AsyncValue<AppSettings>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

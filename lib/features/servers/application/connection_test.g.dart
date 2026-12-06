// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connection_test.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Runs a one-off connection test for the server form.
///
/// Deliberately not reusing the session manager. A test connects with
/// credentials the user is still typing, which are not yet saved and may well
/// be wrong; putting that session into the shared pool would mean a failed
/// test leaves a broken session behind for the browser to find, and a
/// successful test with an old password would be reused after the user
/// corrects it. The test opens its own repository and disconnects it.

@ProviderFor(ConnectionTest)
final connectionTestProvider = ConnectionTestProvider._();

/// Runs a one-off connection test for the server form.
///
/// Deliberately not reusing the session manager. A test connects with
/// credentials the user is still typing, which are not yet saved and may well
/// be wrong; putting that session into the shared pool would mean a failed
/// test leaves a broken session behind for the browser to find, and a
/// successful test with an old password would be reused after the user
/// corrects it. The test opens its own repository and disconnects it.
final class ConnectionTestProvider
    extends $NotifierProvider<ConnectionTest, ConnectionTestState> {
  /// Runs a one-off connection test for the server form.
  ///
  /// Deliberately not reusing the session manager. A test connects with
  /// credentials the user is still typing, which are not yet saved and may well
  /// be wrong; putting that session into the shared pool would mean a failed
  /// test leaves a broken session behind for the browser to find, and a
  /// successful test with an old password would be reused after the user
  /// corrects it. The test opens its own repository and disconnects it.
  ConnectionTestProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectionTestProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectionTestHash();

  @$internal
  @override
  ConnectionTest create() => ConnectionTest();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConnectionTestState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConnectionTestState>(value),
    );
  }
}

String _$connectionTestHash() => r'3240bd22615dd75841246481d58effae4b0cfc0e';

/// Runs a one-off connection test for the server form.
///
/// Deliberately not reusing the session manager. A test connects with
/// credentials the user is still typing, which are not yet saved and may well
/// be wrong; putting that session into the shared pool would mean a failed
/// test leaves a broken session behind for the browser to find, and a
/// successful test with an old password would be reused after the user
/// corrects it. The test opens its own repository and disconnects it.

abstract class _$ConnectionTest extends $Notifier<ConnectionTestState> {
  ConnectionTestState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ConnectionTestState, ConnectionTestState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ConnectionTestState, ConnectionTestState>,
              ConnectionTestState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

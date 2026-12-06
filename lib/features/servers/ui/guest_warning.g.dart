// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'guest_warning.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether the guest warning has been dismissed for good.
///
/// In preferences rather than the database: it is a UI preference with no
/// relationship to any saved server, and section 5 only forbids *credentials*
/// from living here.

@ProviderFor(GuestWarningSuppressed)
final guestWarningSuppressedProvider = GuestWarningSuppressedProvider._();

/// Whether the guest warning has been dismissed for good.
///
/// In preferences rather than the database: it is a UI preference with no
/// relationship to any saved server, and section 5 only forbids *credentials*
/// from living here.
final class GuestWarningSuppressedProvider
    extends $AsyncNotifierProvider<GuestWarningSuppressed, bool> {
  /// Whether the guest warning has been dismissed for good.
  ///
  /// In preferences rather than the database: it is a UI preference with no
  /// relationship to any saved server, and section 5 only forbids *credentials*
  /// from living here.
  GuestWarningSuppressedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'guestWarningSuppressedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$guestWarningSuppressedHash();

  @$internal
  @override
  GuestWarningSuppressed create() => GuestWarningSuppressed();
}

String _$guestWarningSuppressedHash() =>
    r'119202e9ccba60883473ae7e25a3b62fc56c44db';

/// Whether the guest warning has been dismissed for good.
///
/// In preferences rather than the database: it is a UI preference with no
/// relationship to any saved server, and section 5 only forbids *credentials*
/// from living here.

abstract class _$GuestWarningSuppressed extends $AsyncNotifier<bool> {
  FutureOr<bool> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<bool>, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<bool>, bool>,
              AsyncValue<bool>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

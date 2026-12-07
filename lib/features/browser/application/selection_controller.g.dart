// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'selection_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Holds the browser's selection for one location.
///
/// Per location, so walking into a folder and back does not carry a
/// selection of names that mean something different there.

@ProviderFor(SelectionController)
final selectionControllerProvider = SelectionControllerFamily._();

/// Holds the browser's selection for one location.
///
/// Per location, so walking into a folder and back does not carry a
/// selection of names that mean something different there.
final class SelectionControllerProvider
    extends $NotifierProvider<SelectionController, EntrySelection> {
  /// Holds the browser's selection for one location.
  ///
  /// Per location, so walking into a folder and back does not carry a
  /// selection of names that mean something different there.
  SelectionControllerProvider._({
    required SelectionControllerFamily super.from,
    required BrowseLocation super.argument,
  }) : super(
         retry: null,
         name: r'selectionControllerProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$selectionControllerHash();

  @override
  String toString() {
    return r'selectionControllerProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  SelectionController create() => SelectionController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EntrySelection value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EntrySelection>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SelectionControllerProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$selectionControllerHash() =>
    r'502e68d82ea786c9a5dd2b0a19dd00a96340e48c';

/// Holds the browser's selection for one location.
///
/// Per location, so walking into a folder and back does not carry a
/// selection of names that mean something different there.

final class SelectionControllerFamily extends $Family
    with
        $ClassFamilyOverride<
          SelectionController,
          EntrySelection,
          EntrySelection,
          EntrySelection,
          BrowseLocation
        > {
  SelectionControllerFamily._()
    : super(
        retry: null,
        name: r'selectionControllerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Holds the browser's selection for one location.
  ///
  /// Per location, so walking into a folder and back does not carry a
  /// selection of names that mean something different there.

  SelectionControllerProvider call(BrowseLocation location) =>
      SelectionControllerProvider._(argument: location, from: this);

  @override
  String toString() => r'selectionControllerProvider';
}

/// Holds the browser's selection for one location.
///
/// Per location, so walking into a folder and back does not carry a
/// selection of names that mean something different there.

abstract class _$SelectionController extends $Notifier<EntrySelection> {
  late final _$args = ref.$arg as BrowseLocation;
  BrowseLocation get location => _$args;

  EntrySelection build(BrowseLocation location);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<EntrySelection, EntrySelection>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<EntrySelection, EntrySelection>,
              EntrySelection,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}

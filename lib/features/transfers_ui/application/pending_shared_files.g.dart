// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pending_shared_files.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Holds shared files until the user has chosen a folder for them.
///
/// A share arrives with no destination: Android hands over files and nothing
/// about where they should go. The app cannot guess -- it may know several
/// servers and the user may have browsed none of them this session -- so the
/// files wait here and the browser offers to take them wherever the user
/// navigates to.
///
/// They are already staged in the app's own directory by [SharedFileIntake],
/// so waiting is safe: nothing here depends on a cache that may be cleared.

@ProviderFor(PendingSharedFiles)
final pendingSharedFilesProvider = PendingSharedFilesProvider._();

/// Holds shared files until the user has chosen a folder for them.
///
/// A share arrives with no destination: Android hands over files and nothing
/// about where they should go. The app cannot guess -- it may know several
/// servers and the user may have browsed none of them this session -- so the
/// files wait here and the browser offers to take them wherever the user
/// navigates to.
///
/// They are already staged in the app's own directory by [SharedFileIntake],
/// so waiting is safe: nothing here depends on a cache that may be cleared.
final class PendingSharedFilesProvider
    extends $NotifierProvider<PendingSharedFiles, List<PickedFile>> {
  /// Holds shared files until the user has chosen a folder for them.
  ///
  /// A share arrives with no destination: Android hands over files and nothing
  /// about where they should go. The app cannot guess -- it may know several
  /// servers and the user may have browsed none of them this session -- so the
  /// files wait here and the browser offers to take them wherever the user
  /// navigates to.
  ///
  /// They are already staged in the app's own directory by [SharedFileIntake],
  /// so waiting is safe: nothing here depends on a cache that may be cleared.
  PendingSharedFilesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingSharedFilesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingSharedFilesHash();

  @$internal
  @override
  PendingSharedFiles create() => PendingSharedFiles();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<PickedFile> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<PickedFile>>(value),
    );
  }
}

String _$pendingSharedFilesHash() =>
    r'd2a1de83d2637e38b536237ac2e5e3b8a4e9e986';

/// Holds shared files until the user has chosen a folder for them.
///
/// A share arrives with no destination: Android hands over files and nothing
/// about where they should go. The app cannot guess -- it may know several
/// servers and the user may have browsed none of them this session -- so the
/// files wait here and the browser offers to take them wherever the user
/// navigates to.
///
/// They are already staged in the app's own directory by [SharedFileIntake],
/// so waiting is safe: nothing here depends on a cache that may be cleared.

abstract class _$PendingSharedFiles extends $Notifier<List<PickedFile>> {
  List<PickedFile> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<List<PickedFile>, List<PickedFile>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<PickedFile>, List<PickedFile>>,
              List<PickedFile>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

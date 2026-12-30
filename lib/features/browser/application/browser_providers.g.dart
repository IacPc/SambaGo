// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'browser_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The shares on a server, or a failure explaining why they cannot be listed.
///
/// A [Result] rather than a thrown error, because "enumeration is denied" is
/// not an exception in this app: section 4.2 requires that the user then be
/// allowed to type a share name, so the UI needs the failure as data in order
/// to offer that.

@ProviderFor(shareList)
final shareListProvider = ShareListFamily._();

/// The shares on a server, or a failure explaining why they cannot be listed.
///
/// A [Result] rather than a thrown error, because "enumeration is denied" is
/// not an exception in this app: section 4.2 requires that the user then be
/// allowed to type a share name, so the UI needs the failure as data in order
/// to offer that.

final class ShareListProvider
    extends
        $FunctionalProvider<
          AsyncValue<Result<List<SmbShare>>>,
          Result<List<SmbShare>>,
          FutureOr<Result<List<SmbShare>>>
        >
    with
        $FutureModifier<Result<List<SmbShare>>>,
        $FutureProvider<Result<List<SmbShare>>> {
  /// The shares on a server, or a failure explaining why they cannot be listed.
  ///
  /// A [Result] rather than a thrown error, because "enumeration is denied" is
  /// not an exception in this app: section 4.2 requires that the user then be
  /// allowed to type a share name, so the UI needs the failure as data in order
  /// to offer that.
  ShareListProvider._({
    required ShareListFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'shareListProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$shareListHash();

  @override
  String toString() {
    return r'shareListProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Result<List<SmbShare>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Result<List<SmbShare>>> create(Ref ref) {
    final argument = this.argument as String;
    return shareList(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ShareListProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$shareListHash() => r'1747ab12d2f0d91b153301515274bf9608a9406f';

/// The shares on a server, or a failure explaining why they cannot be listed.
///
/// A [Result] rather than a thrown error, because "enumeration is denied" is
/// not an exception in this app: section 4.2 requires that the user then be
/// allowed to type a share name, so the UI needs the failure as data in order
/// to offer that.

final class ShareListFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<Result<List<SmbShare>>>, String> {
  ShareListFamily._()
    : super(
        retry: null,
        name: r'shareListProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The shares on a server, or a failure explaining why they cannot be listed.
  ///
  /// A [Result] rather than a thrown error, because "enumeration is denied" is
  /// not an exception in this app: section 4.2 requires that the user then be
  /// allowed to type a share name, so the UI needs the failure as data in order
  /// to offer that.

  ShareListProvider call(String profileId) =>
      ShareListProvider._(argument: profileId, from: this);

  @override
  String toString() => r'shareListProvider';
}

/// The shares worth showing, after the `$` filter the profile asks for.

@ProviderFor(visibleShareList)
final visibleShareListProvider = VisibleShareListFamily._();

/// The shares worth showing, after the `$` filter the profile asks for.

final class VisibleShareListProvider
    extends
        $FunctionalProvider<
          AsyncValue<Result<List<SmbShare>>>,
          Result<List<SmbShare>>,
          FutureOr<Result<List<SmbShare>>>
        >
    with
        $FutureModifier<Result<List<SmbShare>>>,
        $FutureProvider<Result<List<SmbShare>>> {
  /// The shares worth showing, after the `$` filter the profile asks for.
  VisibleShareListProvider._({
    required VisibleShareListFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'visibleShareListProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$visibleShareListHash();

  @override
  String toString() {
    return r'visibleShareListProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Result<List<SmbShare>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Result<List<SmbShare>>> create(Ref ref) {
    final argument = this.argument as String;
    return visibleShareList(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is VisibleShareListProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$visibleShareListHash() => r'57c2ed39686f7f5cf1828fc42b5a0bfc4c62a8b3';

/// The shares worth showing, after the `$` filter the profile asks for.

final class VisibleShareListFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<Result<List<SmbShare>>>, String> {
  VisibleShareListFamily._()
    : super(
        retry: null,
        name: r'visibleShareListProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The shares worth showing, after the `$` filter the profile asks for.

  VisibleShareListProvider call(String profileId) =>
      VisibleShareListProvider._(argument: profileId, from: this);

  @override
  String toString() => r'visibleShareListProvider';
}

/// The raw listing for one directory, served from cache when it is fresh.
///
/// "Raw" means in the server's own order, unsorted and unfiltered. The view
/// options are applied downstream so that changing a sort does not discard
/// the listing and re-fetch it.

@ProviderFor(directoryListing)
final directoryListingProvider = DirectoryListingFamily._();

/// The raw listing for one directory, served from cache when it is fresh.
///
/// "Raw" means in the server's own order, unsorted and unfiltered. The view
/// options are applied downstream so that changing a sort does not discard
/// the listing and re-fetch it.

final class DirectoryListingProvider
    extends
        $FunctionalProvider<
          AsyncValue<Result<List<SmbEntry>>>,
          Result<List<SmbEntry>>,
          FutureOr<Result<List<SmbEntry>>>
        >
    with
        $FutureModifier<Result<List<SmbEntry>>>,
        $FutureProvider<Result<List<SmbEntry>>> {
  /// The raw listing for one directory, served from cache when it is fresh.
  ///
  /// "Raw" means in the server's own order, unsorted and unfiltered. The view
  /// options are applied downstream so that changing a sort does not discard
  /// the listing and re-fetch it.
  DirectoryListingProvider._({
    required DirectoryListingFamily super.from,
    required BrowseLocation super.argument,
  }) : super(
         retry: null,
         name: r'directoryListingProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$directoryListingHash();

  @override
  String toString() {
    return r'directoryListingProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Result<List<SmbEntry>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Result<List<SmbEntry>>> create(Ref ref) {
    final argument = this.argument as BrowseLocation;
    return directoryListing(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is DirectoryListingProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$directoryListingHash() => r'e4f0ff2f58e03d44a7351891a61459be211337ef';

/// The raw listing for one directory, served from cache when it is fresh.
///
/// "Raw" means in the server's own order, unsorted and unfiltered. The view
/// options are applied downstream so that changing a sort does not discard
/// the listing and re-fetch it.

final class DirectoryListingFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<Result<List<SmbEntry>>>,
          BrowseLocation
        > {
  DirectoryListingFamily._()
    : super(
        retry: null,
        name: r'directoryListingProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The raw listing for one directory, served from cache when it is fresh.
  ///
  /// "Raw" means in the server's own order, unsorted and unfiltered. The view
  /// options are applied downstream so that changing a sort does not discard
  /// the listing and re-fetch it.

  DirectoryListingProvider call(BrowseLocation location) =>
      DirectoryListingProvider._(argument: location, from: this);

  @override
  String toString() => r'directoryListingProvider';
}

/// How the user wants listings presented, app-wide.
///
/// App-wide rather than per directory: a user who switches to "sort by date,
/// newest first" means it as a preference, and having it reset on every
/// navigation would read as a bug. Section 8 lists "show hidden files" among
/// the settings, which is the same choice made explicit.

@ProviderFor(EntryViewOptionsController)
final entryViewOptionsControllerProvider =
    EntryViewOptionsControllerProvider._();

/// How the user wants listings presented, app-wide.
///
/// App-wide rather than per directory: a user who switches to "sort by date,
/// newest first" means it as a preference, and having it reset on every
/// navigation would read as a bug. Section 8 lists "show hidden files" among
/// the settings, which is the same choice made explicit.
final class EntryViewOptionsControllerProvider
    extends $NotifierProvider<EntryViewOptionsController, EntryViewOptions> {
  /// How the user wants listings presented, app-wide.
  ///
  /// App-wide rather than per directory: a user who switches to "sort by date,
  /// newest first" means it as a preference, and having it reset on every
  /// navigation would read as a bug. Section 8 lists "show hidden files" among
  /// the settings, which is the same choice made explicit.
  EntryViewOptionsControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'entryViewOptionsControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$entryViewOptionsControllerHash();

  @$internal
  @override
  EntryViewOptionsController create() => EntryViewOptionsController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EntryViewOptions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EntryViewOptions>(value),
    );
  }
}

String _$entryViewOptionsControllerHash() =>
    r'0b6e708b65fa7741d10eac52343fc8b3dd2b0a3b';

/// How the user wants listings presented, app-wide.
///
/// App-wide rather than per directory: a user who switches to "sort by date,
/// newest first" means it as a preference, and having it reset on every
/// navigation would read as a bug. Section 8 lists "show hidden files" among
/// the settings, which is the same choice made explicit.

abstract class _$EntryViewOptionsController
    extends $Notifier<EntryViewOptions> {
  EntryViewOptions build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<EntryViewOptions, EntryViewOptions>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<EntryViewOptions, EntryViewOptions>,
              EntryViewOptions,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The listing for [location] as it should appear on screen.
///
/// Sorting and filtering happen here rather than in the widget so that a
/// 10,000-entry folder is processed once per change instead of once per
/// rebuild, and so the work can move off the UI isolate (section 4.2).

@ProviderFor(visibleListing)
final visibleListingProvider = VisibleListingFamily._();

/// The listing for [location] as it should appear on screen.
///
/// Sorting and filtering happen here rather than in the widget so that a
/// 10,000-entry folder is processed once per change instead of once per
/// rebuild, and so the work can move off the UI isolate (section 4.2).

final class VisibleListingProvider
    extends
        $FunctionalProvider<
          AsyncValue<Result<List<SmbEntry>>>,
          Result<List<SmbEntry>>,
          FutureOr<Result<List<SmbEntry>>>
        >
    with
        $FutureModifier<Result<List<SmbEntry>>>,
        $FutureProvider<Result<List<SmbEntry>>> {
  /// The listing for [location] as it should appear on screen.
  ///
  /// Sorting and filtering happen here rather than in the widget so that a
  /// 10,000-entry folder is processed once per change instead of once per
  /// rebuild, and so the work can move off the UI isolate (section 4.2).
  VisibleListingProvider._({
    required VisibleListingFamily super.from,
    required BrowseLocation super.argument,
  }) : super(
         retry: null,
         name: r'visibleListingProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$visibleListingHash();

  @override
  String toString() {
    return r'visibleListingProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Result<List<SmbEntry>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Result<List<SmbEntry>>> create(Ref ref) {
    final argument = this.argument as BrowseLocation;
    return visibleListing(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is VisibleListingProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$visibleListingHash() => r'd77aada31f6c1665b4d9ce906f5d7a7eee02a7d1';

/// The listing for [location] as it should appear on screen.
///
/// Sorting and filtering happen here rather than in the widget so that a
/// 10,000-entry folder is processed once per change instead of once per
/// rebuild, and so the work can move off the UI isolate (section 4.2).

final class VisibleListingFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<Result<List<SmbEntry>>>,
          BrowseLocation
        > {
  VisibleListingFamily._()
    : super(
        retry: null,
        name: r'visibleListingProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The listing for [location] as it should appear on screen.
  ///
  /// Sorting and filtering happen here rather than in the widget so that a
  /// 10,000-entry folder is processed once per change instead of once per
  /// rebuild, and so the work can move off the UI isolate (section 4.2).

  VisibleListingProvider call(BrowseLocation location) =>
      VisibleListingProvider._(argument: location, from: this);

  @override
  String toString() => r'visibleListingProvider';
}

/// Re-fetches [location] from the server, bypassing the cache.
///
/// This is what pull-to-refresh does. Invalidating the cache entry first
/// matters: without it the provider would re-run and find the same fresh
/// cache entry, so the spinner would appear and nothing would change.
///
/// The widget only *reads* this provider's future, which is not a listener, so
/// an auto-dispose provider is disposed while it is still awaiting the profile
/// and every `ref` use after that await threw `UnmountedRefException` (QD-11).
/// [Ref.keepAlive] holds it until the work is done.

@ProviderFor(refreshListing)
final refreshListingProvider = RefreshListingFamily._();

/// Re-fetches [location] from the server, bypassing the cache.
///
/// This is what pull-to-refresh does. Invalidating the cache entry first
/// matters: without it the provider would re-run and find the same fresh
/// cache entry, so the spinner would appear and nothing would change.
///
/// The widget only *reads* this provider's future, which is not a listener, so
/// an auto-dispose provider is disposed while it is still awaiting the profile
/// and every `ref` use after that await threw `UnmountedRefException` (QD-11).
/// [Ref.keepAlive] holds it until the work is done.

final class RefreshListingProvider
    extends $FunctionalProvider<AsyncValue<void>, void, FutureOr<void>>
    with $FutureModifier<void>, $FutureProvider<void> {
  /// Re-fetches [location] from the server, bypassing the cache.
  ///
  /// This is what pull-to-refresh does. Invalidating the cache entry first
  /// matters: without it the provider would re-run and find the same fresh
  /// cache entry, so the spinner would appear and nothing would change.
  ///
  /// The widget only *reads* this provider's future, which is not a listener, so
  /// an auto-dispose provider is disposed while it is still awaiting the profile
  /// and every `ref` use after that await threw `UnmountedRefException` (QD-11).
  /// [Ref.keepAlive] holds it until the work is done.
  RefreshListingProvider._({
    required RefreshListingFamily super.from,
    required BrowseLocation super.argument,
  }) : super(
         retry: null,
         name: r'refreshListingProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$refreshListingHash();

  @override
  String toString() {
    return r'refreshListingProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<void> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<void> create(Ref ref) {
    final argument = this.argument as BrowseLocation;
    return refreshListing(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is RefreshListingProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$refreshListingHash() => r'8ed6dfdef72746ba2e64558f521ca8afe74d0ad1';

/// Re-fetches [location] from the server, bypassing the cache.
///
/// This is what pull-to-refresh does. Invalidating the cache entry first
/// matters: without it the provider would re-run and find the same fresh
/// cache entry, so the spinner would appear and nothing would change.
///
/// The widget only *reads* this provider's future, which is not a listener, so
/// an auto-dispose provider is disposed while it is still awaiting the profile
/// and every `ref` use after that await threw `UnmountedRefException` (QD-11).
/// [Ref.keepAlive] holds it until the work is done.

final class RefreshListingFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<void>, BrowseLocation> {
  RefreshListingFamily._()
    : super(
        retry: null,
        name: r'refreshListingProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Re-fetches [location] from the server, bypassing the cache.
  ///
  /// This is what pull-to-refresh does. Invalidating the cache entry first
  /// matters: without it the provider would re-run and find the same fresh
  /// cache entry, so the spinner would appear and nothing would change.
  ///
  /// The widget only *reads* this provider's future, which is not a listener, so
  /// an auto-dispose provider is disposed while it is still awaiting the profile
  /// and every `ref` use after that await threw `UnmountedRefException` (QD-11).
  /// [Ref.keepAlive] holds it until the work is done.

  RefreshListingProvider call(BrowseLocation location) =>
      RefreshListingProvider._(argument: location, from: this);

  @override
  String toString() => r'refreshListingProvider';
}

/// The session for [location], or null when the profile has gone.

@ProviderFor(folderAccess)
final folderAccessProvider = FolderAccessFamily._();

/// The session for [location], or null when the profile has gone.

final class FolderAccessProvider
    extends
        $FunctionalProvider<
          AsyncValue<FolderAccess?>,
          FolderAccess?,
          FutureOr<FolderAccess?>
        >
    with $FutureModifier<FolderAccess?>, $FutureProvider<FolderAccess?> {
  /// The session for [location], or null when the profile has gone.
  FolderAccessProvider._({
    required FolderAccessFamily super.from,
    required BrowseLocation super.argument,
  }) : super(
         retry: null,
         name: r'folderAccessProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$folderAccessHash();

  @override
  String toString() {
    return r'folderAccessProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<FolderAccess?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<FolderAccess?> create(Ref ref) {
    final argument = this.argument as BrowseLocation;
    return folderAccess(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is FolderAccessProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$folderAccessHash() => r'54e82cdce0a2039eba3ba88a565fbfa75b0a1203';

/// The session for [location], or null when the profile has gone.

final class FolderAccessFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<FolderAccess?>, BrowseLocation> {
  FolderAccessFamily._()
    : super(
        retry: null,
        name: r'folderAccessProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The session for [location], or null when the profile has gone.

  FolderAccessProvider call(BrowseLocation location) =>
      FolderAccessProvider._(argument: location, from: this);

  @override
  String toString() => r'folderAccessProvider';
}

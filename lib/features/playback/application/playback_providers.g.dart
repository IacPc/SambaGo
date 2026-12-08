// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'playback_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where remembered playback positions live.

@ProviderFor(resumePositions)
final resumePositionsProvider = ResumePositionsProvider._();

/// Where remembered playback positions live.

final class ResumePositionsProvider
    extends
        $FunctionalProvider<ResumePositions, ResumePositions, ResumePositions>
    with $Provider<ResumePositions> {
  /// Where remembered playback positions live.
  ResumePositionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'resumePositionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$resumePositionsHash();

  @$internal
  @override
  $ProviderElement<ResumePositions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ResumePositions create(Ref ref) {
    return resumePositions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ResumePositions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ResumePositions>(value),
    );
  }
}

String _$resumePositionsHash() => r'f1676b810e02a1b45dac574fa94ac14542627391';

/// The LRU cache from section 4.4.3.
///
/// Under the *cache* directory, not app support: these files are
/// reconstructible from the server, and the platform is entitled to delete
/// them when storage runs low. `MediaCache` evicts by its own cap as well,
/// because the platform's own clearing is all-or-nothing.

@ProviderFor(mediaCache)
final mediaCacheProvider = MediaCacheProvider._();

/// The LRU cache from section 4.4.3.
///
/// Under the *cache* directory, not app support: these files are
/// reconstructible from the server, and the platform is entitled to delete
/// them when storage runs low. `MediaCache` evicts by its own cap as well,
/// because the platform's own clearing is all-or-nothing.

final class MediaCacheProvider
    extends
        $FunctionalProvider<
          AsyncValue<MediaCache>,
          MediaCache,
          FutureOr<MediaCache>
        >
    with $FutureModifier<MediaCache>, $FutureProvider<MediaCache> {
  /// The LRU cache from section 4.4.3.
  ///
  /// Under the *cache* directory, not app support: these files are
  /// reconstructible from the server, and the platform is entitled to delete
  /// them when storage runs low. `MediaCache` evicts by its own cap as well,
  /// because the platform's own clearing is all-or-nothing.
  MediaCacheProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mediaCacheProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mediaCacheHash();

  @$internal
  @override
  $FutureProviderElement<MediaCache> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<MediaCache> create(Ref ref) {
    return mediaCache(ref);
  }
}

String _$mediaCacheHash() => r'59fbbb262398c693568c6a069adeb6ee017db132';

/// Hands a published URL to an external player.

@ProviderFor(playerLauncher)
final playerLauncherProvider = PlayerLauncherProvider._();

/// Hands a published URL to an external player.

final class PlayerLauncherProvider
    extends $FunctionalProvider<PlayerLauncher, PlayerLauncher, PlayerLauncher>
    with $Provider<PlayerLauncher> {
  /// Hands a published URL to an external player.
  PlayerLauncherProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'playerLauncherProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$playerLauncherHash();

  @$internal
  @override
  $ProviderElement<PlayerLauncher> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PlayerLauncher create(Ref ref) {
    return playerLauncher(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PlayerLauncher value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PlayerLauncher>(value),
    );
  }
}

String _$playerLauncherHash() => r'adfa2597f55d90ea7704a487d41750a563064bf4';

/// Hands a local file to whatever app opens its type.

@ProviderFor(localFileOpener)
final localFileOpenerProvider = LocalFileOpenerProvider._();

/// Hands a local file to whatever app opens its type.

final class LocalFileOpenerProvider
    extends
        $FunctionalProvider<LocalFileOpener, LocalFileOpener, LocalFileOpener>
    with $Provider<LocalFileOpener> {
  /// Hands a local file to whatever app opens its type.
  LocalFileOpenerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localFileOpenerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localFileOpenerHash();

  @$internal
  @override
  $ProviderElement<LocalFileOpener> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LocalFileOpener create(Ref ref) {
    return localFileOpener(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LocalFileOpener value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LocalFileOpener>(value),
    );
  }
}

String _$localFileOpenerHash() => r'1bed2e441a8341be94003b13b6656e669ee866b2';

/// The download-then-open flow for images and other non-streamable files.

@ProviderFor(openLocalFile)
final openLocalFileProvider = OpenLocalFileProvider._();

/// The download-then-open flow for images and other non-streamable files.

final class OpenLocalFileProvider
    extends
        $FunctionalProvider<
          AsyncValue<OpenLocalFile>,
          OpenLocalFile,
          FutureOr<OpenLocalFile>
        >
    with $FutureModifier<OpenLocalFile>, $FutureProvider<OpenLocalFile> {
  /// The download-then-open flow for images and other non-streamable files.
  OpenLocalFileProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'openLocalFileProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$openLocalFileHash();

  @$internal
  @override
  $FutureProviderElement<OpenLocalFile> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<OpenLocalFile> create(Ref ref) {
    return openLocalFile(ref);
  }
}

String _$openLocalFileHash() => r'c887834f4df31690d6e6609dd8f15cb1d6a14709';

/// The one streaming session, holding the proxy and the keep-alive service.
///
/// `keepAlive` because the proxy must outlive the screen that started it: the
/// user is in VLC by then, and this provider's whole job is to still be here
/// when VLC asks for the next range.

@ProviderFor(streamingSession)
final streamingSessionProvider = StreamingSessionProvider._();

/// The one streaming session, holding the proxy and the keep-alive service.
///
/// `keepAlive` because the proxy must outlive the screen that started it: the
/// user is in VLC by then, and this provider's whole job is to still be here
/// when VLC asks for the next range.

final class StreamingSessionProvider
    extends
        $FunctionalProvider<
          StreamingSession,
          StreamingSession,
          StreamingSession
        >
    with $Provider<StreamingSession> {
  /// The one streaming session, holding the proxy and the keep-alive service.
  ///
  /// `keepAlive` because the proxy must outlive the screen that started it: the
  /// user is in VLC by then, and this provider's whole job is to still be here
  /// when VLC asks for the next range.
  StreamingSessionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'streamingSessionProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$streamingSessionHash();

  @$internal
  @override
  $ProviderElement<StreamingSession> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  StreamingSession create(Ref ref) {
    return streamingSession(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StreamingSession value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StreamingSession>(value),
    );
  }
}

String _$streamingSessionHash() => r'eaf5be99690e4a4b4aab15a5e8486caf591bc623';

/// The in-app player's backend.
///
/// One per app rather than one per screen: constructing a `Player` loads
/// libmpv and allocates a decoder, which is wasteful to repeat for every file
/// and visibly slow on a cold start.

@ProviderFor(playerBackend)
final playerBackendProvider = PlayerBackendProvider._();

/// The in-app player's backend.
///
/// One per app rather than one per screen: constructing a `Player` loads
/// libmpv and allocates a decoder, which is wasteful to repeat for every file
/// and visibly slow on a cold start.

final class PlayerBackendProvider
    extends $FunctionalProvider<PlayerBackend, PlayerBackend, PlayerBackend>
    with $Provider<PlayerBackend> {
  /// The in-app player's backend.
  ///
  /// One per app rather than one per screen: constructing a `Player` loads
  /// libmpv and allocates a decoder, which is wasteful to repeat for every file
  /// and visibly slow on a cold start.
  PlayerBackendProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'playerBackendProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$playerBackendHash();

  @$internal
  @override
  $ProviderElement<PlayerBackend> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PlayerBackend create(Ref ref) {
    return playerBackend(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PlayerBackend value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PlayerBackend>(value),
    );
  }
}

String _$playerBackendHash() => r'4efda30d03bcc814c5c8571d70ac52d7dfea2221';

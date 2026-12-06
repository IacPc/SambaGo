// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The local database, open for the life of the app.

@ProviderFor(appDatabase)
final appDatabaseProvider = AppDatabaseProvider._();

/// The local database, open for the life of the app.

final class AppDatabaseProvider
    extends $FunctionalProvider<AppDatabase, AppDatabase, AppDatabase>
    with $Provider<AppDatabase> {
  /// The local database, open for the life of the app.
  AppDatabaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appDatabaseProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appDatabaseHash();

  @$internal
  @override
  $ProviderElement<AppDatabase> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppDatabase create(Ref ref) {
    return appDatabase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppDatabase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppDatabase>(value),
    );
  }
}

String _$appDatabaseHash() => r'365ef3f215d780c29a21b6328f0b547a8363c6a6';

/// Platform secure storage for SMB passwords.

@ProviderFor(credentialStore)
final credentialStoreProvider = CredentialStoreProvider._();

/// Platform secure storage for SMB passwords.

final class CredentialStoreProvider
    extends
        $FunctionalProvider<CredentialStore, CredentialStore, CredentialStore>
    with $Provider<CredentialStore> {
  /// Platform secure storage for SMB passwords.
  CredentialStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'credentialStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$credentialStoreHash();

  @$internal
  @override
  $ProviderElement<CredentialStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  CredentialStore create(Ref ref) {
    return credentialStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CredentialStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CredentialStore>(value),
    );
  }
}

String _$credentialStoreHash() => r'ee074e01b4db4369f8af6b3e5831be356bbf3f80';

/// Saved servers.

@ProviderFor(serverRepository)
final serverRepositoryProvider = ServerRepositoryProvider._();

/// Saved servers.

final class ServerRepositoryProvider
    extends
        $FunctionalProvider<
          ServerRepository,
          ServerRepository,
          ServerRepository
        >
    with $Provider<ServerRepository> {
  /// Saved servers.
  ServerRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'serverRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$serverRepositoryHash();

  @$internal
  @override
  $ProviderElement<ServerRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ServerRepository create(Ref ref) {
    return serverRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ServerRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ServerRepository>(value),
    );
  }
}

String _$serverRepositoryHash() => r'721693776f53735e9bc9fdc756bdfd9e6ad58659';

/// Live SMB sessions, one per (server, share).

@ProviderFor(smbSessionManager)
final smbSessionManagerProvider = SmbSessionManagerProvider._();

/// Live SMB sessions, one per (server, share).

final class SmbSessionManagerProvider
    extends
        $FunctionalProvider<
          SmbSessionManager,
          SmbSessionManager,
          SmbSessionManager
        >
    with $Provider<SmbSessionManager> {
  /// Live SMB sessions, one per (server, share).
  SmbSessionManagerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'smbSessionManagerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$smbSessionManagerHash();

  @$internal
  @override
  $ProviderElement<SmbSessionManager> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SmbSessionManager create(Ref ref) {
    return smbSessionManager(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SmbSessionManager value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SmbSessionManager>(value),
    );
  }
}

String _$smbSessionManagerHash() => r'906118109fcf836f6962eab5761025a923965bce';

/// Recently fetched directory listings.

@ProviderFor(listingCache)
final listingCacheProvider = ListingCacheProvider._();

/// Recently fetched directory listings.

final class ListingCacheProvider
    extends $FunctionalProvider<ListingCache, ListingCache, ListingCache>
    with $Provider<ListingCache> {
  /// Recently fetched directory listings.
  ListingCacheProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'listingCacheProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$listingCacheHash();

  @$internal
  @override
  $ProviderElement<ListingCache> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ListingCache create(Ref ref) {
    return listingCache(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ListingCache value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ListingCache>(value),
    );
  }
}

String _$listingCacheHash() => r'36840fb426ae083c6f9396c4198833382d696908';

/// The user's saved servers, in their order, kept current.

@ProviderFor(serverList)
final serverListProvider = ServerListProvider._();

/// The user's saved servers, in their order, kept current.

final class ServerListProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ServerProfile>>,
          List<ServerProfile>,
          Stream<List<ServerProfile>>
        >
    with
        $FutureModifier<List<ServerProfile>>,
        $StreamProvider<List<ServerProfile>> {
  /// The user's saved servers, in their order, kept current.
  ServerListProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'serverListProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$serverListHash();

  @$internal
  @override
  $StreamProviderElement<List<ServerProfile>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ServerProfile>> create(Ref ref) {
    return serverList(ref);
  }
}

String _$serverListHash() => r'78737ea9e96f2ee7e41606ed2c220c4f3f0f875c';

/// One saved server by id, or `null` when it does not exist.

@ProviderFor(serverProfile)
final serverProfileProvider = ServerProfileFamily._();

/// One saved server by id, or `null` when it does not exist.

final class ServerProfileProvider
    extends
        $FunctionalProvider<
          AsyncValue<ServerProfile?>,
          ServerProfile?,
          FutureOr<ServerProfile?>
        >
    with $FutureModifier<ServerProfile?>, $FutureProvider<ServerProfile?> {
  /// One saved server by id, or `null` when it does not exist.
  ServerProfileProvider._({
    required ServerProfileFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'serverProfileProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$serverProfileHash();

  @override
  String toString() {
    return r'serverProfileProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<ServerProfile?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ServerProfile?> create(Ref ref) {
    final argument = this.argument as String;
    return serverProfile(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ServerProfileProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$serverProfileHash() => r'fe9073ddd66eb453965a09aba5f613bda58bb991';

/// One saved server by id, or `null` when it does not exist.

final class ServerProfileFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<ServerProfile?>, String> {
  ServerProfileFamily._()
    : super(
        retry: null,
        name: r'serverProfileProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One saved server by id, or `null` when it does not exist.

  ServerProfileProvider call(String id) =>
      ServerProfileProvider._(argument: id, from: this);

  @override
  String toString() => r'serverProfileProvider';
}

/// Whether a password is stored for the server with this id.
///
/// The form uses this to decide between "Password" and "Password (saved)"
/// without ever reading the password itself -- there is no reason for the UI
/// to hold a credential it only needs to know the existence of.

@ProviderFor(hasStoredPassword)
final hasStoredPasswordProvider = HasStoredPasswordFamily._();

/// Whether a password is stored for the server with this id.
///
/// The form uses this to decide between "Password" and "Password (saved)"
/// without ever reading the password itself -- there is no reason for the UI
/// to hold a credential it only needs to know the existence of.

final class HasStoredPasswordProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  /// Whether a password is stored for the server with this id.
  ///
  /// The form uses this to decide between "Password" and "Password (saved)"
  /// without ever reading the password itself -- there is no reason for the UI
  /// to hold a credential it only needs to know the existence of.
  HasStoredPasswordProvider._({
    required HasStoredPasswordFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'hasStoredPasswordProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$hasStoredPasswordHash();

  @override
  String toString() {
    return r'hasStoredPasswordProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    final argument = this.argument as String;
    return hasStoredPassword(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is HasStoredPasswordProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$hasStoredPasswordHash() => r'07afc656096ab3ce297aab47fb93c18b4dae6efc';

/// Whether a password is stored for the server with this id.
///
/// The form uses this to decide between "Password" and "Password (saved)"
/// without ever reading the password itself -- there is no reason for the UI
/// to hold a credential it only needs to know the existence of.

final class HasStoredPasswordFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<bool>, String> {
  HasStoredPasswordFamily._()
    : super(
        retry: null,
        name: r'hasStoredPasswordProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Whether a password is stored for the server with this id.
  ///
  /// The form uses this to decide between "Password" and "Password (saved)"
  /// without ever reading the password itself -- there is no reason for the UI
  /// to hold a credential it only needs to know the existence of.

  HasStoredPasswordProvider call(String id) =>
      HasStoredPasswordProvider._(argument: id, from: this);

  @override
  String toString() => r'hasStoredPasswordProvider';
}

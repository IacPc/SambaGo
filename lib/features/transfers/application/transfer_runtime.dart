/// Assembles a transfer queue from nothing but platform services.
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/core/secret_service.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/settings/application/settings_store.dart';
import 'package:samba_go/features/transfers/application/background_grace.dart';
import 'package:samba_go/features/transfers/application/background_grace_text.dart';
import 'package:samba_go/features/transfers/application/destination_resolver.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
import 'package:samba_go/features/transfers/application/upload_source.dart';
import 'package:samba_go/features/transfers/data/transfer_repository.dart';

/// A queue and the things it owns, so they can be closed together.
final class TransferRuntime {
  /// Creates a runtime.
  const new({
    required this.queue,
    required this.repository,
    required this.database,
  });

  /// The assembled queue.
  final TransferQueue queue;

  /// Its persistent store.
  final TransferRepository repository;

  /// The database both are built on, or `null` when it was handed in and so
  /// belongs to somebody else.
  final AppDatabase? database;

  /// Stops the queue and closes what this runtime opened.
  Future<void> dispose() async {
    await queue.dispose();
    await database?.close();
  }
}

/// Builds a [TransferRuntime].
///
/// Used from two places that have nothing in common. In the UI isolate the
/// providers pass the database and repositories they already hold. In the
/// foreground service's isolate -- a second Flutter engine where none of that
/// exists -- everything is opened from scratch, which is what section 3.3
/// means by "the background isolate opens its own SMB pool and reads
/// credentials from secure storage itself".
abstract final class TransferRuntimeBuilder {
  static final _log = Logger('transfers.runtime');

  /// Where `.part` files live, relative to the app support directory.
  ///
  /// Support rather than cache: the OS may clear a cache directory under
  /// storage pressure, and doing that to a half-finished 5 GB download would
  /// throw away the one thing a resume needs.
  static const partSubdirectory = 'transfers';

  /// Where a `content://` upload is staged, relative to app support.
  ///
  /// Beside the `.part` files and for the same reason: an upload staged in
  /// the cache could be deleted out from under a transfer that was going
  /// fine. See [UploadSource].
  static const uploadStagingSubdirectory = 'uploads';

  /// Assembles a runtime, opening whatever is not supplied.
  ///
  /// [database], [servers] and [credentials] are injected by the UI isolate
  /// and by tests; the service isolate passes none of them.
  static Future<TransferRuntime> build({
    AppDatabase? database,
    ServerRepository? servers,
    CredentialStore? credentials,
    DownloadDestinationResolver? resolver,
    Directory? partDirectory,
    Directory? uploadStagingDirectory,
    UploadSource? uploadSource,
    SettingsStore? settings,
    int? concurrency,
    BackgroundGrace? background,
    BackgroundGraceText? backgroundText,
  }) async {
    // Read from `shared_preferences`, not passed in from the UI: section
    // 3.3's service isolate builds its own runtime and has no access to the
    // UI's providers. This is the reason `SettingsStore` lives in preferences
    // rather than in the database (it has no database when this runs).
    final chosen =
        concurrency ??
        (await (settings ?? SettingsStore()).read()).transferConcurrency;

    final ownsDatabase = database == null;
    final db = database ?? AppDatabase.open();
    // The same probe `main` runs, and for the same reason. This builder
    // also runs in the transfer isolate, which has none of the UI's
    // providers and so cannot inherit the override: without asking again
    // here, a background transfer on a keyringless Linux session would abort
    // the process from C++ exactly as the UI used to. See
    // lib/core/secret_service.dart.
    final store =
        credentials ??
        (await hasSecretService()
            ? SecureCredentialStore()
            : const UnavailableCredentialStore());
    final serverRepository =
        servers ?? DriftServerRepository(database: db, credentialStore: store);
    final transfers = DriftTransferRepository(database: db);
    final destinations = resolver ?? DownloadDestinationResolver();

    final parts = partDirectory ?? await defaultPartDirectory();
    if (!parts.existsSync()) await parts.create(recursive: true);

    final staging =
        uploadStagingDirectory ?? await defaultUploadStagingDirectory();
    final uploads =
        uploadSource ?? PlatformUploadSource(stagingDirectory: staging);

    final queue = TransferQueue(
      repository: transfers,
      sessions: SmbTransferSessions(
        servers: serverRepository,
        credentials: store,
      ),
      partDirectory: parts,
      // A function, not an instance: the user can change where downloads go,
      // or revoke a folder's permission, between one transfer and the next.
      // `resolve` is async, so the queue's synchronous factory hands back a
      // destination that defers to it.
      destination: () => _DeferredDestination(destinations.resolve()),
      uploadSource: uploads,
      concurrency: chosen,
      // Section 7's iOS reprieve. On Android this resolves to a
      // `NoBackgroundGrace` and does nothing, because the foreground service
      // already covers it with a stronger guarantee.
      background: background ?? _defaultGrace(),
      backgroundText: backgroundText,
    );

    _log.fine('assembled a transfer runtime (concurrency $chosen)');
    return TransferRuntime(
      queue: queue,
      repository: transfers,
      database: ownsDatabase ? db : null,
    );
  }

  /// The reprieve for this platform.
  ///
  /// Chosen here rather than inside `PlatformBackgroundGrace` so that the
  /// Pigeon channel is never constructed on a platform that has none -- the
  /// transfer service isolate runs on Android, and building an iOS channel
  /// there would be a dead object for the life of the process.
  static BackgroundGrace _defaultGrace() =>
      Platform.isIOS ? PlatformBackgroundGrace() : const NoBackgroundGrace();

  /// The app-private directory holding `.part` files.
  static Future<Directory> defaultPartDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, partSubdirectory));
  }

  /// The app-private directory a shared file is staged in before upload.
  static Future<Directory> defaultUploadStagingDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, uploadStagingSubdirectory));
  }
}

/// A destination that resolves itself on first use.
///
/// [TransferQueue.destination] is a synchronous factory, and resolving which
/// of section 4.3's four destinations applies needs a platform round trip.
/// Rather than widen the queue's seam to async -- it has no other reason to
/// be -- the resolution is awaited at the point the worker actually
/// publishes, which is once per transfer and after every byte has moved.
final class _DeferredDestination implements DownloadDestination {
  new(this._resolved);

  final Future<DownloadDestination> _resolved;

  @override
  String get describe => 'deferred';

  @override
  Future<Result<PublishedFile>> publish({
    required File partFile,
    required String fileName,
  }) async =>
      await (await _resolved).publish(partFile: partFile, fileName: fileName);

  @override
  Future<String> uniqueName(String fileName) async =>
      await (await _resolved).uniqueName(fileName);
}

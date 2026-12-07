/// Assembles a transfer queue from nothing but platform services.
library;

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/transfers/application/destination_resolver.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_sessions.dart';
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
    int concurrency = TransferQueue.defaultConcurrency,
  }) async {
    final ownsDatabase = database == null;
    final db = database ?? AppDatabase.open();
    final store = credentials ?? SecureCredentialStore();
    final serverRepository =
        servers ?? DriftServerRepository(database: db, credentialStore: store);
    final transfers = DriftTransferRepository(database: db);
    final destinations = resolver ?? DownloadDestinationResolver();

    final parts = partDirectory ?? await defaultPartDirectory();
    if (!parts.existsSync()) await parts.create(recursive: true);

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
      concurrency: concurrency,
    );

    _log.fine('assembled a transfer runtime (concurrency $concurrency)');
    return TransferRuntime(
      queue: queue,
      repository: transfers,
      database: ownsDatabase ? db : null,
    );
  }

  /// The app-private directory holding `.part` files.
  static Future<Directory> defaultPartDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, partSubdirectory));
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

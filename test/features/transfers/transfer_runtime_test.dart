// Assembling a queue from nothing but platform services. This is the path the
// foreground service's isolate takes, where none of the UI's objects exist, so
// the test supplies nothing the service would not have.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/transfers/application/destination_resolver.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/platform_stubs.dart';

/// A credential store with one password in it.
class _OneCredential implements CredentialStore {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<void> write(String key, String value) async => _store[key] = value;

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> delete(String key) async => _store.remove(key);

  @override
  Future<bool> has(String key) async => _store.containsKey(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory paths;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    paths = stubPathProvider();
  });

  test('builds a queue from an injected database', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    final runtime = await TransferRuntimeBuilder.build(
      database: db,
      credentials: _OneCredential(),
      resolver: DownloadDestinationResolver(isAndroid: false),
    );
    addTearDown(runtime.queue.dispose);

    expect(runtime.queue.isStarted, isFalse);
    // Null when the database was handed in: closing somebody else's
    // connection on dispose would take the UI's database down with the
    // service.
    expect(runtime.database, isNull);
    expect(runtime.repository, isNotNull);
  });

  test('the part directory is under app support, not cache', () async {
    final directory = await TransferRuntimeBuilder.defaultPartDirectory();

    // The OS may clear a cache directory under storage pressure, and doing
    // that to a half-finished 5 GB download throws away the one thing a
    // resume needs.
    expect(directory.path, startsWith('${paths.path}/support'));
    expect(
      directory.path,
      endsWith(TransferRuntimeBuilder.partSubdirectory),
    );
  });

  test('the part directory exists once a runtime is built', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    final runtime = await TransferRuntimeBuilder.build(
      database: db,
      credentials: _OneCredential(),
      resolver: DownloadDestinationResolver(isAndroid: false),
    );
    addTearDown(runtime.queue.dispose);

    expect(runtime.queue.partDirectory.existsSync(), isTrue);
  });

  test('the queue it builds can enqueue and recover', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final credentials = _OneCredential();
    final servers = DriftServerRepository(
      database: db,
      credentialStore: credentials,
    );
    await servers.save(
      const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
      password: 'hunter2',
    );

    final runtime = await TransferRuntimeBuilder.build(
      database: db,
      servers: servers,
      credentials: credentials,
      resolver: DownloadDestinationResolver(isAndroid: false),
      // One at a time, so the item below stays in a state the test can see.
      concurrency: 1,
    );
    addTearDown(runtime.queue.dispose);

    await runtime.repository.enqueue(
      TransferItem(
        id: runtime.repository.newId(),
        direction: TransferDirection.download,
        serverId: 's1',
        share: 'media',
        remotePath: 'film.mkv',
        fileName: 'film.mkv',
        createdAt: DateTime.now().toUtc(),
        state: TransferState.running,
      ),
    );

    // What `start` does first: a row still marked `running` belongs to a
    // process that no longer exists. Section 4.3's acceptance test -- kill
    // the app mid-download, relaunch, resume -- is this line.
    final recovered = await runtime.repository.recoverInterrupted();
    expect(recovered, 1);
    final items = await runtime.repository.loadAll();
    expect(items.single.state, TransferState.queued);
  });

  test('a credential is never written anywhere but the keystore', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final credentials = _OneCredential();
    final servers = DriftServerRepository(
      database: db,
      credentialStore: credentials,
    );
    await servers.save(
      const ServerProfile(id: 's1', displayName: 'NAS', host: 'nas.local'),
      password: 'hunter2',
    );

    await TransferRuntimeBuilder.build(
      database: db,
      servers: servers,
      credentials: credentials,
      resolver: DownloadDestinationResolver(isAndroid: false),
    );

    // Section 3.3: the background isolate reads credentials from secure
    // storage itself, and nothing else holds a copy. Assembling a runtime
    // must not have put one on disk under the app's own directories.
    for (final entity in paths.listSync(recursive: true)) {
      if (entity is! File) continue;
      final bytes = entity.readAsBytesSync();
      expect(
        _contains(bytes, 'hunter2'),
        isFalse,
        reason: 'found the password in ${entity.path}',
      );
    }
  });
}

/// Whether [haystack] holds [needle] as raw bytes.
bool _contains(Uint8List haystack, String needle) {
  final pattern = needle.codeUnits;
  for (var i = 0; i + pattern.length <= haystack.length; i++) {
    var match = true;
    for (var j = 0; j < pattern.length; j++) {
      if (haystack[i + j] != pattern[j]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}

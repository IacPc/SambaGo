/// The playback feature's dependency graph.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/features/playback/application/open_in_player.dart';
import 'package:samba_go/features/playback/application/open_local_file.dart';
import 'package:samba_go/features/playback/application/player_backend.dart';
import 'package:samba_go/features/playback/application/resume_positions.dart';
import 'package:samba_go/features/playback/application/streaming_host.dart';
import 'package:samba_go/features/playback/application/streaming_session.dart';
import 'package:samba_go/features/settings/application/settings_controller.dart';

part 'playback_providers.g.dart';

/// The subdirectory of the cache that holds files opened in other apps.
const mediaCacheSubdirectory = 'media';

/// Where remembered playback positions live.
@Riverpod(keepAlive: true)
ResumePositions resumePositions(Ref ref) =>
    ResumePositions(database: ref.watch(appDatabaseProvider));

/// The LRU cache from section 4.4.3.
///
/// Under the *cache* directory, not app support: these files are
/// reconstructible from the server, and the platform is entitled to delete
/// them when storage runs low. `MediaCache` evicts by its own cap as well,
/// because the platform's own clearing is all-or-nothing.
@Riverpod(keepAlive: true)
Future<MediaCache> mediaCache(Ref ref) async {
  final base = await getApplicationCacheDirectory();
  // Watched, not read: changing the cap in settings has to take effect
  // without a restart, and section 4.4.3 calls the cap "configurable".
  final settings = await ref.watch(settingsControllerProvider.future);
  return MediaCache(
    directory: Directory(p.join(base.path, mediaCacheSubdirectory)),
    maxBytes: settings.cacheSizeBytes,
  );
}

/// Hands a published URL to an external player.
@Riverpod(keepAlive: true)
PlayerLauncher playerLauncher(Ref ref) => PlatformPlayerLauncher();

/// Hands a local file to whatever app opens its type.
@Riverpod(keepAlive: true)
LocalFileOpener localFileOpener(Ref ref) => PlatformLocalFileOpener();

/// The download-then-open flow for images and other non-streamable files.
@Riverpod(keepAlive: true)
Future<OpenLocalFile> openLocalFile(Ref ref) async => OpenLocalFile(
  cache: await ref.watch(mediaCacheProvider.future),
  opener: ref.watch(localFileOpenerProvider),
);

/// The one streaming session, holding the proxy and the keep-alive service.
///
/// `keepAlive` because the proxy must outlive the screen that started it: the
/// user is in VLC by then, and this provider's whole job is to still be here
/// when VLC asks for the next range.
@Riverpod(keepAlive: true)
StreamingSession streamingSession(Ref ref) {
  late final StreamingSession session;
  final host = defaultStreamingHost(onStopRequested: () => session.stop());
  session = StreamingSession(
    host: host,
    resumePositions: ref.watch(resumePositionsProvider),
  );
  ref.onDispose(session.dispose);
  return session;
}

/// The in-app player's backend.
///
/// One per app rather than one per screen: constructing a `Player` loads
/// libmpv and allocates a decoder, which is wasteful to repeat for every file
/// and visibly slow on a cold start.
@Riverpod(keepAlive: true)
PlayerBackend playerBackend(Ref ref) {
  final backend = MediaKitPlayerBackend();
  ref.onDispose(backend.dispose);
  return backend;
}

/// The thumbnail pipeline, wired up.
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/features/settings/application/settings_controller.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/thumbnails/application/network_cost.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_loader.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_store.dart';

part 'thumbnail_providers.g.dart';

/// Where thumbnails are kept on disk.
@Riverpod(keepAlive: true)
ThumbnailStore thumbnailStore(Ref ref) {
  // Synchronous, with the directory resolved lazily by the store's own
  // `create`: a grid builds its first tiles in the same frame as the listing
  // arrives, and an async provider there would flash every tile's placeholder.
  return ThumbnailStore(directory: _thumbnailDirectory);
}

/// Set once at startup, so [thumbnailStore] can stay synchronous.
Directory _thumbnailDirectory = Directory.systemTemp;

/// Resolves the thumbnail directory. Called from `main` before the first frame.
Future<void> initialiseThumbnailDirectory() async {
  // The cache directory, not support: thumbnails are regenerable, and the OS
  // reclaiming them under storage pressure is the correct outcome. The media
  // cache makes the same choice for the same reason.
  final cache = await getApplicationCacheDirectory();
  _thumbnailDirectory = await defaultThumbnailDirectory(cache);
}

/// Whether the network is metered.
///
/// Its own provider so a test, and a platform without `connectivity_plus`,
/// can answer without a platform channel.
@Riverpod(keepAlive: true)
NetworkCost networkCost(Ref ref) => PlatformNetworkCost();

/// The loader, shared by every folder.
///
/// One loader app-wide, not one per folder: section 4.2's concurrency limit
/// has to hold across the whole app, and a loader per folder would allow three
/// fetches for each folder the user has open in the back stack.
@Riverpod(keepAlive: true)
ThumbnailLoader thumbnailLoader(Ref ref) => ThumbnailLoader(
  store: ref.watch(thumbnailStoreProvider),
  // A function rather than a watched value: the gate is consulted per
  // request, and changing the policy should not rebuild the loader and
  // discard a queue of fetches that are already running.
  settings: () =>
      ref.read(settingsControllerProvider).value ?? const AppSettings(),
  networkCost: ref.watch(networkCostProvider),
);

/// The set of images a viewer swipes through, and their neighbours.
library;

import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// One image in the gallery.
@immutable
final class GalleryImage {
  /// Creates an entry.
  const new({required this.entry, required this.path});

  /// The listing entry.
  final SmbEntry entry;

  /// Its full path on the share.
  final SmbPath path;

  /// The file's name.
  String get name => entry.name;
}

/// The images in one folder, in the order the browser showed them.
///
/// Section 4.4.3's built-in viewer SHOULD: "swipe through the images in the
/// current folder, pinch-zoom, prefetch neighbours, honour EXIF orientation".
/// This is the model behind the first and third of those; the widget handles
/// the other two, because zoom and orientation are rendering concerns.
final class ImageGallery {
  /// Creates a gallery over [images], starting at [initialIndex].
  new({
    required this.images,
    required this.initialIndex,
    required this.repository,
    required this.cache,
    required this.poolKey,
  }) : assert(images.isNotEmpty, 'a gallery needs at least one image');

  /// Builds a gallery from a folder's listing.
  ///
  /// Keeps only images, in the listing's own order, so that swiping matches
  /// what the user saw in the browser rather than a second sort nobody asked
  /// for. Returns null when [selected] is not an image or the folder holds
  /// none.
  static ImageGallery? fromListing({
    required Iterable<SmbEntry> entries,
    required SmbEntry selected,
    required SmbPath folder,
    required SmbRepository repository,
    required MediaCache cache,
    required String poolKey,
  }) {
    final images = <GalleryImage>[];
    for (final entry in entries) {
      if (entry.type != SmbEntryType.file) continue;
      if (MimeMap.kindOf(entry.name) != MediaKind.image) continue;
      final path = folder.child(entry.name);
      if (path case Ok<SmbPath>(:final value)) {
        images.add(GalleryImage(entry: entry, path: value));
      }
    }
    if (images.isEmpty) return null;
    final index = images.indexWhere((i) => i.name == selected.name);
    if (index < 0) return null;
    return ImageGallery(
      images: images,
      initialIndex: index,
      repository: repository,
      cache: cache,
      poolKey: poolKey,
    );
  }

  /// The images, in listing order.
  final List<GalleryImage> images;

  /// Where the viewer opens.
  final int initialIndex;

  /// Where the bytes come from.
  final SmbRepository repository;

  /// Where fetched images are kept.
  final MediaCache cache;

  /// Which connection pool [repository] belongs to, for the cache key.
  final String poolKey;

  /// How many neighbours either side to fetch ahead of the user.
  ///
  /// One each way. Two would make a fast swipe through a 500-photo folder
  /// queue five fetches per gesture against a NAS that serves them one at a
  /// time, which is slower than fetching on demand.
  static const int prefetchRadius = 1;

  static final _log = Logger('playback.gallery');

  final _inFlight = <String, Future<Result<String>>>{};

  /// How many images there are.
  int get length => images.length;

  /// Fetches image [index] into the cache and returns its local path.
  ///
  /// Concurrent calls for the same image share one fetch, which is what makes
  /// prefetching safe: swiping onto an image already being prefetched waits
  /// for that fetch rather than starting a second one.
  Future<Result<String>> fileFor(int index, {CancelToken? cancel}) {
    if (index < 0 || index >= images.length) {
      return Future.syncValue(Err(SmbFailure.of(SmbFailureKind.notFound)));
    }
    final image = images[index];
    final existing = _inFlight[image.name];
    if (existing != null) return existing;

    final fetch = _fetch(image, cancel: cancel);
    _inFlight[image.name] = fetch;
    return fetch.whenComplete(() => _inFlight.remove(image.name));
  }

  /// Fetches the neighbours of [index], ignoring failures.
  ///
  /// Deliberately not awaited by the caller: a prefetch that fails or is slow
  /// must not hold up the image the user is looking at.
  void prefetchAround(int index) {
    for (var offset = 1; offset <= prefetchRadius; offset++) {
      for (final neighbour in [index - offset, index + offset]) {
        if (neighbour < 0 || neighbour >= images.length) continue;
        unawaited(
          fileFor(neighbour).then((result) {
            if (result case Err(:final failure)) {
              _log.fine('prefetch skipped: ${failure.runtimeType}');
            }
          }),
        );
      }
    }
  }

  Future<Result<String>> _fetch(
    GalleryImage image, {
    CancelToken? cancel,
  }) async {
    final hit = await cache.lookup(
      poolKey: poolKey,
      path: image.path,
      size: image.entry.size,
      modified: image.entry.modified,
    );
    if (hit != null) return Ok(hit.path);

    if (!cache.directory.existsSync()) {
      cache.directory.createSync(recursive: true);
    }
    final destination = cache.fileFor(
      poolKey: poolKey,
      path: image.path,
      size: image.entry.size,
      modified: image.entry.modified,
    );
    final partial = '${destination.path}.part';

    final fetched = await repository.download(
      image.path,
      partial,
      cancel: cancel,
    );
    switch (fetched) {
      case Err(:final failure):
        final leftover = File(partial);
        if (leftover.existsSync()) leftover.deleteSync();
        return Err(failure);
      case Ok():
        File(partial).renameSync(destination.path);
        await cache.admit(destination);
        return Ok(destination.path);
    }
  }
}

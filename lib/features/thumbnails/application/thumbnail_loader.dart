/// Section 4.2's thumbnail pipeline: cache, EXIF fast path, then decode.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/thumbnails/application/exif_thumbnail.dart';
import 'package:samba_go/features/thumbnails/application/network_cost.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_store.dart';
import 'package:samba_go/features/thumbnails/domain/thumbnail_request.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Turns a file on a share into a small picture, as cheaply as it can.
///
/// The order is section 4.2's, and each step exists to avoid the next one's
/// cost:
///
///  1. the disk cache, which costs a `stat`;
///  2. the embedded EXIF thumbnail, from the first 128 KiB;
///  3. a whole-file fetch and a decode at thumbnail size, for files under a
///     cap.
///
/// Step 3 is the one that must be rationed, and it is why [maxConcurrent] and
/// the size cap exist. A 10,000-file folder of 8 MB photos would otherwise
/// try to move 80 GB the moment it is opened.
final class ThumbnailLoader {
  /// Creates a loader.
  new({
    required this.store,
    required this.settings,
    NetworkCost? networkCost,
    this.maxConcurrent = 3,
    this.maxDecodeBytes = defaultMaxDecodeBytes,
    this.targetSize = defaultTargetSize,
  }) : networkCost = networkCost ?? PlatformNetworkCost();

  /// The largest file the slow path will fetch whole.
  ///
  /// Section 4.2 asks for "files under a size cap" without naming one. 12 MB
  /// covers a phone photo and a scanned page, and excludes the RAW files and
  /// panoramas where a grid tile is not worth tens of megabytes. A file over
  /// the cap simply has no thumbnail, which is a visible icon rather than a
  /// silent stall.
  static const int defaultMaxDecodeBytes = 12 * 1024 * 1024;

  /// The longest edge of a generated thumbnail, in pixels.
  ///
  /// 256 rather than the tile's own size: a tile is about 96 dp, and at a
  /// 3x device pixel ratio that is 288 physical pixels. Generating at the
  /// logical size would look soft on every phone sold in the last decade.
  static const int defaultTargetSize = 256;

  static final _log = Logger('thumbnails');

  /// Where generated thumbnails are kept.
  final ThumbnailStore store;

  /// The current settings, for [ThumbnailPolicy].
  final AppSettings Function() settings;

  /// Whether the network is metered.
  final NetworkCost networkCost;

  /// How many fetches may run at once. Section 4.2's "at most 2-3".
  final int maxConcurrent;

  /// The size cap for the decode path.
  final int maxDecodeBytes;

  /// The longest edge of the output.
  final int targetSize;

  var _running = 0;
  final _waiting = <_Pending>[];

  /// In-flight and queued work, so two tiles for one file share a fetch.
  ///
  /// A folder of duplicates, or a rebuild while a fetch is in flight, would
  /// otherwise ask twice for the same bytes.
  final Map<String, Future<Thumbnail?>> _inFlight = {};

  /// The thumbnail for [request], or null when there is not going to be one.
  ///
  /// Null is a normal answer, not a failure: a file over the cap, a policy
  /// that says no, a format with nothing to extract, and a server that
  /// refused all produce it. The caller shows a type icon.
  ///
  /// Cancelling [cancel] abandons the work. Section 4.2: "cancel when the tile
  /// scrolls off-screen" -- without it, flinging through a long folder leaves
  /// a queue of fetches for tiles nobody is looking at, and the ones on screen
  /// wait behind them.
  /// [session] must already be bound to the share [request] names; the
  /// caller has one because it just listed the folder. Taking it as an
  /// argument rather than looking it up by pool key is deliberate: the
  /// session manager is keyed on a full [SmbTarget], credentials included, and
  /// a pool-key-to-session map here would be a second, staler copy of it.
  Future<Thumbnail?> load(
    ThumbnailRequest request, {
    required SmbRepository session,
    CancelToken? cancel,
  }) async {
    // The cache first, and before the policy gate: a thumbnail already on
    // disk costs no network at all, so refusing to show it on a metered
    // connection would be pointless cruelty.
    final cached = await store.read(request);
    if (cached != null) return cached;

    if (cancel?.isCancelled ?? false) return null;

    final policy = settings().thumbnails;
    if (policy == ThumbnailPolicy.off) return null;
    if (policy == ThumbnailPolicy.unmeteredOnly &&
        await networkCost.isMetered()) {
      return null;
    }

    final existing = _inFlight[request.identity];
    if (existing != null) return await existing;

    // Stored before it is awaited, so a second tile asking for the same file
    // in the same frame finds it.
    final work = _schedule(request, session: session, cancel: cancel);
    _inFlight[request.identity] = work;
    try {
      return await work;
    } finally {
      // `remove` hands back the future it removed, which the lint reads as a
      // dropped future; it is the one just awaited.
      _inFlight.remove(request.identity)?.ignore();
    }
  }

  /// Runs [request] when a slot frees up.
  ///
  /// The slot is acquired *before* the cancellation check and released in a
  /// `finally`, which is the only arrangement that cannot deadlock. An earlier
  /// version checked cancellation straight after waking and returned, without
  /// passing the slot on -- so one tile scrolled off while queued permanently
  /// consumed a worker, and three of them froze every thumbnail in the app
  /// until it was restarted. A test found it; the shape below makes it
  /// impossible rather than fixed.
  Future<Thumbnail?> _schedule(
    ThumbnailRequest request, {
    required SmbRepository session,
    CancelToken? cancel,
  }) async {
    await _acquire();
    try {
      // Checked here, not only in `load`: a tile can scroll off while its
      // request sits in the queue, and on a fling that is the common case.
      if (cancel?.isCancelled ?? false) return null;
      return await _fetch(request, session: session, cancel: cancel);
    } finally {
      _releaseSlot();
    }
  }

  /// Takes a slot, waiting for one if they are all busy.
  ///
  /// `_running` is incremented by whoever grants the slot -- here when one is
  /// free, and in [_releaseSlot] when one is handed over. Transferring it
  /// rather than letting the woken request increment on resume is what stops
  /// two requests being granted the same slot: the gap between completing a
  /// completer and the awaiting code resuming is a whole microtask.
  Future<void> _acquire() async {
    if (_running < maxConcurrent) {
      _running++;
      return;
    }
    final pending = _Pending();
    _waiting.add(pending);
    await pending.ready.future;
  }

  /// Gives up a slot, handing it to the longest-waiting request if there is
  /// one.
  void _releaseSlot() {
    _running--;
    while (_waiting.isNotEmpty) {
      final next = _waiting.removeAt(0);
      if (next.ready.isCompleted) continue;
      _running++;
      next.ready.complete();
      return;
    }
  }

  Future<Thumbnail?> _fetch(
    ThumbnailRequest request, {
    required SmbRepository session,
    CancelToken? cancel,
  }) async {
    final fromExif = await _fromExif(session, request, cancel: cancel);
    if (fromExif != null) return fromExif;

    if (cancel?.isCancelled ?? false) return null;
    if (request.size > maxDecodeBytes) {
      _log.fine('over the decode cap, so no thumbnail');
      return null;
    }
    return await _byDecoding(session, request, cancel: cancel);
  }

  /// The fast path: the embedded thumbnail, from the head of the file.
  Future<Thumbnail?> _fromExif(
    SmbRepository session,
    ThumbnailRequest request, {
    CancelToken? cancel,
  }) async {
    final wanted = request.size < ExifThumbnailReader.headBytes
        ? request.size
        : ExifThumbnailReader.headBytes;
    if (wanted <= 0) return null;

    final head = await _readRange(session, request, wanted, cancel: cancel);
    if (head == null) return null;

    final found = ExifThumbnailReader.read(head);
    if (found == null) return null;

    final thumbnail = Thumbnail(
      bytes: found.bytes,
      source: ThumbnailSource.exif,
      quarterTurns: found.quarterTurns,
    );
    await store.write(request, thumbnail);
    return thumbnail;
  }

  /// The slow path: fetch the file and re-encode it small.
  Future<Thumbnail?> _byDecoding(
    SmbRepository session,
    ThumbnailRequest request, {
    CancelToken? cancel,
  }) async {
    final bytes = await _readRange(
      session,
      request,
      request.size,
      cancel: cancel,
    );
    if (bytes == null || (cancel?.isCancelled ?? false)) return null;

    final small = await _resize(bytes);
    if (small == null) return null;

    final thumbnail = Thumbnail(
      bytes: small,
      source: ThumbnailSource.decoded,
      // Flutter's own decoder applied the EXIF orientation on the way in, so
      // the re-encoded bytes are already upright.
      quarterTurns: 0,
    );
    await store.write(request, thumbnail);
    return thumbnail;
  }

  /// Decodes [bytes] at thumbnail size and re-encodes as PNG.
  ///
  /// `instantiateImageCodec`'s `targetWidth` is what section 4.2 means by
  /// "decode at thumbnail size": the full-size bitmap is never materialised,
  /// so a 40-megapixel photo does not need 160 MB of memory to make a 256-pixel
  /// picture.
  Future<Uint8List?> _resize(Uint8List bytes) async {
    ui.Codec? codec;
    try {
      final descriptor = await ui.ImageDescriptor.encoded(
        await ui.ImmutableBuffer.fromUint8List(bytes),
      );
      final longest = descriptor.width > descriptor.height
          ? descriptor.width
          : descriptor.height;
      // Never scale *up*: a 64-pixel icon re-encoded at 256 is bigger on disk
      // than the original and no better to look at.
      final scale = longest <= targetSize ? 1.0 : targetSize / longest;
      codec = await descriptor.instantiateCodec(
        targetWidth: (descriptor.width * scale).round().clamp(1, targetSize),
        targetHeight: (descriptor.height * scale).round().clamp(1, targetSize),
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      descriptor.dispose();
      return data?.buffer.asUint8List();
    } on Object {
      // An unsupported format, or a corrupt file. Both mean "no thumbnail",
      // and neither should take a folder listing down with it.
      _log.fine('could not decode a file for a thumbnail');
      return null;
    } finally {
      codec?.dispose();
    }
  }

  /// Reads the first [length] bytes of the file, or null on any failure.
  Future<Uint8List?> _readRange(
    SmbRepository session,
    ThumbnailRequest request,
    int length, {
    CancelToken? cancel,
  }) async {
    final chunks = <int>[];
    try {
      final stream = session.openRead(
        request.path,
        length: length,
        cancel: cancel,
      );
      await for (final chunk in stream) {
        chunks.addAll(chunk);
        if (chunks.length >= length) break;
        if (cancel?.isCancelled ?? false) return null;
      }
    } on Object {
      // A thumbnail is never worth surfacing an error for. The tile falls
      // back to its type icon and the user sees a folder that works.
      _log.fine('a thumbnail read failed');
      return null;
    }
    if (chunks.isEmpty) return null;
    return Uint8List.fromList(
      chunks.length > length ? chunks.sublist(0, length) : chunks,
    );
  }
}

/// One request waiting for a slot.
final class _Pending {
  final ready = Completer<void>();
}

/// Where the on-disk thumbnails live, relative to the cache directory.
const thumbnailSubdirectory = 'thumbnails';

/// The default thumbnail directory, under the system cache.
Future<Directory> defaultThumbnailDirectory(Directory cacheRoot) async =>
    Directory(p.join(cacheRoot.path, thumbnailSubdirectory));

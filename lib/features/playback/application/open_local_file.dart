/// Section 4.4.3's download-then-open flow, for files no player will stream.
library;

import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/platform/playback.g.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Hands a file already on local disk to another app.
///
/// A seam for the same reason as `PlayerLauncher`: the generated channel
/// throws on a test host, and feature code should not know it exists.
abstract interface class LocalFileOpener {
  /// Opens [path] in whatever app handles [mimeType].
  ///
  /// Returns false when nothing does, which section 4.4.3 answers with the
  /// built-in viewer or a share action rather than an error.
  Future<bool> open(String path, String mimeType);

  /// Offers [path] to the share sheet.
  Future<bool> share(String path, String mimeType);
}

/// The Android opener, over the Pigeon channel.
final class PlatformLocalFileOpener implements LocalFileOpener {
  /// Creates an opener.
  new({PlayerHandoff? handoff}) : _handoff = handoff ?? PlayerHandoff();

  final PlayerHandoff _handoff;

  static final _log = Logger('playback.open');

  @override
  Future<bool> open(String path, String mimeType) async {
    try {
      return await _handoff.openLocalFile(path, mimeType);
    } on Object catch (e) {
      _log.fine('could not open a local file: ${e.runtimeType}');
      return false;
    }
  }

  @override
  Future<bool> share(String path, String mimeType) async {
    try {
      return await _handoff.shareLocalFile(path, mimeType);
    } on Object catch (e) {
      _log.fine('could not share a local file: ${e.runtimeType}');
      return false;
    }
  }
}

/// How an open went.
enum OpenOutcome {
  /// An app took it.
  opened,

  /// The bytes are cached, but no installed app would open them.
  noApp,

  /// The user cancelled the download.
  cancelled,
}

/// The result, with the cached file when there is one.
final class OpenResult {
  /// Creates a result.
  const new({required this.outcome, this.file});

  /// What happened.
  final OpenOutcome outcome;

  /// Where the bytes are, when they were fetched.
  ///
  /// Present even when [outcome] is [OpenOutcome.noApp], so the caller can
  /// offer the built-in viewer or a share action over the same file rather
  /// than fetching it twice.
  final File? file;
}

/// Downloads a file to the cache and opens it in another app.
///
/// Section 4.4.3. Why this is not just a transfer-queue download: a download
/// publishes into the user's Downloads folder, which is not where a file the
/// user only wants to *look at* belongs, and it does not block on finishing.
/// This is a cancellable foreground fetch into an LRU cache, and the file is
/// never published.
final class OpenLocalFile {
  /// Creates the use case.
  const new({required this.cache, required this.opener});

  /// Where fetched files are kept.
  final MediaCache cache;

  /// How a file reaches another app.
  final LocalFileOpener opener;

  static final _log = Logger('playback.open');

  /// Fetches [entry] if it is not cached, then opens it.
  ///
  /// [onProgress] receives bytes fetched and the total, for the progress the
  /// section asks to be cancellable. A cache hit calls it once, complete, so
  /// a UI does not flash an empty bar for a file it already has.
  Future<Result<OpenResult>> call({
    required SmbEntry entry,
    required SmbPath path,
    required SmbRepository repository,
    required String poolKey,
    void Function(int done, int total)? onProgress,
    CancelToken? cancel,
  }) async {
    final mimeType = MimeMap.intentMimeType(entry.name);

    final hit = await cache.lookup(
      poolKey: poolKey,
      path: path,
      size: entry.size,
      modified: entry.modified,
    );
    if (hit != null) {
      onProgress?.call(entry.size, entry.size);
      return Ok(await _hand(hit.file, mimeType));
    }

    if (!cache.directory.existsSync()) {
      cache.directory.createSync(recursive: true);
    }
    final destination = cache.fileFor(
      poolKey: poolKey,
      path: path,
      size: entry.size,
      modified: entry.modified,
    );
    // Written to `<name>.part` and renamed, so a process killed mid-fetch
    // cannot leave a truncated file that looks like a cache hit. `_entries`
    // skips `.part` for the same reason.
    final partial = File('${destination.path}.part');

    final fetched = await repository.download(
      path,
      partial.path,
      onProgress: onProgress,
      cancel: cancel,
    );

    switch (fetched) {
      case Err(:final failure):
        if (partial.existsSync()) partial.deleteSync();
        if (cancel?.isCancelled ?? false) {
          return const Ok(OpenResult(outcome: OpenOutcome.cancelled));
        }
        return Err(failure);
      case Ok():
        partial.renameSync(destination.path);
        await cache.admit(destination);
        _log.fine('cached a file for opening');
        return Ok(await _hand(destination, mimeType));
    }
  }

  /// Offers a cached file to the share sheet.
  Future<bool> shareCached(File file, String name) =>
      opener.share(file.path, MimeMap.intentMimeType(name));

  Future<OpenResult> _hand(File file, String mimeType) async {
    final opened = await opener.open(file.path, mimeType);
    return OpenResult(
      outcome: opened ? OpenOutcome.opened : OpenOutcome.noApp,
      file: file,
    );
  }
}

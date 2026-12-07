@Tags(['integration'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/image_gallery.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/features/playback/application/open_local_file.dart';
import 'package:samba_go/features/playback/application/resume_positions.dart';
import 'package:samba_go/features/playback/application/streaming_host.dart';
import 'package:samba_go/features/playback/application/streaming_session.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

import 'matrix.dart';

/// Section 4.4's playback paths, against the real Samba matrix.
///
/// What a fake cannot settle, and what this covers:
///
///  - the proxy serving a **real HTTP range** out of a real SMB read, which is
///    the one thing every external player does first and the one thing a fake
///    repository can only pretend to do;
///  - `Accept-Ranges` and `Content-Range` being the headers VLC actually
///    looks for before it will let the user seek at all;
///  - a **byte-identical** fetch through the cache, so the file an image or
///    document app opens is the file on the share;
///  - sidecar subtitles being discovered in a real directory listing, with
///    the real names the dataset carries.
///
/// Read-only against the seeded `public` share, so it is safe to run
/// alongside the other integration tests. Skips cleanly when the matrix is
/// not running, per section 10.2.
void main() {
  // No `TestWidgetsFlutterBinding.ensureInitialized()` here, deliberately.
  // That binding installs an `HttpOverrides` which answers *every* request
  // with 400 and never opens a socket -- so the proxy tests below would
  // "fail" without the proxy having been asked anything at all. Nothing in
  // this file needs the binding: the database is in memory and there is no
  // connectivity stream.
  late Directory root;
  late DartSmb2Repository smb;
  late MediaCache cache;
  var connected = false;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('m4_playback');
    cache = MediaCache(directory: Directory('${root.path}/cache'));
    if (!await matrixReachable()) return;
    connected = true;
    smb = DartSmb2Repository(
      target: SmbTarget(
        host: matrixHost,
        share: 'public',
        port: matrixPort,
        username: matrixUser,
        password: matrixPassword,
      ),
    );
  });

  tearDown(() async {
    if (connected) {
      connected = false;
      await smb.disconnect();
    }
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  SmbPath path(String p) => SmbPath.parseOrThrow(p);

  /// The listing entry for [name] under [folder], from the real server.
  Future<SmbEntry> entryFor(String folder, String name) async {
    final listing = expectOk(await smb.listDirectory(path(folder)));
    return listing.firstWhere(
      (e) => e.name == name,
      orElse: () => fail('the dataset has no $folder/$name'),
    );
  }

  /// A session over the real server, with no notification and no resume.
  Future<StreamingSession> session(AppDatabase db) async {
    final made = StreamingSession(
      host: const NoStreamingHost(),
      resumePositions: ResumePositions(database: db),
    );
    addTearDown(made.dispose);
    return made;
  }

  const text = StreamingNotificationText(
    channelName: 'Streaming',
    channelDescription: 'while streaming',
    title: 'Streaming',
    stopAction: 'Stop',
  );

  group('the proxy, over real SMB', () {
    matrixTest('serves a range, and says it serves ranges', () async {
      // The first thing VLC does: a HEAD or a short range to find out whether
      // it may seek. Without `Accept-Ranges` it plays from the start only,
      // which section 4.4.1 exists to prevent.
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final streaming = await session(db);
      final entry = await entryFor('media', 'with-subs.mkv');

      final target = expectOk(
        await streaming.publish(
          serverId: 'matrix',
          share: 'public',
          entry: entry,
          path: path('media/with-subs.mkv'),
          repository: smb,
          poolKey: 'matrix/public',
          text: text,
        ),
      );

      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(target.url);
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-1023');
      final response = await request.close();
      final bytes = await response.fold<List<int>>(
        [],
        (all, chunk) => all..addAll(chunk),
      );

      expect(response.statusCode, HttpStatus.partialContent);
      expect(response.headers.value(HttpHeaders.acceptRangesHeader), 'bytes');
      expect(
        response.headers.value(HttpHeaders.contentRangeHeader),
        'bytes 0-1023/${entry.size}',
      );
      expect(bytes, hasLength(1024));
    });

    matrixTest('a range from the middle is the right bytes', () async {
      // A seek, in other words. The bytes are compared against a direct SMB
      // read of the same window, so an off-by-one in the proxy's offset
      // arithmetic shows up as a mismatch rather than as a video that plays
      // but stutters.
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final streaming = await session(db);
      final entry = await entryFor('.', 'pattern-1MiB.bin');

      final target = expectOk(
        await streaming.publish(
          serverId: 'matrix',
          share: 'public',
          entry: entry,
          path: path('pattern-1MiB.bin'),
          repository: smb,
          poolKey: 'matrix/public',
          text: text,
        ),
      );

      const start = 500 * 1024;
      const end = start + 4095;
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(target.url);
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
      final response = await request.close();
      final served = await response.fold<List<int>>(
        [],
        (all, chunk) => all..addAll(chunk),
      );

      final local = File('${root.path}/whole.bin');
      expectOk(await smb.download(path('pattern-1MiB.bin'), local.path));
      final expected = local.readAsBytesSync().sublist(start, end + 1);

      expect(served, expected);
    });

    matrixTest('an open-ended range runs to the end of the file', () async {
      // `bytes=N-` with no end, which is what a player sends when it resumes.
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final streaming = await session(db);
      final entry = await entryFor('media', 'faststart.mp4');

      final target = expectOk(
        await streaming.publish(
          serverId: 'matrix',
          share: 'public',
          entry: entry,
          path: path('media/faststart.mp4'),
          repository: smb,
          poolKey: 'matrix/public',
          text: text,
        ),
      );

      final offset = entry.size - 2048;
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(target.url);
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      final response = await request.close();
      final bytes = await response.fold<List<int>>(
        [],
        (all, chunk) => all..addAll(chunk),
      );

      expect(bytes, hasLength(2048));
      expect(
        response.headers.value(HttpHeaders.contentRangeHeader),
        'bytes $offset-${entry.size - 1}/${entry.size}',
      );
    });

    matrixTest('a token is good for its own file and nothing else', () async {
      // Section 4.4.1: the URL is unguessable and scoped. Two files published
      // in one session must not be reachable through each other's token.
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final streaming = await session(db);

      final first = expectOk(
        await streaming.publish(
          serverId: 'matrix',
          share: 'public',
          entry: await entryFor('media', 'faststart.mp4'),
          path: path('media/faststart.mp4'),
          repository: smb,
          poolKey: 'matrix/public',
          text: text,
        ),
      );
      final second = expectOk(
        await streaming.publish(
          serverId: 'matrix',
          share: 'public',
          entry: await entryFor('media', 'moov-at-end.mp4'),
          path: path('media/moov-at-end.mp4'),
          repository: smb,
          poolKey: 'matrix/public',
          text: text,
        ),
      );

      expect(first.url.path, isNot(second.url.path));

      // The URL is `/<session token>/<resource id>/<filename>`. The filename
      // is cosmetic -- players sniff the extension from it -- so tampering
      // there is deliberately harmless. The *id* is the scope, so a request
      // for an id this session never issued must be refused outright rather
      // than fall back to any published file.
      final segments = [...first.url.pathSegments]..[1] = 'notanid';
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(
        first.url.replace(pathSegments: segments),
      );
      final response = await request.close();
      await response.drain<void>();

      expect(response.statusCode, HttpStatus.notFound);
    });
  });

  group('sidecar subtitles, from a real listing', () {
    matrixTest('finds every sidecar next to the file', () async {
      // The dataset has `with-subs.srt`, `.eng.srt` and `.it.srt`. All three
      // belong to `with-subs.mkv`, and a player should be offered all three.
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final streaming = await session(db);
      final siblings = expectOk(await smb.listDirectory(path('media')));

      final target = expectOk(
        await streaming.publish(
          serverId: 'matrix',
          share: 'public',
          entry: await entryFor('media', 'with-subs.mkv'),
          path: path('media/with-subs.mkv'),
          repository: smb,
          poolKey: 'matrix/public',
          text: text,
          siblings: siblings,
        ),
      );

      expect(
        target.subtitles.map((s) => s.name),
        containsAll(['with-subs.srt', 'with-subs.eng.srt', 'with-subs.it.srt']),
      );
    });

    matrixTest('a published sidecar is served whole, and parses', () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final streaming = await session(db);
      final siblings = expectOk(await smb.listDirectory(path('media')));

      final target = expectOk(
        await streaming.publish(
          serverId: 'matrix',
          share: 'public',
          entry: await entryFor('media', 'with-subs.mkv'),
          path: path('media/with-subs.mkv'),
          repository: smb,
          poolKey: 'matrix/public',
          text: text,
          siblings: siblings,
        ),
      );

      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(target.primarySubtitle!.url);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();

      expect(response.statusCode, HttpStatus.ok);
      // An SRT a player will accept starts with a cue number and a timing
      // line. Serving the video's bytes under the subtitle's token would
      // satisfy a status check and fail this.
      expect(body.trimLeft(), startsWith('1'));
      expect(body, contains('-->'));
    });

    matrixTest('a file with no sidecars reports none', () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final streaming = await session(db);
      final siblings = expectOk(await smb.listDirectory(path('media')));

      final target = expectOk(
        await streaming.publish(
          serverId: 'matrix',
          share: 'public',
          entry: await entryFor('media', '4k-hevc.mp4'),
          path: path('media/4k-hevc.mp4'),
          repository: smb,
          poolKey: 'matrix/public',
          text: text,
          siblings: siblings,
        ),
      );

      expect(target.subtitles, isEmpty);
    });
  });

  group('the cache, over real SMB', () {
    matrixTest('a fetched file is byte-identical to the share', () async {
      // The cache's whole promise. A truncated or re-encoded copy would open
      // in a viewer and look almost right, which is the failure mode worth a
      // real comparison.
      final opener = _RecordingOpener();
      final open = OpenLocalFile(cache: cache, opener: opener);
      final entry = await entryFor('images', 'photo.jpg');

      final result = expectOk(
        await open(
          entry: entry,
          path: path('images/photo.jpg'),
          repository: smb,
          poolKey: 'matrix/public',
        ),
      );

      final direct = File('${root.path}/direct.jpg');
      expectOk(await smb.download(path('images/photo.jpg'), direct.path));

      expect(result.file, isNotNull);
      expect(result.file!.readAsBytesSync(), direct.readAsBytesSync());
      expect(opener.opened, hasLength(1));
    });

    matrixTest('a second open is a hit, and does not refetch', () async {
      final opener = _RecordingOpener();
      final open = OpenLocalFile(cache: cache, opener: opener);
      final counting = _CountingRepository(smb);
      final entry = await entryFor('images', 'photo.jpg');

      for (var i = 0; i < 2; i++) {
        expectOk(
          await open(
            entry: entry,
            path: path('images/photo.jpg'),
            repository: counting,
            poolKey: 'matrix/public',
          ),
        );
      }

      expect(opener.opened, hasLength(2));
      expect(counting.downloads, 1);
    });

    matrixTest('nothing is left half-written', () async {
      final open = OpenLocalFile(cache: cache, opener: _RecordingOpener());
      expectOk(
        await open(
          entry: await entryFor('images', 'photo-exif-thumb.jpg'),
          path: path('images/photo-exif-thumb.jpg'),
          repository: smb,
          poolKey: 'matrix/public',
        ),
      );

      final left = Directory('${root.path}/cache')
          .listSync()
          .map((e) => e.path);
      expect(left, isNotEmpty);
      expect(left, everyElement(isNot(endsWith('.part'))));
    });
  });

  group('the gallery, over a real listing', () {
    matrixTest('holds the images and skips everything else', () async {
      final listing = expectOk(await smb.listDirectory(path('images')));
      final selected = await entryFor('images', 'photo.jpg');

      final gallery = ImageGallery.fromListing(
        entries: listing,
        selected: selected,
        folder: path('images'),
        repository: smb,
        cache: cache,
        poolKey: 'matrix/public',
      );

      expect(gallery, isNotNull);
      expect(gallery!.length, 2);
      expect(
        gallery.images.map((i) => i.name),
        containsAll(['photo.jpg', 'photo-exif-thumb.jpg']),
      );
    });

    matrixTest('fetches a real image, and prefetches its neighbour', () async {
      final listing = expectOk(await smb.listDirectory(path('images')));
      final counting = _CountingRepository(smb);
      final gallery = ImageGallery.fromListing(
        entries: listing,
        selected: await entryFor('images', 'photo.jpg'),
        folder: path('images'),
        repository: counting,
        cache: cache,
        poolKey: 'matrix/public',
      )!;

      final file = File(expectOk(await gallery.fileFor(gallery.initialIndex)));
      // `prefetchAround` is deliberately fire-and-forget -- a swipe must not
      // wait on a neighbour -- so the test waits for its effect instead of
      // for the call.
      gallery.prefetchAround(gallery.initialIndex);
      for (var i = 0; i < 100 && counting.downloads < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(0));
      expect(counting.downloads, 2);
    });
  });
}

/// Records what was opened, without touching a platform channel.
class _RecordingOpener implements LocalFileOpener {
  final opened = <String>[];

  @override
  Future<bool> open(String path, String mimeType) async {
    opened.add(path);
    return true;
  }

  @override
  Future<bool> share(String path, String mimeType) async => true;
}

/// Counts downloads, so a cache hit can be told from a refetch.
class _CountingRepository implements SmbRepository {
  new(this._inner);

  final SmbRepository _inner;

  /// How many downloads reached the real server.
  int downloads = 0;

  @override
  Future<Result<int>> download(
    SmbPath remote,
    String localPath, {
    ProgressCallback? onProgress,
    CancelToken? cancel,
  }) {
    downloads++;
    return _inner.download(
      remote,
      localPath,
      onProgress: onProgress,
      cancel: cancel,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not needed here');
}

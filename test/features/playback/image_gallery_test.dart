// Section 4.4.3's built-in viewer: "swipe through the images in the current
// folder, pinch-zoom, prefetch neighbours, honour EXIF orientation". This
// covers the model: which images, in what order, and the prefetch -- the
// widget covers zoom and orientation.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/image_gallery.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Counts how many times each path was fetched.
class CountingRepository extends FakeSmbRepository {
  final fetches = <String>[];

  @override
  Future<Result<int>> download(
    SmbPath remote,
    String localPath, {
    ProgressCallback? onProgress,
    CancelToken? cancel,
  }) {
    fetches.add(remote.libraryPath);
    return super.download(
      remote,
      localPath,
      onProgress: onProgress,
      cancel: cancel,
    );
  }
}

void main() {
  late Directory root;
  late MediaCache cache;
  late CountingRepository smb;

  setUp(() {
    root = Directory.systemTemp.createTempSync('gallery');
    cache = MediaCache(directory: Directory('${root.path}/cache'));
    smb = CountingRepository()..addNode('photos', FakeNode.directory());
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  SmbEntry file(String name, {int size = 64}) => SmbEntry(
    name: name,
    type: SmbEntryType.file,
    size: size,
    modified: DateTime.utc(2026, 3, 4),
  );

  SmbEntry folder(String name) => SmbEntry(
    name: name,
    type: SmbEntryType.directory,
    size: 0,
    modified: DateTime.utc(2026, 3, 4),
  );

  /// Seeds the fake with every image the listing mentions.
  ///
  /// Names SMB cannot express are skipped: the fake parses the path it is
  /// given, so seeding `a:b.jpg` would throw before the test under it ran.
  void seed(Iterable<SmbEntry> entries) {
    for (final entry in entries) {
      if (entry.type != SmbEntryType.file) continue;
      if (SmbPath.firstForbiddenCharacter(entry.name) != null) continue;
      smb.addNode('photos/${entry.name}', FakeNode.pattern(entry.size));
    }
  }

  ImageGallery? build(
    List<SmbEntry> entries,
    SmbEntry selected, {
    String folderPath = 'photos',
  }) {
    seed(entries);
    return ImageGallery.fromListing(
      entries: entries,
      selected: selected,
      folder: SmbPath.parseOrThrow(folderPath),
      repository: smb,
      cache: cache,
      poolKey: 'host/media',
    );
  }

  group('which images', () {
    test('keeps only images, in the listing order', () {
      final entries = [
        folder('raw'),
        file('b.jpg'),
        file('notes.txt'),
        file('a.png'),
        file('clip.mp4'),
      ];

      final gallery = build(entries, entries[1])!;

      // The browser's order, not a fresh sort: swiping should match what the
      // user just looked at.
      expect(gallery.images.map((i) => i.name), ['b.jpg', 'a.png']);
    });

    test('opens on the image that was tapped', () {
      final entries = [file('a.jpg'), file('b.jpg'), file('c.jpg')];

      expect(build(entries, entries[2])!.initialIndex, 2);
    });

    test('is null when the folder holds no images', () {
      final entries = [file('notes.txt'), file('clip.mp4')];

      expect(build(entries, entries.first), isNull);
    });

    test('is null when the selected file is not an image', () {
      final entries = [file('a.jpg'), file('notes.txt')];

      expect(build(entries, entries[1]), isNull);
    });

    test('a single image is a valid gallery', () {
      final entries = [file('only.jpg')];

      final gallery = build(entries, entries.first)!;

      expect(gallery.length, 1);
      expect(gallery.initialIndex, 0);
    });

    test('recognises every image extension the MIME map knows', () {
      final entries = [
        file('a.jpg'),
        file('b.jpeg'),
        file('c.png'),
        file('d.gif'),
        file('e.webp'),
        file('f.heic'),
      ];

      expect(build(entries, entries.first)!.length, 6);
    });

    test('skips a name that cannot be a path', () {
      // A share on a Linux filesystem can hold `a:b.jpg`, which MS-FSCC
      // forbids. Listing it is right; opening it cannot work, so it is not
      // offered in the gallery.
      final entries = [file('ok.jpg'), file('a:b.jpg')];

      expect(build(entries, entries.first)!.length, 1);
    });
  });

  group('fetching', () {
    test('returns a local path with the bytes in it', () async {
      final entries = [file('a.jpg', size: 128)];
      final gallery = build(entries, entries.first)!;

      final result = await gallery.fileFor(0);

      final path = switch (result) {
        Ok(:final value) => value,
        Err(:final failure) => fail('expected Ok: ${failure.message}'),
      };
      expect(File(path).lengthSync(), 128);
    });

    test('a second request is served from the cache', () async {
      final entries = [file('a.jpg')];
      final gallery = build(entries, entries.first)!;

      await gallery.fileFor(0);
      await gallery.fileFor(0);

      expect(smb.fetches, ['photos/a.jpg']);
    });

    test('two concurrent requests share one fetch', () async {
      // What makes prefetching safe: swiping onto an image already being
      // prefetched must wait for that fetch, not start a second one.
      final entries = [file('a.jpg')];
      final gallery = build(entries, entries.first)!;

      await Future.wait([gallery.fileFor(0), gallery.fileFor(0)]);

      expect(smb.fetches, ['photos/a.jpg']);
    });

    test('an index outside the gallery fails rather than throws', () async {
      final entries = [file('a.jpg')];
      final gallery = build(entries, entries.first)!;

      expect(await gallery.fileFor(5), isA<Err<String>>());
      expect(await gallery.fileFor(-1), isA<Err<String>>());
    });

    test('a missing file fails and leaves no .part behind', () async {
      final entries = [file('gone.jpg')];
      final gallery = ImageGallery.fromListing(
        entries: entries,
        selected: entries.first,
        folder: SmbPath.parseOrThrow('photos'),
        repository: smb,
        cache: cache,
        poolKey: 'host/media',
      )!;

      expect(await gallery.fileFor(0), isA<Err<String>>());
      final leftovers = cache.directory.existsSync()
          ? cache.directory.listSync()
          : const <FileSystemEntity>[];
      expect(leftovers, isEmpty);
    });

    test('a failed fetch can be retried', () async {
      // The in-flight map must not keep a failure for ever: a photo that
      // failed once because the Wi-Fi dropped has to be swipeable again, and
      // a second call must actually reach the server rather than return the
      // first failure from a stale entry.
      final entries = [file('flaky.jpg')];
      final gallery = ImageGallery.fromListing(
        entries: entries,
        selected: entries.first,
        folder: SmbPath.parseOrThrow('photos'),
        repository: smb,
        cache: cache,
        poolKey: 'host/media',
      )!;

      expect(await gallery.fileFor(0), isA<Err<String>>());
      smb.addNode('photos/flaky.jpg', FakeNode.pattern(64));

      expect(await gallery.fileFor(0), isA<Ok<String>>());
      expect(smb.fetches, hasLength(2));
    });
  });

  group('prefetching', () {
    /// Lets the un-awaited prefetches finish.
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 50));

    test('fetches one neighbour either side', () async {
      final entries = [
        file('a.jpg'),
        file('b.jpg'),
        file('c.jpg'),
        file('d.jpg'),
      ];
      build(entries, entries[1])!.prefetchAround(1);
      await settle();

      expect(smb.fetches.toSet(), {'photos/a.jpg', 'photos/c.jpg'});
    });

    test('does not run off either end', () async {
      final entries = [file('a.jpg'), file('b.jpg')];
      build(entries, entries.first)!.prefetchAround(0);
      await settle();

      expect(smb.fetches, ['photos/b.jpg']);
    });

    test('a failing neighbour does not throw', () async {
      // A prefetch that fails must not hold up or break the image the user is
      // actually looking at.
      final entries = [file('a.jpg'), file('b.jpg'), file('missing.jpg')];
      seed([entries[0], entries[1]]);
      final gallery = ImageGallery.fromListing(
        entries: entries,
        selected: entries[1],
        folder: SmbPath.parseOrThrow('photos'),
        repository: smb,
        cache: cache,
        poolKey: 'host/media',
      )!..prefetchAround(1);
      await settle();

      final current = await gallery.fileFor(1);
      expect(current, isA<Ok<String>>());
    });

    test('a prefetched image is not fetched again when swiped to', () async {
      final entries = [file('a.jpg'), file('b.jpg')];
      final gallery = build(entries, entries.first)!..prefetchAround(0);
      await settle();
      await gallery.fileFor(1);

      expect(smb.fetches, ['photos/b.jpg']);
    });

    test('the radius is one, deliberately', () {
      // Two would make a fast swipe through a 500-photo folder queue five
      // fetches per gesture against a NAS that serves them one at a time.
      expect(ImageGallery.prefetchRadius, 1);
    });
  });
}

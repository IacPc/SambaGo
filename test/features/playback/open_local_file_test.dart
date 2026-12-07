// Section 4.4.3: "Gallery apps generally don't accept http URLs. Download to
// the cache (cancellable progress, near-instant for small files), then open."
//
// What these pin down: that a second open of the same file does not fetch it
// again, that a changed file on the server does, that a cancelled fetch leaves
// nothing behind, and that "no app can open this" still hands back the bytes
// so the built-in viewer and the share action have something to work with.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/features/playback/application/open_local_file.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';

/// An opener that records what it was asked to open.
class RecordingOpener implements LocalFileOpener {
  final opened = <(String, String)>[];
  final shared = <(String, String)>[];
  bool handled = true;

  @override
  Future<bool> open(String path, String mimeType) async {
    opened.add((path, mimeType));
    return handled;
  }

  @override
  Future<bool> share(String path, String mimeType) async {
    shared.add((path, mimeType));
    return true;
  }
}

void main() {
  late Directory root;
  late MediaCache cache;
  late RecordingOpener opener;
  late OpenLocalFile open;
  late FakeSmbRepository smb;

  setUp(() {
    root = Directory.systemTemp.createTempSync('open_local');
    cache = MediaCache(directory: Directory('${root.path}/cache'));
    opener = RecordingOpener();
    open = OpenLocalFile(cache: cache, opener: opener);
    smb = FakeSmbRepository()
      ..addNode('photos', FakeNode.directory())
      ..addNode('photos/holiday.jpg', FakeNode.pattern(2048))
      ..addNode('photos/report.pdf', FakeNode.pattern(512));
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  SmbEntry entry(String name, {int size = 2048, DateTime? modified}) =>
      SmbEntry(
        name: name,
        type: SmbEntryType.file,
        size: size,
        modified: modified ?? DateTime.utc(2026, 3, 4),
      );

  Future<Result<OpenResult>> run({
    String name = 'holiday.jpg',
    String path = 'photos/holiday.jpg',
    int size = 2048,
    DateTime? modified,
    void Function(int, int)? onProgress,
    CancelToken? cancel,
  }) => open(
    entry: entry(name, size: size, modified: modified),
    path: SmbPath.parseOrThrow(path),
    repository: smb,
    poolKey: 'host/media',
    onProgress: onProgress,
    cancel: cancel,
  );

  OpenResult ok(Result<OpenResult> result) => switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => fail('expected Ok, got ${failure.message}'),
  };

  group('fetching', () {
    test('downloads the file and opens it', () async {
      final result = ok(await run());

      expect(result.outcome, OpenOutcome.opened);
      expect(result.file!.existsSync(), isTrue);
      expect(result.file!.lengthSync(), 2048);
      expect(opener.opened, hasLength(1));
    });

    test('gives the opener an explicit MIME type', () async {
      await run();

      expect(opener.opened.single.$2, 'image/jpeg');
    });

    test('a PDF gets its own type, not a wildcard', () async {
      await run(name: 'report.pdf', path: 'photos/report.pdf', size: 512);

      expect(opener.opened.single.$2, 'application/pdf');
    });

    test('reports progress, so it can be shown and cancelled', () async {
      final seen = <int>[];
      await run(onProgress: (done, total) => seen.add(done));

      expect(seen, isNotEmpty);
      expect(seen.last, 2048);
      // Monotonic: a bar that goes backwards is worse than no bar.
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
      }
    });

    test('leaves no .part file behind', () async {
      await run();

      final leftovers = cache.directory.listSync().where(
        (e) => e.path.endsWith('.part'),
      );
      expect(leftovers, isEmpty);
    });

    test('creates the cache directory when it is not there', () async {
      expect(cache.directory.existsSync(), isFalse);

      await run();

      expect(cache.directory.existsSync(), isTrue);
    });
  });

  group('the cache', () {
    test('a second open does not fetch again', () async {
      final first = ok(await run());
      final before = first.file!.lengthSync();
      // Changing the server's bytes proves the second call read the cache: if
      // it fetched, it would see the new content.
      smb.addNode('photos/holiday.jpg', FakeNode.file(bytes: Uint8List(2048)));

      final second = ok(await run());

      expect(second.file!.path, first.file!.path);
      expect(second.file!.lengthSync(), before);
      expect(
        second.file!.readAsBytesSync(),
        equals(first.file!.readAsBytesSync()),
      );
    });

    test('a cache hit still reports complete progress', () async {
      await run();
      final seen = <int>[];

      await run(onProgress: (done, total) => seen.add(done));

      // Not an empty bar for a file we already have.
      expect(seen, [2048]);
    });

    test('a file changed on the server is a miss, not a stale hit', () async {
      await run();

      final second = ok(await run(modified: DateTime.utc(2026, 6, 2)));

      // A new key, so a new file: the user sees the edited image.
      expect(cache.directory.listSync(), hasLength(2));
      expect(second.outcome, OpenOutcome.opened);
    });

    test('a file resized on the server is a miss', () async {
      await run();
      smb.addNode('photos/holiday.jpg', FakeNode.pattern(4096));

      await run(size: 4096);

      expect(cache.directory.listSync(), hasLength(2));
    });
  });

  group('when no app can open it', () {
    test('the bytes still come back', () async {
      // Section 4.4.3 answers this with the built-in viewer or a share
      // action, both of which need the file rather than a second fetch.
      opener.handled = false;

      final result = ok(await run());

      expect(result.outcome, OpenOutcome.noApp);
      expect(result.file!.existsSync(), isTrue);
    });

    test('the file can then be shared', () async {
      opener.handled = false;
      final result = ok(await run());

      final shared = await open.shareCached(result.file!, 'holiday.jpg');

      expect(shared, isTrue);
      expect(opener.shared.single.$2, 'image/jpeg');
    });
  });

  group('failure', () {
    test('a cancelled fetch reports cancellation and leaves nothing', () async {
      final cancel = CancelToken()..cancel();

      final result = ok(await run(cancel: cancel));

      expect(result.outcome, OpenOutcome.cancelled);
      expect(result.file, isNull);
      expect(opener.opened, isEmpty);
      final leftovers = cache.directory.existsSync()
          ? cache.directory.listSync()
          : const <FileSystemEntity>[];
      expect(leftovers, isEmpty);
    });

    test('a missing remote file is an error, not an empty open', () async {
      final result = await run(name: 'gone.jpg', path: 'photos/gone.jpg');

      expect(result, isA<Err<OpenResult>>());
      expect(opener.opened, isEmpty);
    });

    test('a failed fetch leaves no .part behind', () async {
      await run(name: 'gone.jpg', path: 'photos/gone.jpg');

      final leftovers = cache.directory.existsSync()
          ? cache.directory.listSync()
          : const <FileSystemEntity>[];
      expect(leftovers, isEmpty);
    });
  });
}

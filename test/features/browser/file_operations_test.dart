// Section 4.2's mutations, and the cache invalidation they are required to
// do. The invalidation is the interesting half: without it the browser keeps
// showing a file the user has just deleted, and nothing else notices.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/file_operations.dart';
import 'package:samba_go/features/browser/data/listing_cache.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';

void main() {
  const poolKey = 'nas.local:445/media';
  late FakeSmbRepository smb;
  late ListingCache cache;
  late FileOperations operations;

  const location = BrowseLocation(profileId: 's1', share: 'media');
  final inFilms = BrowseLocation(
    profileId: 's1',
    share: 'media',
    path: SmbPath.parseOrThrow('films'),
  );

  setUp(() {
    smb = FakeSmbRepository();
    cache = ListingCache();
    operations = FileOperations(session: smb, cache: cache, poolKey: poolKey);
  });

  ListingKey keyFor(String path) => ListingKey(poolKey: poolKey, path: path);

  /// Puts something in the cache for [path], so a test can see it go.
  void prime(String path) => cache.put(keyFor(path), [
    SmbEntry(
      name: 'stale.txt',
      type: SmbEntryType.file,
      size: 1,
      modified: DateTime.utc(2026),
    ),
  ]);

  SmbEntry entry(String name, {bool directory = false}) => SmbEntry(
    name: name,
    type: directory ? SmbEntryType.directory : SmbEntryType.file,
    size: 10,
    modified: DateTime.utc(2026),
  );

  Failure failureOf(Result<Object?> result) => (result as Err<Object?>).failure;

  group('creating a folder', () {
    test('creates it and reports where', () async {
      final result = await operations.createFolder(location, 'New folder');

      expect(result, isA<Ok<SmbPath>>());
      expect((result as Ok<SmbPath>).value.libraryPath, 'New folder');
      expect(
        await smb.exists(SmbPath.parseOrThrow('New folder')),
        isA<Ok<bool>>().having((r) => r.value, 'exists', isTrue),
      );
    });

    test(
      'trims the name, so a stray space does not become part of it',
      () async {
        final result = await operations.createFolder(location, '  Holidays  ');

        expect((result as Ok<SmbPath>).value.name, 'Holidays');
      },
    );

    test(
      'creates inside the directory being browsed, not at the root',
      () async {
        smb.addNode('films', FakeNode.directory());

        final result = await operations.createFolder(inFilms, '2026');

        expect((result as Ok<SmbPath>).value.libraryPath, 'films/2026');
      },
    );

    test('refuses a name with a character SMB cannot express', () async {
      final result = await operations.createFolder(location, 'a:b');

      expect(failureOf(result), isA<InvalidPathFailure>());
      // Checked locally, so nothing was sent.
      expect(
        await smb.exists(SmbPath.parseOrThrow('films')),
        isA<Ok<bool>>().having((r) => r.value, 'exists', isFalse),
      );
    });

    test('refuses an empty name', () async {
      expect(
        failureOf(await operations.createFolder(location, '   ')),
        isA<InvalidPathFailure>(),
      );
    });

    test(
      'reports a name already taken as that, not as the server does',
      () async {
        smb.addNode('Taken', FakeNode.directory());

        final result = await operations.createFolder(location, 'Taken');

        // Samba answers a mkdir onto an existing name with access denied, which
        // reads to a user as a permissions problem they cannot fix.
        expect(
          failureOf(result),
          isA<SmbFailure>().having(
            (f) => f.kind,
            'kind',
            SmbFailureKind.alreadyExists,
          ),
        );
      },
    );

    test('invalidates the listing it changed', () async {
      prime('');
      await operations.createFolder(location, 'New folder');

      expect(cache.get(keyFor('')), isNull);
    });

    test('leaves a failure with the cache untouched', () async {
      prime('');
      await operations.createFolder(location, 'a?b');

      // Nothing changed on the server, so re-fetching would be wasted work.
      expect(cache.get(keyFor('')), isNotNull);
    });
  });

  group('renaming', () {
    setUp(() {
      smb.addNode('clip.mp4', FakeNode.text('bytes'));
    });

    test('renames and reports the new path', () async {
      final result = await operations.rename(
        location,
        entry('clip.mp4'),
        'holiday.mp4',
      );

      expect((result as Ok<SmbPath>).value.libraryPath, 'holiday.mp4');
      expect(
        await smb.exists(SmbPath.parseOrThrow('holiday.mp4')),
        isA<Ok<bool>>().having((r) => r.value, 'exists', isTrue),
      );
    });

    test('renaming to the same name does nothing and succeeds', () async {
      final result = await operations.rename(
        location,
        entry('clip.mp4'),
        'clip.mp4',
      );

      expect(result, isA<Ok<SmbPath>>());
    });

    test('refuses a name already taken', () async {
      smb.addNode('taken.mp4', FakeNode.text('other'));

      final result = await operations.rename(
        location,
        entry('clip.mp4'),
        'taken.mp4',
      );

      expect(
        failureOf(result),
        isA<SmbFailure>().having(
          (f) => f.kind,
          'kind',
          SmbFailureKind.alreadyExists,
        ),
      );
      // And the original is untouched, which is what makes the refusal safe.
      expect(
        await smb.exists(SmbPath.parseOrThrow('clip.mp4')),
        isA<Ok<bool>>().having((r) => r.value, 'exists', isTrue),
      );
    });

    test('refuses a path separator in the new name', () async {
      final result = await operations.rename(
        location,
        entry('clip.mp4'),
        'films/clip.mp4',
      );

      expect(failureOf(result), isA<InvalidPathFailure>());
    });

    test('invalidates the entry and its parent', () async {
      // A renamed *folder* has its own cached listing, which is now under a
      // name that no longer exists.
      smb.addNode('films', FakeNode.directory());
      prime('');
      prime('films');

      await operations.rename(location, entry('films', directory: true), 'f2');

      expect(cache.get(keyFor('films')), isNull);
      expect(cache.get(keyFor('')), isNull);
    });
  });

  group('deleting', () {
    setUp(() {
      smb
        ..addNode('a.txt', FakeNode.text('a'))
        ..addNode('b.txt', FakeNode.text('b'));
    });

    test('deletes one entry', () async {
      final report = await operations.delete(location, [entry('a.txt')]);

      expect(report.isComplete, isTrue);
      expect(report.deleted, ['a.txt']);
      expect(
        await smb.exists(SmbPath.parseOrThrow('a.txt')),
        isA<Ok<bool>>().having((r) => r.value, 'exists', isFalse),
      );
    });

    test('deletes a batch', () async {
      final report = await operations.delete(location, [
        entry('a.txt'),
        entry('b.txt'),
      ]);

      expect(report.deleted, ['a.txt', 'b.txt']);
      expect(report.attempted, 2);
    });

    test('carries on past a failure and reports which failed', () async {
      // The case a first-failure-wins implementation gets wrong: the user is
      // told nothing about the two files that *were* deleted.
      final report = await operations.delete(location, [
        entry('a.txt'),
        entry('missing.txt'),
        entry('b.txt'),
      ]);

      expect(report.deleted, ['a.txt', 'b.txt']);
      expect(report.failures.keys, ['missing.txt']);
      expect(report.isComplete, isFalse);
      expect(report.attempted, 3);
    });

    test('deletes a folder with its contents', () async {
      smb
        ..addNode('films', FakeNode.directory())
        ..addNode('films/inside.txt', FakeNode.text('x'));

      final report = await operations.delete(location, [
        entry('films', directory: true),
      ]);

      expect(report.isComplete, isTrue);
      expect(
        await smb.exists(SmbPath.parseOrThrow('films/inside.txt')),
        isA<Ok<bool>>().having((r) => r.value, 'exists', isFalse),
      );
    });

    test('invalidates the parent once, and each entry', () async {
      prime('');
      prime('a.txt');

      await operations.delete(location, [entry('a.txt')]);

      expect(cache.get(keyFor('')), isNull);
      expect(cache.get(keyFor('a.txt')), isNull);
    });

    test('invalidates the parent even when every delete failed', () async {
      prime('');

      final report = await operations.delete(location, [entry('gone.txt')]);

      expect(report.isComplete, isFalse);
      // The listing is refetched anyway: a delete that failed with "not
      // found" means the cached listing was already wrong.
      expect(cache.get(keyFor('')), isNull);
    });

    test('an unusable name is reported rather than thrown', () async {
      final report = await operations.delete(location, [entry('bad:name')]);

      expect(report.failures.keys, ['bad:name']);
    });

    test('an empty batch is a complete success that does nothing', () async {
      final report = await operations.delete(location, []);

      expect(report.isComplete, isTrue);
      expect(report.attempted, 0);
    });
  });
}

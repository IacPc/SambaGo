// Publishing a finished download on Android. The rules that matter are about
// what survives a failure: section 4.3 wants a failed publish to be retryable
// without re-fetching every byte, which means the `.part` file must still be
// there afterwards.
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/android_destinations.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/platform/downloads_publisher.dart';

/// A publisher whose contents and failures a test decides.
class FakePublisher implements DownloadsPublisher {
  new({this.failWith});

  /// Thrown by [publishToDownloads] when set.
  PlatformException? failWith;

  final Set<String> existing = <String>{};
  final List<String> published = <String>[];
  final List<String?> subdirectories = <String?>[];

  @override
  Future<bool> usesMediaStore() async => true;

  @override
  Future<String?> legacyDownloadsDirectory() async => null;

  @override
  Future<bool> downloadsContains(String fileName, String? subdirectory) async =>
      existing.contains(fileName);

  @override
  Future<PublishedDownload> publishToDownloads({
    required String sourcePath,
    required String fileName,
    required String mimeType,
    String? subdirectory,
  }) async {
    if (failWith case final failure?) throw failure;
    published.add(fileName);
    subdirectories.add(subdirectory);
    existing.add(fileName);
    File(sourcePath).deleteSync();
    return PublishedDownload(
      uri: 'content://media/external/downloads/1',
      displayName: fileName,
    );
  }
}

void main() {
  late Directory parts;

  setUp(() => parts = Directory.systemTemp.createTempSync('publish_test'));
  tearDown(() {
    if (parts.existsSync()) parts.deleteSync(recursive: true);
  });

  File aPartFile({String name = 'item.part', int bytes = 16}) =>
      File('${parts.path}/$name')..writeAsBytesSync(List.filled(bytes, 7));

  group('MediaStoreDestination', () {
    test('publishes and returns a URI, not a path', () async {
      final publisher = FakePublisher();
      final destination = MediaStoreDestination(publisher: publisher);
      final part = aPartFile();

      final result = await destination.publish(
        partFile: part,
        fileName: 'film.mkv',
      );

      expect(result, isA<Ok<PublishedFile>>());
      final published = (result as Ok<PublishedFile>).value;
      // `isPath: false` is what stops a caller doing `File(location)` on a
      // content URI, which is the mistake the flag exists to prevent.
      expect(published.isPath, isFalse);
      expect(published.location, startsWith('content://'));
      expect(publisher.published, ['film.mkv']);
      // Section 4.3: the part file is gone on success.
      expect(part.existsSync(), isFalse);
    });

    test('keeps the part file when publishing fails', () async {
      final destination = MediaStoreDestination(
        publisher: FakePublisher(
          failWith: PlatformException(
            code: 'error',
            message: 'Downloads would not accept the file',
          ),
        ),
      );
      final part = aPartFile();

      final result = await destination.publish(
        partFile: part,
        fileName: 'film.mkv',
      );

      expect(result, isA<Err<PublishedFile>>());
      // The whole point: a retry must not have to re-fetch the file.
      expect(part.existsSync(), isTrue);
      final failure = (result as Err<PublishedFile>).failure;
      expect(failure, isA<StorageFailure>());
      expect(failure.isRetryable, isTrue);
    });

    test('a failure says what went wrong without naming a path', () async {
      final destination = MediaStoreDestination(
        publisher: FakePublisher(
          failWith: PlatformException(
            code: 'error',
            message: 'No space left on device',
          ),
        ),
      );

      final result = await destination.publish(
        partFile: aPartFile(),
        fileName: 'film.mkv',
      );

      final failure = (result as Err<PublishedFile>).failure;
      expect(failure.technicalDetail, 'No space left on device');
      // Section 5: a diagnostics log the user can export must not carry
      // remote paths.
      expect(failure.technicalDetail, isNot(contains(parts.path)));
    });

    test('renames around a file the user already has', () async {
      final publisher = FakePublisher()..existing.addAll({'film.mkv'});
      final destination = MediaStoreDestination(publisher: publisher);

      await destination.publish(partFile: aPartFile(), fileName: 'film.mkv');

      // "Keep both" by construction: a download that silently overwrote the
      // user's file would be a data-loss bug, and MediaStore's own
      // de-duplication produces "film (1)" with the extension lost.
      expect(publisher.published, ['film (1).mkv']);
    });

    test('keeps counting past the first clash', () async {
      final publisher = FakePublisher()
        ..existing.addAll({'film.mkv', 'film (1).mkv', 'film (2).mkv'});
      final destination = MediaStoreDestination(publisher: publisher);

      expect(await destination.uniqueName('film.mkv'), 'film (3).mkv');
    });

    test('a name with no extension still gets a counter', () async {
      final publisher = FakePublisher()..existing.add('README');
      final destination = MediaStoreDestination(publisher: publisher);

      expect(await destination.uniqueName('README'), 'README (1)');
    });

    test('a dotted name keeps only its real extension', () async {
      final publisher = FakePublisher()..existing.add('film.part1.mkv');
      final destination = MediaStoreDestination(publisher: publisher);

      expect(
        await destination.uniqueName('film.part1.mkv'),
        'film.part1 (1).mkv',
      );
    });

    test('passes the subdirectory through', () async {
      final publisher = FakePublisher();
      final destination = MediaStoreDestination(
        publisher: publisher,
        subdirectory: 'SambaGo',
      );

      await destination.publish(partFile: aPartFile(), fileName: 'film.mkv');

      expect(publisher.subdirectories, ['SambaGo']);
    });
  });

  group('DirectoryDestination', () {
    test('publishes as a path, and says so', () async {
      final out = Directory('${parts.path}/out');
      final destination = DirectoryDestination(directory: out);
      final part = aPartFile();

      final result = await destination.publish(
        partFile: part,
        fileName: 'film.mkv',
      );

      final published = (result as Ok<PublishedFile>).value;
      expect(published.isPath, isTrue);
      expect(File(published.location).existsSync(), isTrue);
      expect(part.existsSync(), isFalse);
    });

    test('renames rather than overwriting what is there', () async {
      final out = Directory('${parts.path}/out')..createSync(recursive: true);
      File('${out.path}/film.mkv').writeAsStringSync('the original');
      final destination = DirectoryDestination(directory: out);

      final result = await destination.publish(
        partFile: aPartFile(),
        fileName: 'film.mkv',
      );

      expect((result as Ok<PublishedFile>).value.location, endsWith('(1).mkv'));
      expect(File('${out.path}/film.mkv').readAsStringSync(), 'the original');
    });

    test('creates the directory if it is not there yet', () async {
      final out = Directory('${parts.path}/deep/nested/out');
      final destination = DirectoryDestination(directory: out);

      final result = await destination.publish(
        partFile: aPartFile(),
        fileName: 'film.mkv',
      );

      expect(result, isA<Ok<PublishedFile>>());
      expect(out.existsSync(), isTrue);
    });
  });
}

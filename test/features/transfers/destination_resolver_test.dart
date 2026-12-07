// Which of section 4.3's four download destinations applies. The decision has
// four inputs -- platform, API level, a user setting and a SAF permission that
// can be revoked -- and getting it wrong means a finished download lands
// somewhere the user cannot see.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/application/android_destinations.dart';
import 'package:samba_go/features/transfers/application/destination_resolver.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/platform/downloads_publisher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/platform_stubs.dart';

/// A publisher whose API level and contents a test decides.
class FakePublisher implements DownloadsPublisher {
  new({this.mediaStore = true, this.legacyPath});

  bool mediaStore;
  String? legacyPath;
  final Set<String> existing = <String>{};
  final List<String> published = <String>[];

  @override
  Future<bool> usesMediaStore() async => mediaStore;

  @override
  Future<String?> legacyDownloadsDirectory() async => legacyPath;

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
    published.add(fileName);
    existing.add(fileName);
    // The real implementation deletes the source only once the row is
    // committed, so a fake that forgets would hide a leak.
    File(sourcePath).deleteSync();
    return PublishedDownload(
      uri: 'content://media/external/downloads/42',
      displayName: fileName,
    );
  }
}

/// A folder picker a test drives.
class FakePicker implements DownloadFolderPicker {
  new({this.granted = true, this.picks});

  bool granted;
  String? picks;
  int pickCalls = 0;

  @override
  Future<String?> pick() async {
    pickCalls++;
    return picks;
  }

  @override
  Future<bool> stillGranted(String treeUri) async => granted;
}

void main() {
  // The path_provider stub installs a mock channel handler, which needs the
  // binding that owns the messenger.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // `DownloadLocationSettings` goes through shared_preferences, and the
    // non-Android and no-public-Downloads paths go through path_provider.
    // Neither has a platform behind it in a test.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    stubPathProvider();
  });

  group('on Android', () {
    test('publishes through MediaStore from API 29', () async {
      final resolver = DownloadDestinationResolver(
        publisher: FakePublisher(),
        picker: FakePicker(),
        isAndroid: true,
      );

      expect(await resolver.resolve(), isA<MediaStoreDestination>());
    });

    test('uses public Downloads by path below API 29', () async {
      final legacy = Directory.systemTemp.createTempSync('legacy_downloads');
      addTearDown(() => legacy.deleteSync(recursive: true));

      final resolver = DownloadDestinationResolver(
        publisher: FakePublisher(mediaStore: false, legacyPath: legacy.path),
        picker: FakePicker(),
        isAndroid: true,
      );

      final destination = await resolver.resolve();
      // Section 4.3: API 24 to 28 write straight into public Downloads, under
      // WRITE_EXTERNAL_STORAGE with maxSdkVersion="28".
      expect(destination, isA<DirectoryDestination>());
      expect((destination as DirectoryDestination).directory.path, legacy.path);
    });

    test(
      'falls back to app storage when there is no public Downloads',
      () async {
        // An unmounted SD card. Somewhere is better than failing a transfer
        // that has already moved every byte, and the item records where.
        final resolver = DownloadDestinationResolver(
          publisher: FakePublisher(mediaStore: false),
          picker: FakePicker(),
          isAndroid: true,
        );

        expect(await resolver.resolve(), isA<DirectoryDestination>());
      },
    );

    test('uses the chosen folder once the user picks one', () async {
      final picker = FakePicker(picks: 'content://tree/primary%3AMovies');
      final resolver = DownloadDestinationResolver(
        publisher: FakePublisher(),
        picker: picker,
        isAndroid: true,
      );

      final name = await resolver.chooseFolder();

      // The leaf of the tree URI, which is what a user recognises -- not the
      // whole `content://com.android...%3A` string.
      expect(name, 'Movies');
      expect(await resolver.resolve(), isA<SafDestination>());
    });

    test('a cancelled picker changes nothing', () async {
      final picker = FakePicker();
      final resolver = DownloadDestinationResolver(
        publisher: FakePublisher(),
        picker: picker,
        isAndroid: true,
      );

      expect(await resolver.chooseFolder(), isNull);
      expect(picker.pickCalls, 1);
      expect(await resolver.resolve(), isA<MediaStoreDestination>());
    });

    test(
      'falls back to Downloads when the folder permission is revoked',
      () async {
        final picker = FakePicker(picks: 'content://tree/primary%3AMovies');
        final resolver = DownloadDestinationResolver(
          publisher: FakePublisher(),
          picker: picker,
          isAndroid: true,
        );
        await resolver.chooseFolder();

        // The user revoked it, or the card came out. Failing the transfer here
        // would throw away a completed download.
        picker.granted = false;

        expect(await resolver.resolve(), isA<MediaStoreDestination>());
        // The setting is left alone, so the settings screen can still say which
        // folder was chosen and that it is unreachable.
        expect(await resolver.settings.target(), DownloadTarget.chosenFolder);
      },
    );

    test('going back to Downloads clears the choice', () async {
      final resolver = DownloadDestinationResolver(
        publisher: FakePublisher(),
        picker: FakePicker(picks: 'content://tree/primary%3AMovies'),
        isAndroid: true,
      );
      await resolver.chooseFolder();

      await resolver.useDownloads();

      expect(await resolver.settings.target(), DownloadTarget.downloads);
      expect(await resolver.resolve(), isA<MediaStoreDestination>());
    });
  });

  group('elsewhere', () {
    test('uses a plain directory, never MediaStore', () async {
      // Section 7: the app's own Documents folder, which UIFileSharingEnabled
      // shows in the Files app.
      final resolver = DownloadDestinationResolver(
        publisher: FakePublisher(),
        picker: FakePicker(),
        isAndroid: false,
      );

      expect(await resolver.resolve(), isA<DirectoryDestination>());
    });
  });

  group('DownloadTarget', () {
    test('round-trips through its stored name', () {
      for (final target in DownloadTarget.values) {
        expect(DownloadTarget.fromWire(target.wireName), target);
      }
    });

    test('an unknown stored value falls back to Downloads', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        DownloadLocationSettings.targetKey: 'dropbox',
      });

      // A setting written by a newer build. Downloads is the safe default: it
      // needs no permission that may not have been granted.
      expect(
        await const DownloadLocationSettings().target(),
        DownloadTarget.downloads,
      );
    });
  });
}

/// Chooses where a download is published, and remembers the user's choice.
library;

import 'dart:io' show Directory, Platform;

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:samba_go/features/transfers/application/android_destinations.dart';
import 'package:samba_go/features/transfers/application/download_destination.dart';
import 'package:samba_go/platform/downloads_publisher.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The ways a finished download can be published.
enum DownloadTarget {
  /// Android's Downloads collection, through MediaStore. The default on 29+.
  downloads,

  /// A folder the user picked, reached through a persisted SAF tree URI.
  chosenFolder;

  /// The stable string stored in preferences.
  String get wireName => switch (this) {
    DownloadTarget.downloads => 'downloads',
    DownloadTarget.chosenFolder => 'chosen_folder',
  };

  /// Parses [value], or returns `null` when this build does not know it.
  static DownloadTarget? fromWire(String value) => switch (value) {
    'downloads' => DownloadTarget.downloads,
    'chosen_folder' => DownloadTarget.chosenFolder,
    _ => null,
  };
}

/// The user's download-location preference.
///
/// Stored in `shared_preferences` rather than in the database, because the
/// transfer service's isolate reads it before it has a database and because
/// it is a setting rather than app data.
final class DownloadLocationSettings {
  /// Creates the settings accessor.
  const new();

  /// The preference key for [DownloadTarget].
  static const targetKey = 'transfers.target';

  /// The preference key for the SAF tree URI.
  static const folderUriKey = 'transfers.folderUri';

  /// The preference key for the folder's display name, for the UI.
  static const folderNameKey = 'transfers.folderName';

  /// Where the user wants downloads to go.
  Future<DownloadTarget> target() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(targetKey);
    return (stored == null ? null : DownloadTarget.fromWire(stored)) ??
        DownloadTarget.downloads;
  }

  /// The chosen folder's tree URI, or `null` when none was chosen.
  Future<String?> folderUri() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(folderUriKey);
  }

  /// A short name for the chosen folder, for the settings screen.
  Future<String?> folderName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(folderNameKey);
  }

  /// Records that downloads go to Downloads.
  Future<void> useDownloads() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(targetKey, DownloadTarget.downloads.wireName);
  }

  /// Records the folder at [treeUri], shown to the user as [displayName].
  Future<void> useFolder({
    required String treeUri,
    required String displayName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(targetKey, DownloadTarget.chosenFolder.wireName);
    await prefs.setString(folderUriKey, treeUri);
    await prefs.setString(folderNameKey, displayName);
  }
}

/// Builds the [DownloadDestination] a transfer should publish through.
///
/// Section 4.3 gives four answers -- MediaStore, a SAF folder, legacy public
/// Downloads, and the iOS Documents directory -- and which applies depends on
/// the platform, the API level and a user choice that can change between one
/// transfer and the next. That decision lives here so neither the queue nor
/// the worker has to make it. See
/// docs/decisions/0012-publishing-downloads.md.
final class DownloadDestinationResolver {
  /// Creates a resolver.
  new({
    DownloadsPublisher? publisher,
    this.settings = const DownloadLocationSettings(),
    DownloadFolderPicker? picker,
    bool? isAndroid,
  }) : _publisher = publisher ?? PigeonDownloadsPublisher(),
       _picker = picker ?? SafFolderPicker(),
       // Read once here rather than per resolve. `Platform.isAndroid` cannot
       // be a parameter default because it is not a constant, and a test
       // needs to be able to take either branch on a Linux host.
       isAndroid = isAndroid ?? Platform.isAndroid;

  final DownloadsPublisher _publisher;
  final DownloadFolderPicker _picker;

  /// Where the user's download-location choice is read and written.
  final DownloadLocationSettings settings;

  /// Whether this is the Android path. Injected so a test can take either.
  final bool isAndroid;

  static final _log = Logger('transfers.destination.resolver');

  /// The destination to publish the next finished download through.
  ///
  /// Resolved per transfer rather than cached: the user can change the
  /// setting, and a persisted SAF permission can be revoked, while a download
  /// is still running.
  Future<DownloadDestination> resolve() async {
    if (!isAndroid) {
      // Section 4.3 and section 7: the app's own Documents directory, which
      // `UIFileSharingEnabled` shows in the Files app.
      return DirectoryDestination(
        directory: await getApplicationDocumentsDirectory(),
      );
    }

    if (await settings.target() == DownloadTarget.chosenFolder) {
      final uri = await settings.folderUri();
      if (uri != null && await _picker.stillGranted(uri)) {
        return SafDestination(treeUri: uri);
      }
      // The folder is gone or the permission was revoked. Falling back beats
      // failing a transfer that has already moved every byte; the setting is
      // left alone so the UI can still show what was chosen and say it is
      // unreachable.
      _log.warning('the chosen download folder is no longer writable');
    }

    if (await _publisher.usesMediaStore()) {
      return MediaStoreDestination(publisher: _publisher);
    }

    // API 24 to 28: public Downloads by path, under WRITE_EXTERNAL_STORAGE
    // with maxSdkVersion="28".
    final legacy = await _publisher.legacyDownloadsDirectory();
    if (legacy != null) {
      return DirectoryDestination(directory: Directory(legacy));
    }

    // External storage is not mounted. App-private storage is not where the
    // user asked for the file, but it is somewhere, and the completed item
    // records where.
    _log.warning('no public Downloads directory; using app storage');
    final support = await getApplicationSupportDirectory();
    return DirectoryDestination(
      directory: Directory(p.join(support.path, 'Downloads')),
    );
  }

  /// Asks the user for a download folder and remembers it.
  ///
  /// Returns the folder's display name when one was chosen.
  Future<String?> chooseFolder() async {
    final uri = await _picker.pick();
    if (uri == null) return null;
    final name = _folderNameOf(uri);
    await settings.useFolder(treeUri: uri, displayName: name);
    return name;
  }

  /// Returns downloads to the Downloads collection.
  Future<void> useDownloads() => settings.useDownloads();

  /// The last segment of a SAF tree URI, which is what a user recognises.
  ///
  /// A tree URI looks like
  /// `content://com.android.externalstorage.documents/tree/primary%3AMovies`,
  /// so the readable part is after the last encoded colon or slash.
  static String _folderNameOf(String treeUri) {
    final decoded = Uri.decodeComponent(treeUri);
    final afterColon = decoded.split(':').last;
    final leaf = afterColon.split('/').where((s) => s.isNotEmpty).lastOrNull;
    return (leaf == null || leaf.isEmpty) ? decoded : leaf;
  }
}

extension<T> on Iterable<T> {
  T? get lastOrNull {
    T? last;
    for (final element in this) {
      last = element;
    }
    return last;
  }
}

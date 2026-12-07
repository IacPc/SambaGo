/// The app's own view of the Android Downloads publisher.
library;

import 'package:samba_go/platform/media_store.g.dart';

/// Where a published file ended up, as the app cares about it.
final class PublishedDownload {
  /// Creates a record.
  const new({required this.uri, required this.displayName});

  /// The `content://` URI of the published file.
  final String uri;

  /// The name it was actually given, which MediaStore may have changed.
  final String displayName;
}

/// Publishes a finished download into the device's Downloads collection.
///
/// An interface in front of the generated Pigeon class, for two reasons. The
/// generated `MediaStorePublisher` is a concrete class carrying its own
/// binary messenger, so it cannot be substituted in a test; and nothing above
/// this line should know that the channel is Pigeon's rather than something
/// else's. Feature code depends on this, and [PigeonDownloadsPublisher] is
/// the only thing that touches the generated code.
abstract interface class DownloadsPublisher {
  /// Whether this device publishes through MediaStore rather than by path.
  Future<bool> usesMediaStore();

  /// The legacy public Downloads directory, for API 24 to 28.
  Future<String?> legacyDownloadsDirectory();

  /// Whether Downloads already holds a file called [fileName].
  Future<bool> downloadsContains(String fileName, String? subdirectory);

  /// Copies the file at [sourcePath] into Downloads as [fileName].
  ///
  /// The bytes are copied natively; only the path crosses the channel
  /// (section 3.2).
  Future<PublishedDownload> publishToDownloads({
    required String sourcePath,
    required String fileName,
    required String mimeType,
    String? subdirectory,
  });
}

/// The real [DownloadsPublisher], over the generated Pigeon channel.
final class PigeonDownloadsPublisher implements DownloadsPublisher {
  /// Creates a publisher.
  new({MediaStorePublisher? api}) : _api = api ?? MediaStorePublisher();

  final MediaStorePublisher _api;

  @override
  Future<bool> usesMediaStore() => _api.usesMediaStore();

  @override
  Future<String?> legacyDownloadsDirectory() => _api.legacyDownloadsDirectory();

  @override
  Future<bool> downloadsContains(String fileName, String? subdirectory) =>
      _api.downloadsContains(fileName, subdirectory);

  @override
  Future<PublishedDownload> publishToDownloads({
    required String sourcePath,
    required String fileName,
    required String mimeType,
    String? subdirectory,
  }) async {
    final result = await _api.publishToDownloads(
      sourcePath,
      fileName,
      mimeType,
      subdirectory,
    );
    return PublishedDownload(
      uri: result.uri,
      displayName: result.displayName,
    );
  }
}

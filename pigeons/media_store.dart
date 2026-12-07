/// The Pigeon definition of the Android MediaStore publisher.
///
/// Section 3.2 requires type-safe channels through Pigeon, and that file
/// bytes never cross one: every method here passes a path or a URI and lets
/// the Kotlin side do the copy with `FileInputStream`/`OutputStream`.
///
/// Regenerate after editing:
///
///     dart run pigeon --input pigeons/media_store.dart
library;

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/platform/media_store.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/app/src/main/kotlin/com/example/samba_go/MediaStore.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.example.samba_go'),
    dartPackageName: 'samba_go',
  ),
)
/// Where a published file ended up.
class PublishResult {
  /// Creates a result.
  new({required this.uri, required this.displayName});

  /// The `content://` URI of the published file.
  final String uri;

  /// The name it was actually given, which MediaStore may have changed.
  final String displayName;
}

/// Publishes a finished download where the user can find it.
@HostApi()
abstract class MediaStorePublisher {
  /// Whether this device publishes through MediaStore rather than by path.
  ///
  /// True from API 29. Below that the legacy public-Downloads path is used,
  /// which needs `WRITE_EXTERNAL_STORAGE` and is handled in Dart.
  bool usesMediaStore();

  /// The legacy public Downloads directory, for API 24 to 28.
  ///
  /// Returns null when this device should use MediaStore instead, or when
  /// external storage is not mounted.
  String? legacyDownloadsDirectory();

  /// Copies [sourcePath] into the Downloads collection as [fileName].
  ///
  /// [relativeSubdirectory] is appended to `Download/` when given, so a
  /// future per-server folder needs no new method. [mimeType] is what the
  /// media scanner will record.
  ///
  /// The copy happens natively, stream to stream. On success the source file
  /// is deleted; on failure it is left alone so the transfer can be retried
  /// without re-fetching, and any partially written MediaStore row is
  /// removed.
  @async
  PublishResult publishToDownloads(
    String sourcePath,
    String fileName,
    String mimeType,
    String? relativeSubdirectory,
  );

  /// Whether a file called [fileName] is already in Downloads.
  ///
  /// Used to pick a free name before publishing. MediaStore would otherwise
  /// silently de-duplicate by appending its own suffix, which the app cannot
  /// then show the user.
  bool downloadsContains(String fileName, String? relativeSubdirectory);
}

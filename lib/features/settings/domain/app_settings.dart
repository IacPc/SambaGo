/// Section 8's settings, as one immutable value.
library;

import 'package:meta/meta.dart';

/// What a tap on a video or audio file should do.
enum DefaultOpenAction {
  /// Hand it to the user's own player over the loopback proxy (4.4.2).
  externalPlayer,

  /// Play it in the app (4.4.4).
  inApp;

  /// The stable string stored in preferences.
  String get wireName => switch (this) {
    DefaultOpenAction.externalPlayer => 'external',
    DefaultOpenAction.inApp => 'in_app',
  };

  /// Parses [value], or null when this build does not know it.
  static DefaultOpenAction? fromWire(String value) => switch (value) {
    'external' => DefaultOpenAction.externalPlayer,
    'in_app' => DefaultOpenAction.inApp,
    _ => null,
  };
}

/// When thumbnails may be fetched.
enum ThumbnailPolicy {
  /// Never.
  off,

  /// Only on an unmetered network. Section 8's default.
  unmeteredOnly,

  /// Always, metered networks included.
  always;

  /// The stable string stored in preferences.
  String get wireName => switch (this) {
    ThumbnailPolicy.off => 'off',
    ThumbnailPolicy.unmeteredOnly => 'unmetered',
    ThumbnailPolicy.always => 'always',
  };

  /// Parses [value], or null when this build does not know it.
  static ThumbnailPolicy? fromWire(String value) => switch (value) {
    'off' => ThumbnailPolicy.off,
    'unmetered' => ThumbnailPolicy.unmeteredOnly,
    'always' => ThumbnailPolicy.always,
    _ => null,
  };
}

/// Every preference section 8 lists, in one value.
///
/// One object rather than a provider per setting, because the settings screen
/// reads nearly all of them and a screen that watches eleven providers
/// rebuilds eleven times on a cold start.
///
/// Deliberately *not* here: the download destination, which already has
/// `DownloadTarget` and a resolver that the transfer isolate reads before it
/// has anything else; and the saved servers, which are app data in the
/// database rather than settings.
@immutable
final class AppSettings {
  /// Creates a settings value.
  const new({
    this.defaultOpenAction = DefaultOpenAction.externalPlayer,
    this.cacheSizeBytes = defaultCacheSizeBytes,
    this.transferConcurrency = defaultTransferConcurrency,
    this.showHiddenFiles = false,
    this.thumbnails = ThumbnailPolicy.unmeteredOnly,
    this.signingRequired = true,
    this.encryptionPreferred = false,
    this.verboseLogging = false,
  });

  /// Section 4.4.3's default cap: 500 MB.
  static const int defaultCacheSizeBytes = 500 * 1024 * 1024;

  /// Section 4.1's default: two at a time.
  static const defaultTransferConcurrency = 2;

  /// The caps a user may choose between.
  ///
  /// A fixed list rather than a free number: a text field here invites "0" and
  /// "999999", and the only honest answers are a few round sizes.
  static const List<int> cacheSizeChoices = [
    100 * 1024 * 1024,
    250 * 1024 * 1024,
    defaultCacheSizeBytes,
    1024 * 1024 * 1024,
    2 * 1024 * 1024 * 1024,
  ];

  /// The concurrency values a user may choose between.
  ///
  /// Capped at 4. More connections to one SMB server reliably makes a
  /// consumer NAS slower, not faster, and section 4.1 asks for 2 to 4.
  static const List<int> concurrencyChoices = [1, 2, 3, 4];

  /// What a tap on a playable file does (section 8).
  final DefaultOpenAction defaultOpenAction;

  /// The media cache's cap, in bytes (section 4.4.3).
  final int cacheSizeBytes;

  /// How many transfers run at once (section 4.1).
  final int transferConcurrency;

  /// Whether dot-files are listed (section 4.2).
  final bool showHiddenFiles;

  /// When thumbnails may be fetched (section 4.2).
  final ThumbnailPolicy thumbnails;

  /// Whether a session must be signed (section 5: on by default).
  final bool signingRequired;

  /// Whether encryption is asked for when the server offers it (section 5).
  final bool encryptionPreferred;

  /// Whether the debug-only verbose SMB and HTTP trace is on (section 5).
  final bool verboseLogging;

  /// This value with the given fields replaced.
  AppSettings copyWith({
    DefaultOpenAction? defaultOpenAction,
    int? cacheSizeBytes,
    int? transferConcurrency,
    bool? showHiddenFiles,
    ThumbnailPolicy? thumbnails,
    bool? signingRequired,
    bool? encryptionPreferred,
    bool? verboseLogging,
  }) => AppSettings(
    defaultOpenAction: defaultOpenAction ?? this.defaultOpenAction,
    cacheSizeBytes: cacheSizeBytes ?? this.cacheSizeBytes,
    transferConcurrency: transferConcurrency ?? this.transferConcurrency,
    showHiddenFiles: showHiddenFiles ?? this.showHiddenFiles,
    thumbnails: thumbnails ?? this.thumbnails,
    signingRequired: signingRequired ?? this.signingRequired,
    encryptionPreferred: encryptionPreferred ?? this.encryptionPreferred,
    verboseLogging: verboseLogging ?? this.verboseLogging,
  );

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.defaultOpenAction == defaultOpenAction &&
      other.cacheSizeBytes == cacheSizeBytes &&
      other.transferConcurrency == transferConcurrency &&
      other.showHiddenFiles == showHiddenFiles &&
      other.thumbnails == thumbnails &&
      other.signingRequired == signingRequired &&
      other.encryptionPreferred == encryptionPreferred &&
      other.verboseLogging == verboseLogging;

  @override
  int get hashCode => Object.hash(
    defaultOpenAction,
    cacheSizeBytes,
    transferConcurrency,
    showHiddenFiles,
    thumbnails,
    signingRequired,
    encryptionPreferred,
    verboseLogging,
  );
}

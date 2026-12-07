/// The Pigeon definition of Android playback: the streaming foreground
/// service, and handing a proxy URL to a player.
///
/// Section 3.2 requires type-safe channels through Pigeon, and that file bytes
/// never cross one. Nothing here carries bytes: the streaming methods carry
/// notification wording, and the handoff methods carry a loopback URL, a MIME
/// type and a few extras.
///
/// Two host APIs rather than one, because they have different lifetimes: the
/// service outlives any single launch, and a launch can happen with the
/// service already up.
///
/// Regenerate after editing:
///
///     dart run pigeon --input pigeons/playback.dart
library;

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/platform/playback.g.dart',
    dartOptions: DartOptions(),
    kotlinOut: 'android/app/src/main/kotlin/com/example/samba_go/Playback.g.kt',
    // A distinct error class, because Pigeon emits a `FlutterError` per
    // input file and two of them in one Kotlin package is a redeclaration.
    kotlinOptions: KotlinOptions(
      package: 'com.example.samba_go',
      errorClassName: 'PlaybackFlutterError',
    ),
    dartPackageName: 'samba_go',
  ),
)
/// The words the streaming notification needs, already translated.
///
/// Passed down rather than looked up, for the same reason as
/// `TransferNotificationText`: the service has no `BuildContext`. Unlike that
/// one, this service runs no Dart at all -- it only shows a notification -- so
/// these are plain strings rather than functions.
class StreamingNotification {
  /// Creates the wording.
  new({
    required this.channelName,
    required this.channelDescription,
    required this.title,
    required this.body,
    required this.stopAction,
  });

  /// The notification channel's user-visible name.
  final String channelName;

  /// What the channel is for, shown in Android's settings.
  final String channelDescription;

  /// The notification's title.
  final String title;

  /// The notification's text. Section 4.4.1 wants the file's name here.
  final String body;

  /// The label on the stop button.
  final String stopAction;
}

/// What to open, and what to tell the player about it.
class PlaybackRequest {
  /// Creates a request.
  new({
    required this.url,
    required this.mimeType,
    required this.title,
    this.subtitleUrl,
    this.subtitleName,
    this.positionMillis,
  });

  /// The loopback proxy URL. Never an `smb://` URL: section 4.4.2 rejects
  /// passing credentials to another app.
  final String url;

  /// An explicit MIME type.
  ///
  /// Section 4.4.2 asks for `setDataAndType` with a concrete type, falling
  /// back to the video wildcard when the extension is not recognised. Written
  /// without the wildcard spelled out, because Kotlin block comments nest: a
  /// literal slash-star inside this doc opens a comment the generated file
  /// never closes.
  final String mimeType;

  /// The file's name, for the player's own UI.
  final String title;

  /// The proxy URL of a sidecar subtitle, when one was found.
  final String? subtitleUrl;

  /// That sidecar's filename, which some players show as the track name.
  final String? subtitleName;

  /// Where to resume from, in milliseconds.
  final int? positionMillis;
}

/// How a launch went, and where the player stopped.
class PlaybackLaunch {
  /// Creates a result.
  new({
    required this.opened,
    required this.returnedPosition,
    this.positionMillis,
  });

  /// False when no installed app would handle the intent.
  ///
  /// Section 4.4.2: catch `ActivityNotFoundException` and offer the in-app
  /// player, rather than failing.
  final bool opened;

  /// Whether the player reported a position when it closed.
  ///
  /// VLC and MX Player do, under their own conditions; most players do not.
  /// Separate from [positionMillis] being null so that "the player said 0"
  /// is not read as "the player said nothing".
  final bool returnedPosition;

  /// Where the player stopped, in milliseconds.
  final int? positionMillis;
}

/// Keeps the process alive and unfrozen while the proxy is serving.
///
/// Section 6.2: without a foreground service the cached-apps freezer stops
/// the proxy about ten seconds after the user switches to their player, which
/// is immediately. The type is `specialUse` rather than `dataSync` because
/// `dataSync`'s 6 h / 24 h cap would cut a long film -- see ADR 0001.
///
/// This service runs no Dart. The proxy lives in the main isolate, which the
/// service exists to keep warm, so there is no second Flutter engine here and
/// nothing like the transfer service's isolate handshake.
@HostApi()
abstract class StreamingServiceHost {
  /// Starts the service, or updates its notification if it is already up.
  ///
  /// Must be called while the app is in the foreground, per section 6.2.
  /// Returns false when the platform refused to start it.
  @async
  bool start(StreamingNotification notification);

  /// Changes the notification's title and body without restarting.
  @async
  void update(String title, String body);

  /// Stops the service and removes its notification.
  @async
  void stop();

  /// Whether the service is running.
  @async
  bool isRunning();
}

/// Hands a URL or a local file to another app.
@HostApi()
abstract class PlayerHandoff {
  /// Whether any installed app would handle `ACTION_VIEW` for [mimeType].
  ///
  /// Backed by `queryIntentActivities`, which needs the `<queries>` element
  /// the manifest declares (Android 11+ package visibility).
  bool canOpen(String mimeType);

  /// Opens [request] in the user's default player.
  ///
  /// Not wrapped in a chooser: section 4.4.2 says wrapping the default action
  /// bypasses the user's own default app. Launched through the Activity Result
  /// API so a returned position can be read.
  @async
  PlaybackLaunch openInDefaultPlayer(PlaybackRequest request);

  /// Opens [request] through the system chooser.
  ///
  /// The separate "Open with..." action, which section 4.4.2 asks for
  /// alongside the default one.
  @async
  PlaybackLaunch openWithChooser(PlaybackRequest request);

  /// Opens a file already on local disk, as a `content://` URI.
  ///
  /// Section 4.4.3: gallery apps generally refuse `http` URLs, so an image is
  /// downloaded to the cache first and handed over through the FileProvider
  /// with `FLAG_GRANT_READ_URI_PERMISSION`.
  @async
  bool openLocalFile(String path, String mimeType);

  /// Offers a local file to the share sheet.
  @async
  bool shareLocalFile(String path, String mimeType);
}

/// What the service tells Dart.
@FlutterApi()
abstract class StreamingServiceEvents {
  /// The user tapped the notification's stop button.
  ///
  /// Dart stops the proxy; the service does not stop it itself, because the
  /// proxy is in the main isolate and only Dart knows whether another
  /// playback is still using it.
  void onStopRequested();
}

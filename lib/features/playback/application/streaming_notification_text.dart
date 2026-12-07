/// The streaming notification's wording, from the ARB files.
library;

import 'package:samba_go/features/playback/application/streaming_host.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Builds the notification's words from [l10n].
///
/// A free function, next to `transferNotificationTextFrom` and for the same
/// reason: the service has no `BuildContext`, so whoever does have one has to
/// hand the strings down. Section 8 requires every user-visible string to
/// come from the ARB files, including the ones a service shows.
StreamingNotificationText streamingNotificationTextFrom(AppL10n l10n) =>
    StreamingNotificationText(
      channelName: l10n.playbackStreamingChannel,
      channelDescription: l10n.playbackStreamingChannelDescription,
      title: l10n.playbackStreamingTitle,
      stopAction: l10n.playbackStop,
    );

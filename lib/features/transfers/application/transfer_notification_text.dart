/// Builds the transfer notification's wording from the ARB files.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart' show Locale;
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// The notification wording, taken from [l10n].
///
/// Section 8 requires every string to come from the ARB files, and a
/// notification shown by a service is still a string the user reads.
TransferNotificationText transferNotificationTextFrom(AppL10n l10n) =>
    TransferNotificationText(
      channelName: l10n.transferChannelName,
      channelDescription: l10n.transferChannelDescription,
      idle: l10n.transferNotifyIdle,
      downloading: (count, percent) {
        final body = l10n.transferNotifyDownloading(count);
        // The percentage is unknown until the first stat comes back, and a
        // notification reading "· %" would look broken.
        return percent == null
            ? body
            : l10n.transferNotifyDownloadingPercent(body, percent);
      },
      waitingForNetwork: l10n.transferNotifyWaiting,
      paused: l10n.transferNotifyPaused,
      permissionDenied: l10n.transfersNotificationsHidden,
    );

/// The notification wording for the device's own locale.
///
/// Used by the foreground service's isolate, which is a second Flutter engine
/// with no widget tree and so no `Localizations` to read from. The generated
/// `lookupAppL10n` needs neither: it is a plain function over a locale, so the
/// service gets the same ARB strings and the same plurals as the UI rather
/// than a second, English-only set of its own.
TransferNotificationText transferNotificationTextForPlatformLocale({
  Locale? locale,
}) {
  final wanted = locale ?? PlatformDispatcher.instance.locale;
  // `lookupAppL10n` throws on a locale the app does not translate, and the
  // device's locale is very often one of those.
  final supported = AppL10n.supportedLocales.any(
    (l) => l.languageCode == wanted.languageCode,
  );
  return transferNotificationTextFrom(
    lookupAppL10n(supported ? Locale(wanted.languageCode) : const Locale('en')),
  );
}

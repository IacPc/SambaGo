/// What a tap on a file does, by its kind.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/browser_providers.dart';
import 'package:samba_go/features/playback/application/image_gallery.dart';
import 'package:samba_go/features/playback/application/open_in_player.dart';
import 'package:samba_go/features/playback/application/open_local_file.dart';
import 'package:samba_go/features/playback/application/playback_providers.dart';
import 'package:samba_go/features/playback/application/streaming_notification_text.dart';
import 'package:samba_go/features/playback/application/streaming_session.dart';
import 'package:samba_go/features/playback/domain/playback_target.dart';
import 'package:samba_go/features/playback/ui/image_viewer_screen.dart';
import 'package:samba_go/features/playback/ui/player_screen.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/settings/application/settings_controller.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Everything needed to reach one file's bytes.
typedef _Access = ({SmbRepository session, SmbPath path, String poolKey});

/// The folder's listing, when the browser already has it.
///
/// `read`, not a fetch: the browser is showing this folder, so the entries
/// are in the provider. An empty list when they are not simply means no
/// sidecar search and a single-image gallery, both of which are correct.
List<SmbEntry> _siblings(WidgetRef ref, BrowseLocation location) =>
    switch (ref.read(directoryListingProvider(location)).value) {
      Ok<List<SmbEntry>>(:final value) => value,
      _ => const [],
    };

/// Opens [entry] the way its kind deserves.
///
/// Section 4.4 splits three ways and this is the fork:
///
///  - **video and audio** stream through the loopback proxy to the user's own
///    player (4.4.2), falling back to the in-app player when no app will take
///    it (4.4.4);
///  - **images** go to the built-in viewer, which swipes through the folder
///    (4.4.3);
///  - **anything else** is downloaded to the cache and handed to whatever app
///    opens its type (4.4.3), because gallery and document apps refuse `http`
///    URLs.
Future<void> openEntry({
  required BuildContext context,
  required WidgetRef ref,
  required BrowseLocation location,
  required SmbEntry entry,
  bool withChooser = false,
}) async {
  final l10n = AppL10n.of(context);
  final messenger = ScaffoldMessenger.of(context);

  final access = await _accessFor(ref, location, entry);
  if (access == null) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.browserNameNotOpenable)),
    );
    return;
  }

  switch (MimeMap.kindOf(entry.name)) {
    case MediaKind.video:
    case MediaKind.audio:
      if (!context.mounted) return;
      await _stream(
        context: context,
        ref: ref,
        l10n: l10n,
        messenger: messenger,
        location: location,
        entry: entry,
        access: access,
        withChooser: withChooser,
      );
    case MediaKind.image:
      if (!context.mounted) return;
      await _view(
        context: context,
        ref: ref,
        l10n: l10n,
        messenger: messenger,
        location: location,
        entry: entry,
        access: access,
      );
    case MediaKind.subtitle:
    case MediaKind.other:
      if (!context.mounted) return;
      await _handOff(
        context: context,
        ref: ref,
        l10n: l10n,
        messenger: messenger,
        entry: entry,
        access: access,
      );
  }
}

/// Streams a video or audio file to a player.
///
/// Which player depends on the setting section 8 calls "default open action".
/// `withChooser` always means the external chooser, because that menu item
/// says so; the in-app player is reachable from the row menu too.
Future<void> _stream({
  required BuildContext context,
  required WidgetRef ref,
  required AppL10n l10n,
  required ScaffoldMessengerState messenger,
  required BrowseLocation location,
  required SmbEntry entry,
  required _Access access,
  required bool withChooser,
}) async {
  final session = ref.read(streamingSessionProvider);

  final published = await session.publish(
    serverId: location.profileId,
    share: location.share,
    entry: entry,
    path: access.path,
    repository: access.session,
    poolKey: access.poolKey,
    text: streamingNotificationTextFrom(l10n),
    siblings: _siblings(ref, location),
  );

  switch (published) {
    case Err(:final failure):
      messenger.showSnackBar(
        SnackBar(content: Text(FailureMessages.of(l10n, failure).title)),
      );
    case Ok(value: final target):
      final preferInApp =
          !withChooser &&
          ref.read(settingsControllerProvider).value?.defaultOpenAction ==
              DefaultOpenAction.inApp;
      if (preferInApp) {
        if (!context.mounted) {
          await session.stop();
          return;
        }
        await _playInApp(
          context: context,
          ref: ref,
          location: location,
          path: access.path,
          target: target,
          session: session,
        );
        return;
      }

      final launcher = ref.read(playerLauncherProvider);
      final result = await session.whilePlaying(
        () => withChooser
            ? launcher.openWithChooser(target)
            : launcher.openDefault(target),
      );

      if (result.outcome == PlayerOutcome.opened) {
        final position = result.position;
        if (position != null) {
          await session.remember(
            serverId: location.profileId,
            share: location.share,
            path: access.path,
            position: position,
          );
        }
        // The player has closed by the time a result arrives, so nothing is
        // reading the proxy any more.
        await session.stop();
        return;
      }

      // Section 4.4.2: no app can handle the intent, so offer the in-app
      // player rather than failing.
      if (!context.mounted) {
        await session.stop();
        return;
      }
      await _playInApp(
        context: context,
        ref: ref,
        location: location,
        path: access.path,
        target: target,
        session: session,
      );
  }
}

/// Plays [target] in the app, then remembers where it stopped.
Future<void> _playInApp({
  required BuildContext context,
  required WidgetRef ref,
  required BrowseLocation location,
  required SmbPath path,
  required PlaybackTarget target,
  required StreamingSession session,
}) async {
  var last = Duration.zero;
  Duration? total;

  final backend = ref.read(playerBackendProvider);
  await session.whilePlaying(
    () => PlayerScreen.push(
      context,
      target: target,
      backend: backend,
      onProgress: (position, duration) {
        last = position;
        total = duration;
      },
    ),
  );

  await session.remember(
    serverId: location.profileId,
    share: location.share,
    path: path,
    position: last,
    duration: total,
  );
  await session.stop();
}

/// Opens the built-in image viewer over the folder.
Future<void> _view({
  required BuildContext context,
  required WidgetRef ref,
  required AppL10n l10n,
  required ScaffoldMessengerState messenger,
  required BrowseLocation location,
  required SmbEntry entry,
  required _Access access,
}) async {
  final cache = await ref.read(mediaCacheProvider.future);
  final folder = access.path.parent ?? location.path;
  final siblings = _siblings(ref, location);

  final gallery = ImageGallery.fromListing(
    entries: siblings.isEmpty ? [entry] : siblings,
    selected: entry,
    folder: folder,
    repository: access.session,
    cache: cache,
    poolKey: access.poolKey,
  );
  if (gallery == null) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.playbackNoViewer)));
    return;
  }
  if (!context.mounted) return;
  await ImageViewerScreen.push(context, gallery);
}

/// Downloads to the cache and hands the file to another app.
Future<void> _handOff({
  required BuildContext context,
  required WidgetRef ref,
  required AppL10n l10n,
  required ScaffoldMessengerState messenger,
  required SmbEntry entry,
  required _Access access,
}) async {
  final open = await ref.read(openLocalFileProvider.future);

  // Not a progress dialog: section 4.4.3 calls this "near-instant for small
  // files", and a dialog that appears and vanishes is worse than nothing. A
  // long fetch shows the snackbar, which the result then replaces.
  messenger.showSnackBar(
    SnackBar(content: Text(l10n.playbackPreparingNamed(entry.name))),
  );

  final result = await open(
    entry: entry,
    path: access.path,
    repository: access.session,
    poolKey: access.poolKey,
  );

  messenger.hideCurrentSnackBar();
  switch (result) {
    case Err(:final failure):
      messenger.showSnackBar(
        SnackBar(content: Text(FailureMessages.of(l10n, failure).title)),
      );
    case Ok(value: final opened):
      switch (opened.outcome) {
        case OpenOutcome.opened:
        case OpenOutcome.cancelled:
          break;
        case OpenOutcome.noApp:
          final file = opened.file;
          messenger.showSnackBar(
            SnackBar(
              content: Text(l10n.playbackNoViewer),
              action: file == null
                  ? null
                  : SnackBarAction(
                      label: l10n.playbackShare,
                      onPressed: () =>
                          unawaited(open.shareCached(file, entry.name)),
                    ),
            ),
          );
      }
  }
}

/// Builds a session, a path and a pool key for [entry], or null.
Future<_Access?> _accessFor(
  WidgetRef ref,
  BrowseLocation location,
  SmbEntry entry,
) async {
  final child = location.path.child(entry.name);
  if (child case Err()) return null;
  final path = (child as Ok<SmbPath>).value;

  final repository = ref.read(serverRepositoryProvider);
  final profile = await repository.load(location.profileId);
  if (profile == null) return null;

  final password = profile.useGuest
      ? null
      : await repository.passwordFor(location.profileId);
  final target = profile.target(share: location.share, password: password);
  return (
    session: ref.read(smbSessionManagerProvider).sessionFor(target),
    path: path,
    poolKey: target.poolKey,
  );
}

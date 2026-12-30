/// Starting a download from a browser row.
library;

import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/features/transfers_ui/application/start_download.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_entry.dart';

/// Queues [entry] for download and tells the user what happened.
///
/// Shared by the list and grid tiles so the two cannot drift. Takes the
/// messenger rather than looking it up after the await, because by then the
/// row may be gone -- a refresh, or a filter the user typed while the
/// permission dialog was up.
///
/// Takes the [coordinator] rather than a `WidgetRef` for the same reason: the
/// caller resolves it before it can lose its widget. The multi-select bar ends
/// the selection (which unmounts the bar) and then downloads N files, and a
/// `ref.read` after the first one threw, so only one of N was queued (QD-13).
Future<void> downloadEntry({
  required TransfersCoordinator coordinator,
  required ScaffoldMessengerState messenger,
  required AppL10n l10n,
  required BrowseLocation location,
  required SmbEntry entry,
}) async {
  if (entry.isDirectory) {
    // Recursive folder download is M3's, with the rest of the file
    // operations. Saying so beats a button that silently does nothing.
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.browserDownloadFolderUnsupported)),
    );
    return;
  }

  final remote = location.child(entry.name);
  if (remote case Err()) {
    // A name the server can list but SMB cannot carry in a path. The browser
    // says the same thing when a tap cannot open it.
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.browserNameNotOpenable)),
    );
    return;
  }
  final path = (remote as Ok<BrowseLocation>).value.path;

  final result = await StartDownload(coordinator: coordinator, l10n: l10n).call(
    serverId: location.profileId,
    share: location.share,
    remotePath: path.libraryPath,
    fileName: entry.name,
    // Passed from the listing the user is looking at, so the queue can show a
    // size and a percentage before its own stat comes back. The worker
    // re-stats anyway, and section 4.3 makes that stat -- not this -- the
    // authority on whether a resume is safe.
    totalBytes: entry.size,
    remoteModified: entry.modified,
  );

  switch (result) {
    case Err(:final failure):
      final message = FailureMessages.of(l10n, failure);
      messenger.showSnackBar(SnackBar(content: Text(message.title)));
    case Ok(:final value):
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            // Section 6.2: a refused POST_NOTIFICATIONS does not stop the
            // transfer, and the user is told the notification is hidden
            // instead of being left to wonder.
            value.notificationsAllowed
                ? l10n.transferQueued
                : l10n.transfersNotificationsHidden,
          ),
        ),
      );
  }
}

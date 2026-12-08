/// Starting a download from the browser.
library;

import 'package:logging/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/transfer_notification_text.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// What the UI should tell the user after queuing a download.
final class DownloadQueued {
  /// Creates a result.
  const new({required this.notificationsAllowed, required this.inService});

  /// Whether a progress notification will be shown.
  ///
  /// Section 6.2: when `POST_NOTIFICATIONS` is refused the transfer still
  /// runs, and the user is told the notification is hidden rather than left
  /// to wonder why nothing appeared.
  final bool notificationsAllowed;

  /// Whether the queue is running in the foreground service.
  final bool inService;
}

/// Queues one file for download, starting the background host if needed.
///
/// A use case rather than a method on a widget, because the order matters and
/// is easy to get wrong. The host still has to be started from the user's
/// gesture while the app is in the foreground (section 6.2), but the enqueue
/// comes *first* now: it is written to the database before anything is asked
/// to run it. See [TransferHost] for what the old order cost.
final class StartDownload {
  /// Creates the use case.
  const new({required this.coordinator, required this.l10n});

  /// Where transfers are commanded.
  ///
  /// The narrow [TransferHost] rather than the whole coordinator, so this
  /// use case's ordering rule can be tested without a database and a
  /// service behind it.
  final TransferHost coordinator;

  /// The strings the progress notification is built from.
  ///
  /// Passed in from a widget that has a `BuildContext`, because this runs
  /// while the UI is alive. The service builds its own when it is restarted
  /// without one.
  final AppL10n l10n;

  static final _log = Logger('transfers.start');

  /// Queues [fileName] at [remotePath] on [serverId].
  Future<Result<DownloadQueued>> call({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    int? totalBytes,
    DateTime? remoteModified,
  }) async {
    // Durable before anything is started. A row in the database is work that
    // exists whatever happens next -- if the host cannot be started, the item
    // is queued rather than lost, and the next start picks it up.
    await coordinator.durable.enqueueDownload(
      serverId: serverId,
      share: share,
      remotePath: remotePath,
      fileName: fileName,
      totalBytes: totalBytes,
      remoteModified: remoteModified,
    );

    final ready = await coordinator.ensureRunning(
      transferNotificationTextFrom(l10n),
    );
    if (ready case Err(:final failure)) {
      _log.warning('could not start the transfer host: ${failure.message}');
      return Err(failure);
    }
    final started = (ready as Ok<TransfersReady>).value;

    // A host that was already running started before this row was written and
    // has no reason to look for it: a queue pumps when it starts, when a
    // worker finishes, and when it is told to. This is the telling.
    await coordinator.controller.refresh();

    return Ok(
      DownloadQueued(
        notificationsAllowed: started.notificationsAllowed,
        inService: started.inService,
      ),
    );
  }
}

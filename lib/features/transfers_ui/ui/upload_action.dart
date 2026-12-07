/// Starting an upload from the browser's current folder.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/features/transfers_ui/application/start_upload.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Picks files and queues them into [location], reporting what happened.
///
/// Takes the messenger before the first await for the same reason
/// `downloadEntry` does: the system picker takes the user out of the app, and
/// the widget that started this may not be mounted when they come back.
Future<void> uploadToFolder({
  required WidgetRef ref,
  required ScaffoldMessengerState messenger,
  required AppL10n l10n,
  required BrowseLocation location,
  UploadPicker picker = const SystemUploadPicker(),
}) async {
  final files = await picker.pick();
  if (files.isEmpty) {
    // Cancelling the picker is not an error, and a snackbar for it would be
    // noise. Only a pick that produced nothing usable is worth saying.
    return;
  }

  final coordinator = await ref.read(transfersCoordinatorProvider.future);
  final result = await StartUpload(coordinator: coordinator, l10n: l10n).call(
    serverId: location.profileId,
    share: location.share,
    directory: location.path,
    files: files,
  );

  switch (result) {
    case Err(:final failure):
      final message = FailureMessages.of(l10n, failure);
      messenger.showSnackBar(SnackBar(content: Text(message.title)));
    case Ok(:final value):
      messenger.showSnackBar(SnackBar(content: Text(_messageFor(l10n, value))));
  }
}

/// Queues files that arrived through the system share sheet.
///
/// Separate from [uploadToFolder] because nothing was picked here: the files
/// are already in hand, and there is no picker to cancel.
Future<void> uploadShared({
  required WidgetRef ref,
  required ScaffoldMessengerState messenger,
  required AppL10n l10n,
  required BrowseLocation location,
  required List<PickedFile> files,
}) async {
  if (files.isEmpty) return;

  final coordinator = await ref.read(transfersCoordinatorProvider.future);
  final result = await StartUpload(coordinator: coordinator, l10n: l10n).call(
    serverId: location.profileId,
    share: location.share,
    directory: location.path,
    files: files,
  );

  switch (result) {
    case Err(:final failure):
      final message = FailureMessages.of(l10n, failure);
      messenger.showSnackBar(SnackBar(content: Text(message.title)));
    case Ok(:final value):
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            value.isEmpty
                ? l10n.uploadUnreadable
                : l10n.uploadSharedQueued(value.queued),
          ),
        ),
      );
  }
}

String _messageFor(AppL10n l10n, UploadQueued queued) {
  // Every name rejected, so nothing is on its way: the honest message is
  // that the files could not be used, not that none were chosen.
  if (queued.isEmpty) return l10n.uploadUnreadable;
  // Section 6.2 again: a refused notification permission hides the progress
  // notification without stopping the uploads.
  if (!queued.notificationsAllowed) return l10n.transfersNotificationsHidden;
  return l10n.uploadQueued(queued.queued);
}

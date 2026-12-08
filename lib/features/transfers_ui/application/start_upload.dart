/// Starting an upload from the browser or the system share sheet.
library;

import 'package:file_picker/file_picker.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/transfer_notification_text.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_path.dart';

/// One file the user chose, reduced to what an upload needs.
///
/// Decoupled from `PlatformFile` so that the share sheet, which produces
/// something else entirely, feeds the same code -- and so a test does not
/// have to build a plugin's type.
final class PickedFile {
  /// Creates a picked file.
  const new({required this.name, required this.localTarget, this.sizeBytes});

  /// The file's name, which is also the name it gets on the server.
  final String name;

  /// A local path, or a `content://` URI the app has permission to read.
  final String localTarget;

  /// Its size when the picker reported one, for a progress bar that starts
  /// out meaningful rather than filling in on the first callback.
  final int? sizeBytes;
}

/// Chooses files to upload.
///
/// A seam because `FilePicker.pickFiles` reaches a platform channel, and the
/// interesting part of [StartUpload] is what it does with the answer.
abstract interface class UploadPicker {
  /// Shows the system picker; an empty list means the user cancelled.
  Future<List<PickedFile>> pick();
}

/// The real picker.
final class SystemUploadPicker implements UploadPicker {
  /// Creates a picker.
  const new();

  @override
  Future<List<PickedFile>> pick() async {
    final chosen = await FilePicker.pickFiles();
    final files = <PickedFile>[];
    for (final file in chosen) {
      // `path` is null when the pick is not on local disk, which on Android
      // is the usual case: the picker hands back a `content://` URI. Either
      // is fine -- `PlatformUploadSource` knows the difference -- but one of
      // them has to be there.
      final target = file.path ?? file.uri.toString();
      if (target.isEmpty) continue;
      files.add(
        PickedFile(
          name: file.name,
          localTarget: target,
          sizeBytes: file.lengthSync(),
        ),
      );
    }
    return files;
  }
}

/// What queuing an upload produced.
final class UploadQueued {
  /// Creates a result.
  const new({
    required this.queued,
    required this.rejected,
    required this.notificationsAllowed,
    required this.inService,
  });

  /// How many files were queued.
  final int queued;

  /// The names of files that could not be, because SMB cannot express them.
  ///
  /// Reported rather than silently dropped: a user who selected eleven files
  /// and got ten uploads deserves to know which one is missing.
  final List<String> rejected;

  /// Whether a progress notification will be shown.
  final bool notificationsAllowed;

  /// Whether the queue is running in the foreground service.
  final bool inService;

  /// Whether anything at all was queued.
  bool get isEmpty => queued == 0;
}

/// Queues files for upload into a remote directory.
///
/// The same ordering constraint as `StartDownload`, and for the same reason:
/// the foreground service has to start from the user's gesture while the app
/// is foregrounded (section 6.2), and the commands must go to the controller
/// that start produced.
final class StartUpload {
  /// Creates the use case.
  const new({required this.coordinator, required this.l10n});

  /// Where transfers are commanded.
  ///
  /// The narrow [TransferHost] rather than the whole coordinator, so this
  /// use case's ordering rule can be tested without a database and a
  /// service behind it.
  final TransferHost coordinator;

  /// The strings the progress notification is built from.
  final AppL10n l10n;

  static final _log = Logger('transfers.upload.start');

  /// Queues [files] into [directory] on [serverId].
  ///
  /// [directory] is the remote folder; each file keeps its own name. Names
  /// SMB cannot express are returned in [UploadQueued.rejected] rather than
  /// failing the batch, because one bad name among twenty should not stop the
  /// other nineteen.
  Future<Result<UploadQueued>> call({
    required String serverId,
    required String share,
    required SmbPath directory,
    required List<PickedFile> files,
  }) async {
    if (files.isEmpty) {
      return const Ok(
        UploadQueued(
          queued: 0,
          rejected: [],
          // Nothing was queued, so nothing was started: saying the service is
          // running would be a claim about a state that was never entered.
          notificationsAllowed: false,
          inService: false,
        ),
      );
    }

    // Validated before the service is started, so a batch of nothing but bad
    // names does not leave a foreground service running for no transfers.
    final targets = <(PickedFile, SmbPath)>[];
    final rejected = <String>[];
    for (final file in files) {
      final path = directory.child(file.name);
      switch (path) {
        case Ok(:final value):
          targets.add((file, value));
        case Err():
          rejected.add(file.name);
      }
    }
    if (targets.isEmpty) {
      return Ok(
        UploadQueued(
          queued: 0,
          rejected: rejected,
          notificationsAllowed: false,
          inService: false,
        ),
      );
    }

    // Durable before anything is started, as in `StartDownload` and for the
    // same reason: the whole batch exists in the database before any isolate
    // is asked to run it, so whichever one ends up with the queue finds all
    // of it rather than being handed the items one at a time.
    for (final (file, path) in targets) {
      await coordinator.durable.enqueueUpload(
        serverId: serverId,
        share: share,
        remotePath: path.libraryPath,
        fileName: file.name,
        localTarget: file.localTarget,
        totalBytes: file.sizeBytes,
      );
    }

    final ready = await coordinator.ensureRunning(
      transferNotificationTextFrom(l10n),
    );
    if (ready case Err(:final failure)) {
      _log.warning('could not start the transfer host: ${failure.message}');
      return Err(failure);
    }
    final started = (ready as Ok<TransfersReady>).value;

    // A host that was already up has no reason to look for rows written after
    // it started.
    await coordinator.controller.refresh();

    _log.info('queued ${targets.length} upload(s)');
    return Ok(
      UploadQueued(
        queued: targets.length,
        rejected: rejected,
        notificationsAllowed: started.notificationsAllowed,
        inService: started.inService,
      ),
    );
  }
}

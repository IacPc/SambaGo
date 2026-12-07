/// Files shared to the app that have no destination yet.
library;

import 'dart:async';

import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/features/transfers_ui/application/shared_files.dart';
import 'package:samba_go/features/transfers_ui/application/start_upload.dart';

part 'pending_shared_files.g.dart';

/// Holds shared files until the user has chosen a folder for them.
///
/// A share arrives with no destination: Android hands over files and nothing
/// about where they should go. The app cannot guess -- it may know several
/// servers and the user may have browsed none of them this session -- so the
/// files wait here and the browser offers to take them wherever the user
/// navigates to.
///
/// They are already staged in the app's own directory by [SharedFileIntake],
/// so waiting is safe: nothing here depends on a cache that may be cleared.
@Riverpod(keepAlive: true)
class PendingSharedFiles extends _$PendingSharedFiles {
  static final _log = Logger('transfers.shared.pending');

  StreamSubscription<List<PickedFile>>? _subscription;

  @override
  List<PickedFile> build() {
    unawaited(_listen());
    ref.onDispose(() => unawaited(_subscription?.cancel()));
    return const [];
  }

  Future<void> _listen() async {
    try {
      final intake = await ref.read(sharedFileIntakeProvider.future);
      // What the app was launched with, then anything shared afterwards.
      final launched = await intake.initial();
      if (launched.isNotEmpty) add(launched);
      _subscription = intake.stream().listen(
        add,
        onError: (Object error) =>
            _log.warning('the share stream failed: ${error.runtimeType}'),
      );
    } on Object catch (error) {
      // A share that cannot be read must not stop the app from starting.
      _log.warning('could not listen for shared files: ${error.runtimeType}');
    }
  }

  /// Adds [files] to what is waiting.
  void add(List<PickedFile> files) {
    if (files.isEmpty) return;
    state = [...state, ...files];
  }

  /// Forgets what was waiting, once it has been queued or dismissed.
  void clear() => state = const [];
}

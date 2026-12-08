/// The settings, as Riverpod state.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/features/settings/application/settings_store.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';

part 'settings_controller.g.dart';

/// Where the settings are stored.
@Riverpod(keepAlive: true)
SettingsStore settingsStore(Ref ref) => SettingsStore();

/// The current settings, and the only way to change them.
///
/// `keepAlive`, because a setting read on one screen and changed on another
/// must not be re-read from disk in between: `MediaCache`'s cap and the
/// queue's concurrency both watch this, and a reload would briefly hand them
/// the defaults.
@Riverpod(keepAlive: true)
class SettingsController extends _$SettingsController {
  @override
  Future<AppSettings> build() => ref.watch(settingsStoreProvider).read();

  /// Writes [next] and publishes it.
  ///
  /// Not called `update`: Riverpod 3's `AsyncNotifier` already declares one,
  /// with a different signature.
  ///
  /// The state is set *before* the write completes, so a switch does not lag
  /// behind the thumb. A failed write would therefore show a setting that is
  /// not persisted -- which is the right trade: `shared_preferences` failing
  /// is a disk problem, and a UI that freezes on every toggle is worse than
  /// one that forgets a preference after a crash.
  Future<void> replaceAll(AppSettings next) async {
    state = AsyncData(next);
    await ref.read(settingsStoreProvider).write(next);
  }

  /// Sets what a tap on a playable file does.
  Future<void> setDefaultOpenAction(DefaultOpenAction value) =>
      _change((s) => s.copyWith(defaultOpenAction: value));

  /// Sets the media cache's cap.
  Future<void> setCacheSizeBytes(int value) =>
      _change((s) => s.copyWith(cacheSizeBytes: value));

  /// Sets how many transfers run at once.
  Future<void> setTransferConcurrency(int value) =>
      _change((s) => s.copyWith(transferConcurrency: value));

  /// Sets whether dot-files are listed.
  Future<void> setShowHiddenFiles(bool value) =>
      _change((s) => s.copyWith(showHiddenFiles: value));

  /// Sets when thumbnails may be fetched.
  Future<void> setThumbnails(ThumbnailPolicy value) =>
      _change((s) => s.copyWith(thumbnails: value));

  /// Sets whether a session must be signed.
  Future<void> setSigningRequired(bool value) =>
      _change((s) => s.copyWith(signingRequired: value));

  /// Sets whether encryption is asked for.
  Future<void> setEncryptionPreferred(bool value) =>
      _change((s) => s.copyWith(encryptionPreferred: value));

  /// Sets whether the verbose trace is on, and applies it at once.
  ///
  /// Applied here rather than only at the next start-up, because the reason a
  /// user turns this on is to reproduce a problem they have just had. A switch
  /// that needed a restart to take effect would make the log miss exactly the
  /// run they wanted it for.
  Future<void> setVerboseLogging(bool value) async {
    applyVerbosity(verbose: value);
    await _change((s) => s.copyWith(verboseLogging: value));
  }

  /// Restores every default.
  Future<void> reset() async {
    state = const AsyncData(AppSettings());
    await ref.read(settingsStoreProvider).clear();
  }

  Future<void> _change(AppSettings Function(AppSettings) change) async {
    // A change applied to a value that has not loaded yet would be a change
    // applied to the defaults, silently discarding what is on disk. Nothing
    // in the UI can reach these before the load resolves -- the screen shows
    // a spinner -- so this is a guard rather than a path.
    final current = state.value;
    if (current == null) return;
    await replaceAll(change(current));
  }
}

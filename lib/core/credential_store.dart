/// Storage for SMB passwords, in the Keychain or the Android Keystore only.
library;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/logging.dart';

/// Reads and writes SMB passwords in platform secure storage.
///
/// Section 5 allows credentials in the Keychain or the Android Keystore and
/// nowhere else: not in preferences, not in the database, not in a log, a
/// crash report, a URL or an intent. The database row for a server therefore
/// holds a username but never a password; the password is looked up by the
/// profile's id when a connection is actually made.
///
/// Both the UI and the background isolate use this class. Section 3.3 is
/// explicit that the background isolate reads credentials itself rather than
/// receiving them over a port, which is why this has no dependency on
/// anything in `features/`.
abstract interface class CredentialStore {
  /// The password for [profileId], or `null` when there is none to read.
  ///
  /// Returns `null` rather than throwing when the entry exists but cannot be
  /// decrypted; see [SecureCredentialStore.read] for why that happens and
  /// what it does about it.
  Future<String?> read(String profileId);

  /// Stores [password] for [profileId], replacing any previous value.
  Future<void> write(String profileId, String password);

  /// Removes the password for [profileId]. Succeeds when there was none.
  Future<void> delete(String profileId);

  /// Whether a password is stored for [profileId].
  ///
  /// This asks only whether an entry is present. It does not decrypt, so a
  /// `true` here does not promise that [read] will return a value.
  Future<bool> has(String profileId);
}

/// A [CredentialStore] backed by `flutter_secure_storage`.
final class SecureCredentialStore implements CredentialStore {
  /// Creates a store, optionally over an injected [storage] for tests.
  /// Creates a store, optionally over an injected [storage] for tests.
  new({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: _androidOptions,
            iOptions: _appleOptions,
            mOptions: _appleOptions,
          );

  /// `resetOnError` defaults to *true*, which erases every entry in the
  /// namespace the moment one of them fails to decrypt. That is a far bigger
  /// hammer than section 4.1 asks for -- it says wipe "the entry" -- and it
  /// would throw away every saved password because one went bad. The
  /// per-entry recovery in [read] replaces it.
  static const _androidOptions = AndroidOptions(resetOnError: false);

  /// `first_unlock` rather than `unlocked`, because a background transfer or
  /// a stream may need the password while the screen is locked.
  /// `_this_device` keeps the entry out of iCloud Keychain, so it is never
  /// carried to another device -- the same intent as the Android backup
  /// exclusions in `data_extraction_rules.xml`.
  static const _appleOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  final FlutterSecureStorage _storage;

  static final Logger _log = Logger('core.credentials');

  /// Namespaced so that a key cannot collide with another feature's entry.
  static String _key(String profileId) => 'smb_password.$profileId';

  @override
  Future<String?> read(String profileId) async {
    try {
      final password = await _storage.read(key: _key(profileId));
      if (password != null && password.isNotEmpty) {
        // Registering it means that if any code anywhere later logs this
        // string -- in an exception message, a `toString`, a trace -- the
        // redaction filter replaces it before the record is buffered.
        // Section 12 requires a test proving credentials cannot reach the
        // logs; this is what makes that hold for values read back from
        // storage rather than only for ones just typed in.
        secretRegistry.register(password);
      }
      return password;
    } on PlatformException catch (e) {
      // Section 4.1: "If decryption fails, wipe the entry and ask for the
      // password again; never crash."
      //
      // This is not a hypothetical. Keystore keys are not included in Android
      // backups, so a device-to-device transfer or a cloud restore can bring
      // back the *ciphertext* with no key left to decrypt it. The entry is
      // then permanently unreadable, and every later read fails the same way.
      // Deleting it is the only way out, and asking for the password again is
      // the only thing left to offer the user.
      //
      // The exception is logged without its message: the plugin includes the
      // key in it, and on some platforms the attempted value too.
      _log.warning(
        'secure entry for a saved server could not be decrypted '
        '(${e.code}); wiping it so the password can be re-entered',
      );
      await _deleteQuietly(profileId);
      return null;
    }
  }

  @override
  Future<void> write(String profileId, String password) async {
    if (password.isNotEmpty) secretRegistry.register(password);
    await _storage.write(key: _key(profileId), value: password);
  }

  @override
  Future<void> delete(String profileId) => _deleteQuietly(profileId);

  @override
  Future<bool> has(String profileId) async {
    try {
      return await _storage.containsKey(key: _key(profileId));
    } on PlatformException {
      // Presence is a question about the keystore, not about this entry's
      // contents, so a failure here says nothing useful. Reporting "no
      // password saved" is the answer that leads the user somewhere: it
      // prompts for one.
      return false;
    }
  }

  /// Deletes without letting a storage error become the caller's problem.
  ///
  /// Delete is already the recovery path for a broken entry. If it throws, the
  /// entry stays broken and the next read tries again; propagating would turn
  /// "could not clean up" into a crash during a save or a delete, which is
  /// what section 4.1 forbids.
  Future<void> _deleteQuietly(String profileId) async {
    try {
      await _storage.delete(key: _key(profileId));
    } on PlatformException catch (e) {
      _log.warning('could not remove a secure entry (${e.code})');
    }
  }
}

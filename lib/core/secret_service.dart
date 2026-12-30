/// Whether this Linux session has somewhere to keep a password.
library;

import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/credential_store.dart';

/// The Secret Service bus name, which every Linux keyring claims.
///
/// gnome-keyring, KWallet (through `org.kde.secretservicecompat`), KeePassXC
/// and the rest all answer on this one name. Asking for it is therefore the
/// portable question "is there a keyring here", rather than a check for any
/// particular desktop.
const secretServiceName = 'org.freedesktop.secrets';

/// Whether a Secret Service is available on the session bus.
///
/// **Why this exists at all.** `flutter_secure_storage_linux` throws
/// `LibsecretError` from C++ when there is no keyring, and nothing on the
/// Dart side can catch it: an uncaught C++ exception reaches `std::terminate`
/// and the process aborts. Observed, not theorised -- on a KDE session with
/// `Enabled=false` in `kwalletrc`, filling in the New server form and saving
/// killed the app outright:
///
///     terminate called after throwing an instance of 'LibsecretError'
///
/// Because the failure cannot be caught, it has to be *avoided*, which means
/// asking before calling. This is that question, over D-Bus, with no native
/// code of its own.
///
/// Returns false on any error. A session bus that cannot be reached is a
/// session with no keyring as far as this app is concerned, and the point of
/// the check is to stay alive.
Future<bool> hasSecretService({SecretServiceLookup? lookup}) async {
  if (!Platform.isLinux) return true;

  final ask = lookup ?? _askTheSessionBus;
  try {
    return secretServiceAvailable(await ask());
  } on Object catch (error) {
    Logger('core.credentials')
        .warning('could not reach the session bus (${error.runtimeType})');
    return false;
  }
}

/// What the session bus says about the Secret Service name.
typedef SecretServiceNames = ({bool owned, List<String> activatable});

/// Asks the bus. Injectable so the decision below can be tested without one.
typedef SecretServiceLookup = Future<SecretServiceNames> Function();

/// Whether [names] means a keyring is available.
///
/// Split out from the D-Bus call so it can be tested: a test cannot conjure a
/// session bus, but this is where the decision actually lives, and getting it
/// wrong is silent -- the app simply stops saving passwords on a machine that
/// could have saved them.
bool secretServiceAvailable(SecretServiceNames names) {
  // Ownership alone is **not** enough, and this is the case that matters on
  // an ordinary GNOME session: a keyring is usually D-Bus activated, so
  // nobody owns the name until something asks for it. Checking only
  // `NameHasOwner` would report "no keyring" at start-up on a machine with a
  // perfectly good one, and the user would quietly lose saved passwords.
  if (names.owned) return true;
  return names.activatable.contains(secretServiceName);
}

Future<SecretServiceNames> _askTheSessionBus() async {
  final client = DBusClient.session();
  try {
    return (
      owned: await client.nameHasOwner(secretServiceName),
      activatable: await client.listActivatableNames(),
    );
  } finally {
    await client.close();
  }
}

/// The store to use when the session has no keyring.
///
/// It keeps nothing. Section 5 says credentials live in the platform's secure
/// storage and nowhere else, so with no secure storage the honest answer is
/// to hold no password at all -- not to invent a file, which would put a
/// plaintext credential on disk precisely on the systems least able to
/// protect it.
///
/// What the user loses is saved passwords, not the app: servers still save,
/// guest shares still work, and an authenticated share asks for the password
/// each time. [UnavailableCredentialStore.reason] is what the UI shows to
/// explain why, and [remember] is where the answer to the prompt is held --
/// in memory, for this run only (QD-12).
final class UnavailableCredentialStore implements CredentialStore {
  /// Creates the store.
  new();

  /// Passwords the user typed at a prompt, for this process only.
  ///
  /// Never written anywhere. They are not "saved passwords": [has] does not
  /// see them, so the server form does not claim one is stored.
  final Map<String, String> _session = <String, String>{};

  /// Why nothing can be saved, for the UI to show.
  static const reason =
      'No keyring is running, so passwords cannot be saved. Install or '
      'enable one (GNOME Keyring, or KWallet with its Secret Service '
      'compatibility) and SambaGo will remember them again.';

  static final _log = Logger('core.credentials');

  /// Holds [password] for [profileId] until the process ends.
  void remember(String profileId, String password) =>
      _session[profileId] = password;

  @override
  Future<String?> read(String profileId) async => _session[profileId];

  @override
  Future<bool> has(String profileId) async => false;

  @override
  Future<void> write(String profileId, String password) async {
    // Deliberately silent about the value, loud about the fact. Section 5
    // forbids a credential reaching a log, and this line is one a user may
    // well export with their diagnostics.
    _log.warning('no keyring: the password for a server was not saved');
  }

  @override
  Future<void> delete(String profileId) async => _session.remove(profileId);
}

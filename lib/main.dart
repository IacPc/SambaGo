/// Entry point for the Android and iOS app.
library;

import 'dart:async' show unawaited;

import 'package:flutter/services.dart'
    show SystemChrome, SystemUiMode, SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:samba_go/app/app.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/core/licenses.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/secret_service.dart';
import 'package:samba_go/features/settings/application/settings_store.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_providers.dart';

Future<void> main() async {
  // Redaction is installed first so that nothing logged during start-up can
  // leak a credential before the filter is in place (section 5).
  appLog.install(verbosity: _defaultVerbosity, onRecord: _printInDebugMode);

  // Section 6.1: targeting SDK 36 means edge-to-edge cannot be opted out of
  // on Android 16, so the app asks for it everywhere rather than being given
  // it on some devices and not others. Every screen handles its own insets.
  // Transparent system bars with `systemNavigationBarContrastEnforced` left
  // on lets the platform draw a scrim only where it is actually needed.
  WidgetsFlutterBinding.ensureInitialized();

  // libmpv is loaded here rather than on the first play, because
  // `MediaKit.ensureInitialized` must run before any `Player` is constructed
  // and the in-app player can be reached from several places (a tap in the
  // browser, the fallback when no external player is installed). Loading a
  // shared library at start-up costs a few milliseconds; getting the order
  // wrong throws from native code with no useful Dart stack.
  MediaKit.ensureInitialized();

  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  // libsmb2 is LGPL-2.1 and carries a statically linked OpenSSL. Flutter's
  // licence page does not list either, so the app adds them itself.
  registerNativeLicenses();
  // Loads the date-symbol tables `intl` needs. Done here rather than relied
  // on from `flutter_localizations`, which only registers the active locale.
  Formatters.ensureInitialized();

  // Resolves where thumbnails are cached. Awaited, and before the first
  // frame, so the store can be a synchronous provider: a grid builds its
  // first tiles in the same frame the listing arrives in, and an async
  // provider there would flash every tile's placeholder.
  await initialiseThumbnailDirectory();

  // Section 8's verbose logging, applied at start-up as well as when it is
  // switched: the setting exists so that a user can reproduce a problem and
  // then export the log, which means it has to be on from the first line.
  await applyStoredVerbosity();

  // Asked once, before anything can save a password. On Linux without a
  // keyring, `flutter_secure_storage` aborts the process from C++ -- an
  // uncaught `LibsecretError` reaching std::terminate, which no Dart
  // try/catch can intercept -- so the call must be avoided rather than
  // guarded. Everywhere else this is a constant true and costs nothing.
  final keyring = await hasSecretService();
  if (!keyring) {
    Logger(
      'core.credentials',
    ).warning('no Secret Service on this session; passwords will not be saved');
  }

  runApp(
    ProviderScope(
      overrides: [
        if (!keyring)
          credentialStoreProvider.overrideWithValue(
            const UnavailableCredentialStore(),
          ),
      ],
      child: const SambaGoApp(),
    ),
  );
}

/// Verbose tracing in debug builds, warnings only in release.
///
/// Section 5 allows a verbose SMB and HTTP trace in debug builds only, because
/// it logs full remote paths.
LogVerbosity get _defaultVerbosity {
  var verbosity = LogVerbosity.quiet;
  assert(() {
    verbosity = LogVerbosity.verbose;
    return true;
  }(), 'sets the debug verbosity');
  return verbosity;
}

/// Prints a record in debug builds; does nothing in release.
void _printInDebugMode(RedactedLogRecord record) {
  assert(() {
    debugPrint(record.toString());
    return true;
  }(), 'prints in debug builds only');
}

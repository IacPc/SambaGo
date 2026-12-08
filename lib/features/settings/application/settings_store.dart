/// Reads and writes section 8's settings.
library;

import 'package:logging/logging.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists [AppSettings] in `shared_preferences`.
///
/// Preferences rather than the database, for the same reason as
/// `DestinationPreference`: the transfer service's isolate reads some of these
/// before it has a database, and they are settings rather than app data. The
/// keys are namespaced so that a future migration can find them.
///
/// Every read is defensive. A value written by a newer build, or corrupted,
/// falls back to the default rather than throwing: a settings file that
/// cannot be parsed must not stop the app from starting.
final class SettingsStore {
  /// Creates a store.
  ///
  /// [preferences] is injected by tests; production reads the singleton.
  new({Future<SharedPreferences>? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance();

  final Future<SharedPreferences> _preferences;

  static final _log = Logger('settings');

  static const _openAction = 'settings.open_action';
  static const _cacheSize = 'settings.cache_size_bytes';
  static const _concurrency = 'settings.transfer_concurrency';
  static const _hidden = 'settings.show_hidden';
  static const _thumbnails = 'settings.thumbnails';
  static const _signing = 'settings.signing_required';
  static const _encryption = 'settings.encryption_preferred';
  static const _verbose = 'settings.verbose_logging';

  /// Everything, with defaults for anything absent or unreadable.
  Future<AppSettings> read() async {
    final prefs = await _preferences;
    const defaults = AppSettings();

    return AppSettings(
      defaultOpenAction:
          _enum(prefs, _openAction, DefaultOpenAction.fromWire) ??
          defaults.defaultOpenAction,
      cacheSizeBytes:
          _oneOf(prefs, _cacheSize, AppSettings.cacheSizeChoices) ??
          defaults.cacheSizeBytes,
      transferConcurrency:
          _oneOf(prefs, _concurrency, AppSettings.concurrencyChoices) ??
          defaults.transferConcurrency,
      showHiddenFiles: _bool(prefs, _hidden) ?? defaults.showHiddenFiles,
      thumbnails:
          _enum(prefs, _thumbnails, ThumbnailPolicy.fromWire) ??
          defaults.thumbnails,
      signingRequired: _bool(prefs, _signing) ?? defaults.signingRequired,
      encryptionPreferred:
          _bool(prefs, _encryption) ?? defaults.encryptionPreferred,
      verboseLogging: _bool(prefs, _verbose) ?? defaults.verboseLogging,
    );
  }

  /// Writes [settings], replacing everything.
  Future<void> write(AppSettings settings) async {
    final prefs = await _preferences;
    await prefs.setString(_openAction, settings.defaultOpenAction.wireName);
    await prefs.setInt(_cacheSize, settings.cacheSizeBytes);
    await prefs.setInt(_concurrency, settings.transferConcurrency);
    await prefs.setBool(_hidden, settings.showHiddenFiles);
    await prefs.setString(_thumbnails, settings.thumbnails.wireName);
    await prefs.setBool(_signing, settings.signingRequired);
    await prefs.setBool(_encryption, settings.encryptionPreferred);
    await prefs.setBool(_verbose, settings.verboseLogging);
  }

  /// Forgets every setting, so the next read returns the defaults.
  Future<void> clear() async {
    final prefs = await _preferences;
    for (final key in const [
      _openAction,
      _cacheSize,
      _concurrency,
      _hidden,
      _thumbnails,
      _signing,
      _encryption,
      _verbose,
    ]) {
      await prefs.remove(key);
    }
  }

  T? _enum<T>(SharedPreferences prefs, String key, T? Function(String) parse) {
    final raw = _string(prefs, key);
    if (raw == null) return null;
    final parsed = parse(raw);
    if (parsed == null) {
      // A value a newer build wrote. The key is left alone rather than
      // rewritten with this build's default, so downgrading and upgrading
      // again does not silently lose the choice.
      _log.info('ignoring an unknown value for $key');
    }
    return parsed;
  }

  /// An int, but only when it is one of [allowed].
  ///
  /// A stored cache size of zero or two terabytes is not a preference, it is
  /// a bug or a tampered file, and honouring it would break the cache.
  int? _oneOf(SharedPreferences prefs, String key, List<int> allowed) {
    final value = _int(prefs, key);
    if (value == null) return null;
    if (!allowed.contains(value)) {
      _log.info('ignoring an out-of-range value for $key');
      return null;
    }
    return value;
  }

  // The three readers below each swallow a type mismatch. `getString` on a
  // key holding an int throws, and a settings file written by a different
  // version of this app is exactly where that happens.
  String? _string(SharedPreferences prefs, String key) {
    try {
      return prefs.getString(key);
    } on Object {
      _log.warning('$key is not a string');
      return null;
    }
  }

  int? _int(SharedPreferences prefs, String key) {
    try {
      return prefs.getInt(key);
    } on Object {
      _log.warning('$key is not an int');
      return null;
    }
  }

  bool? _bool(SharedPreferences prefs, String key) {
    try {
      return prefs.getBool(key);
    } on Object {
      _log.warning('$key is not a bool');
      return null;
    }
  }
}

/// Reads the stored verbosity and applies it, before any provider exists.
///
/// Called from `main`. A provider would be the natural home, but nothing
/// watches the settings controller until the first frame builds, and the lines
/// worth having in a bug report are the ones from start-up: the SMB pool
/// opening, the database migrating, the licences registering.
Future<void> applyStoredVerbosity() async {
  final settings = await SettingsStore().read();
  applyVerbosity(verbose: settings.verboseLogging);
}

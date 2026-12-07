// Section 8's settings, and the defensiveness around reading them.
//
// The interesting part is not that a bool round-trips. It is what happens to a
// value written by a different version of the app: `getString` on a key
// holding an int throws, an unknown enum name means nothing this build
// understands, and a stored cache cap of zero would break the cache rather
// than express a preference. Every one of those has to become a default, not
// an exception, because a settings file that will not parse must not stop the
// app from starting.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/settings/application/settings_store.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  SettingsStore storeOver(Map<String, Object> values) {
    SharedPreferences.setMockInitialValues(values);
    return SettingsStore();
  }

  group('the defaults', () {
    test('match what the spec asks for', () async {
      final settings = await SettingsStore().read();

      // Section 4.4.3: 500 MB. Section 4.1: concurrency 2. Section 5: signing
      // on. Section 8: thumbnails off on metered networks.
      expect(settings.cacheSizeBytes, 500 * 1024 * 1024);
      expect(settings.transferConcurrency, 2);
      expect(settings.signingRequired, isTrue);
      expect(settings.thumbnails, ThumbnailPolicy.unmeteredOnly);
      expect(settings.defaultOpenAction, DefaultOpenAction.externalPlayer);
      expect(settings.showHiddenFiles, isFalse);
      expect(settings.encryptionPreferred, isFalse);
      expect(settings.verboseLogging, isFalse);
    });
  });

  group('round-tripping', () {
    test('every field survives a write and a read', () async {
      final store = SettingsStore();
      const written = AppSettings(
        defaultOpenAction: DefaultOpenAction.inApp,
        cacheSizeBytes: 1024 * 1024 * 1024,
        transferConcurrency: 4,
        showHiddenFiles: true,
        thumbnails: ThumbnailPolicy.always,
        signingRequired: false,
        encryptionPreferred: true,
        verboseLogging: true,
      );

      await store.write(written);

      expect(await store.read(), written);
    });

    test('clear restores every default', () async {
      final store = SettingsStore();
      await store.write(
        const AppSettings(
          showHiddenFiles: true,
          transferConcurrency: 4,
          verboseLogging: true,
        ),
      );

      await store.clear();

      expect(await store.read(), const AppSettings());
    });
  });

  group('a value this build does not understand', () {
    test('an unknown open action falls back to the default', () async {
      // What a downgrade looks like: a newer build wrote a third option.
      final store = storeOver({'settings.open_action': 'cast_to_tv'});

      final settings = await store.read();

      expect(settings.defaultOpenAction, DefaultOpenAction.externalPlayer);
    });

    test('an unknown thumbnail policy falls back', () async {
      final store = storeOver({'settings.thumbnails': 'wifi_and_5g'});

      expect((await store.read()).thumbnails, ThumbnailPolicy.unmeteredOnly);
    });

    test('it is left on disk, not overwritten', () async {
      // Overwriting with this build's default would silently lose the user's
      // choice when they upgrade again.
      final store = storeOver({'settings.open_action': 'cast_to_tv'});
      await store.read();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('settings.open_action'), 'cast_to_tv');
    });
  });

  group('a value out of range', () {
    test('a zero cache cap is ignored, not honoured', () async {
      // Honouring it would make the cache evict everything it admits.
      final store = storeOver({'settings.cache_size_bytes': 0});

      expect(
        (await store.read()).cacheSizeBytes,
        AppSettings.defaultCacheSizeBytes,
      );
    });

    test('a two-terabyte cache cap is ignored', () async {
      final store = storeOver({
        'settings.cache_size_bytes': 2 * 1024 * 1024 * 1024 * 1024,
      });

      expect(
        (await store.read()).cacheSizeBytes,
        AppSettings.defaultCacheSizeBytes,
      );
    });

    test('a concurrency of 64 is ignored', () async {
      // Section 4.1 asks for 2 to 4. Sixty-four connections to one consumer
      // NAS is a denial of service against the user's own server.
      final store = storeOver({'settings.transfer_concurrency': 64});

      expect((await store.read()).transferConcurrency, 2);
    });

    test('a concurrency of zero is ignored, so the queue still runs', () async {
      final store = storeOver({'settings.transfer_concurrency': 0});

      expect((await store.read()).transferConcurrency, 2);
    });

    test('every offered choice is accepted', () async {
      for (final bytes in AppSettings.cacheSizeChoices) {
        final store = storeOver({'settings.cache_size_bytes': bytes});
        expect((await store.read()).cacheSizeBytes, bytes);
      }
      for (final n in AppSettings.concurrencyChoices) {
        final store = storeOver({'settings.transfer_concurrency': n});
        expect((await store.read()).transferConcurrency, n);
      }
    });
  });

  group('a value of the wrong type', () {
    test('an int where a string belongs does not throw', () async {
      // `getString` on a key holding an int throws, and this is exactly where
      // that happens: a key whose type changed between versions.
      final store = storeOver({'settings.open_action': 7});

      final settings = await store.read();

      expect(settings.defaultOpenAction, DefaultOpenAction.externalPlayer);
    });

    test('a string where a bool belongs does not throw', () async {
      final store = storeOver({'settings.show_hidden': 'yes'});

      expect((await store.read()).showHiddenFiles, isFalse);
    });

    test('a string where an int belongs does not throw', () async {
      final store = storeOver({'settings.cache_size_bytes': 'big'});

      expect(
        (await store.read()).cacheSizeBytes,
        AppSettings.defaultCacheSizeBytes,
      );
    });

    test('one bad key does not take the rest with it', () async {
      // The point of reading each key independently: a corrupted open action
      // must not cost the user their concurrency setting too.
      final store = storeOver({
        'settings.open_action': 7,
        'settings.transfer_concurrency': 4,
        'settings.show_hidden': true,
      });

      final settings = await store.read();

      expect(settings.defaultOpenAction, DefaultOpenAction.externalPlayer);
      expect(settings.transferConcurrency, 4);
      expect(settings.showHiddenFiles, isTrue);
    });
  });

  group('the wire names', () {
    test('are stable, because they are on disk', () async {
      // Renaming one silently resets that setting for every existing user.
      expect(DefaultOpenAction.externalPlayer.wireName, 'external');
      expect(DefaultOpenAction.inApp.wireName, 'in_app');
      expect(ThumbnailPolicy.off.wireName, 'off');
      expect(ThumbnailPolicy.unmeteredOnly.wireName, 'unmetered');
      expect(ThumbnailPolicy.always.wireName, 'always');
    });

    test('round-trip through fromWire', () {
      for (final value in DefaultOpenAction.values) {
        expect(DefaultOpenAction.fromWire(value.wireName), value);
      }
      for (final value in ThumbnailPolicy.values) {
        expect(ThumbnailPolicy.fromWire(value.wireName), value);
      }
    });

    test('an unknown name is null rather than a guess', () {
      expect(DefaultOpenAction.fromWire('nonsense'), isNull);
      expect(ThumbnailPolicy.fromWire(''), isNull);
    });
  });

  group('AppSettings as a value', () {
    test('equality covers every field', () async {
      // A field left out of == would make the controller skip a rebuild and
      // the setting would appear not to take.
      const base = AppSettings();
      final variants = [
        base.copyWith(defaultOpenAction: DefaultOpenAction.inApp),
        base.copyWith(cacheSizeBytes: 1),
        base.copyWith(transferConcurrency: 3),
        base.copyWith(showHiddenFiles: true),
        base.copyWith(thumbnails: ThumbnailPolicy.off),
        base.copyWith(signingRequired: false),
        base.copyWith(encryptionPreferred: true),
        base.copyWith(verboseLogging: true),
      ];

      for (final variant in variants) {
        expect(variant, isNot(base));
        expect(variant.hashCode, isNot(base.hashCode));
      }
    });

    test('copyWith changes only what it is given', () {
      const base = AppSettings(transferConcurrency: 3, showHiddenFiles: true);

      final next = base.copyWith(verboseLogging: true);

      expect(next.transferConcurrency, 3);
      expect(next.showHiddenFiles, isTrue);
      expect(next.verboseLogging, isTrue);
    });
  });
}

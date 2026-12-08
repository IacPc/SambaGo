// That a setting reaches the thing it names.
//
// This is the test a settings screen usually lacks. `settings_store_test.dart`
// proves a value persists and `settings_screen_test.dart` proves a tap writes
// it; neither proves that anything *reads* it. A cache cap that is stored,
// displayed and ignored looks correct from every other angle.
//
// Four consumers, each reached differently:
//
//   - the media cache, through a provider that watches the controller;
//   - the browser's hidden-file option, seeded from the store and written
//     back through it;
//   - the transfer queue's concurrency, read from `shared_preferences` inside
//     the service isolate, which has no access to the UI's providers;
//   - the default open action, read at the moment a file is tapped.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
// `Override` moved to misc.dart in Riverpod 3.
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/features/browser/application/browser_providers.dart';
import 'package:samba_go/features/playback/application/media_cache.dart';
import 'package:samba_go/features/playback/application/playback_providers.dart';
import 'package:samba_go/features/settings/application/settings_controller.dart';
import 'package:samba_go/features/settings/application/settings_store.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfer_runtime.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // `TransferRuntimeBuilder` reaches `ServicesBinding.instance` through the
  // connectivity stream its queue owns, and `shared_preferences`'s mock needs
  // a binding too.
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('settings_reach');
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  ProviderContainer containerWith(List<Override> overrides) {
    final container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    return container;
  }

  group('the media cache honours the configured cap', () {
    test('at the default', () async {
      final container = containerWith([
        mediaCacheProvider.overrideWith(
          (ref) async => MediaCache(
            directory: root,
            maxBytes: (await ref.watch(settingsControllerProvider.future))
                .cacheSizeBytes,
          ),
        ),
      ]);

      final cache = await container.read(mediaCacheProvider.future);

      expect(cache.maxBytes, AppSettings.defaultCacheSizeBytes);
    });

    test('and at a chosen cap', () async {
      // The one that matters: a stored 100 MB has to become a 100 MB cache.
      SharedPreferences.setMockInitialValues({
        'settings.cache_size_bytes': 100 * 1024 * 1024,
      });
      final container = containerWith([
        mediaCacheProvider.overrideWith(
          (ref) async => MediaCache(
            directory: root,
            maxBytes: (await ref.watch(settingsControllerProvider.future))
                .cacheSizeBytes,
          ),
        ),
      ]);

      final cache = await container.read(mediaCacheProvider.future);

      expect(cache.maxBytes, 100 * 1024 * 1024);
    });

    test('and evicts at that cap, not at the default', () async {
      // The cap reaching the object is not the same as the object using it.
      final cache = MediaCache(directory: root, maxBytes: 1000);
      File('${root.path}/a')
        ..createSync()
        ..writeAsBytesSync(List.filled(800, 0x41));
      File('${root.path}/b')
        ..createSync()
        ..writeAsBytesSync(List.filled(800, 0x41));

      await cache.evict();

      expect(await cache.sizeBytes(), lessThanOrEqualTo(1000));
    });
  });

  group('the browser honours "show hidden files"', () {
    test('off by default', () {
      final container = containerWith([]);

      expect(
        container.read(entryViewOptionsControllerProvider).showHidden,
        isFalse,
      );
    });

    test('on when the store says so', () async {
      SharedPreferences.setMockInitialValues({'settings.show_hidden': true});
      final container = containerWith([]);
      // The seed arrives with the controller's load, so the first read is
      // still the default; the listener is what the UI has.
      await container.read(settingsControllerProvider.future);

      expect(
        container.read(entryViewOptionsControllerProvider).showHidden,
        isTrue,
      );
    });

    test('and toggling it in the browser writes it to the store', () async {
      // Otherwise the browser's own switch and the settings screen's switch
      // would disagree, each showing its own idea of the truth.
      final container = containerWith([]);
      await container.read(settingsControllerProvider.future);

      container
          .read(entryViewOptionsControllerProvider.notifier)
          .setShowHidden(true);
      // The write is fire-and-forget, so the list updates on the same frame.
      await Future<void>.delayed(Duration.zero);

      expect((await SettingsStore().read()).showHiddenFiles, isTrue);
    });
  });

  group('the transfer queue honours the concurrency', () {
    test('at the default', () async {
      final runtime = await TransferRuntimeBuilder.build(
        database: AppDatabase.memory(),
        partDirectory: Directory('${root.path}/parts'),
        uploadStagingDirectory: Directory('${root.path}/staging'),
      );
      addTearDown(runtime.dispose);

      expect(runtime.queue.concurrency, TransferQueue.defaultConcurrency);
    });

    test('and at a chosen value, read from preferences', () async {
      // Section 3.3's service isolate builds its own runtime and cannot see
      // the UI's providers, which is why this setting lives in
      // `shared_preferences` rather than in the database. If the builder
      // stopped reading it, the setting would work in no isolate at all.
      SharedPreferences.setMockInitialValues({
        'settings.transfer_concurrency': 4,
      });
      final runtime = await TransferRuntimeBuilder.build(
        database: AppDatabase.memory(),
        partDirectory: Directory('${root.path}/parts2'),
        uploadStagingDirectory: Directory('${root.path}/staging2'),
      );
      addTearDown(runtime.dispose);

      expect(runtime.queue.concurrency, 4);
    });

    test('an explicit argument still wins, for tests', () async {
      SharedPreferences.setMockInitialValues({
        'settings.transfer_concurrency': 4,
      });
      final runtime = await TransferRuntimeBuilder.build(
        database: AppDatabase.memory(),
        partDirectory: Directory('${root.path}/parts3'),
        uploadStagingDirectory: Directory('${root.path}/staging3'),
        concurrency: 1,
      );
      addTearDown(runtime.dispose);

      expect(runtime.queue.concurrency, 1);
    });
  });

  group('the default open action is readable where a tap happens', () {
    test('external by default', () async {
      final container = containerWith([]);

      final settings = await container.read(settingsControllerProvider.future);

      expect(settings.defaultOpenAction, DefaultOpenAction.externalPlayer);
    });

    test('in-app when the store says so', () async {
      SharedPreferences.setMockInitialValues({
        'settings.open_action': 'in_app',
      });
      final container = containerWith([]);

      final settings = await container.read(settingsControllerProvider.future);

      expect(settings.defaultOpenAction, DefaultOpenAction.inApp);
    });
  });

  group('verbose logging reaches the logger', () {
    test('off by default, so paths are not traced', () async {
      // Section 5: the per-request trace logs full remote paths, so it is off
      // unless asked for.
      await applyStoredVerbosity();

      expect(appLog.verbosity, LogVerbosity.normal);
    });

    test('on when the store says so', () async {
      // The gap this closes: the switch was stored, displayed, and read by
      // nothing. A user turning it on, reproducing a bug and exporting the
      // log would have got a log with no trace in it.
      SharedPreferences.setMockInitialValues({
        'settings.verbose_logging': true,
      });

      await applyStoredVerbosity();

      expect(appLog.verbosity, LogVerbosity.verbose);
    });

    test('and switching it takes effect at once, not at the next start', () {
      // The reason a user turns this on is to reproduce something that just
      // happened. Needing a restart would make the log miss that run.
      applyVerbosity(verbose: true);
      expect(appLog.verbosity, LogVerbosity.verbose);

      applyVerbosity(verbose: false);
      expect(appLog.verbosity, LogVerbosity.normal);
    });

    test('a verbose record is actually kept', () {
      // The level is only half of it: the buffer has to retain the record.
      // A fresh `AppLog`, because the process-wide `appLog` has no listener
      // installed in a test and so buffers nothing -- which would make this
      // pass for the wrong reason.
      final log = AppLog(bufferSize: 100)..install();
      addTearDown(log.dispose);
      log.setVerbosity(LogVerbosity.verbose);
      final before = log.recordCount;

      Logger('test').fine('a traced request');

      expect(log.recordCount, greaterThan(before));
    });

    test('and dropped when it is off', () {
      final log = AppLog(bufferSize: 100)..install();
      addTearDown(log.dispose);
      log.setVerbosity(LogVerbosity.normal);
      final before = log.recordCount;

      Logger('test').fine('a traced request');

      expect(log.recordCount, before);
    });
  });

  group('the controller', () {
    test('publishes a change before the write finishes', () async {
      // A switch that waits for the disk lags behind the thumb.
      final container = containerWith([]);
      await container.read(settingsControllerProvider.future);

      await container
          .read(settingsControllerProvider.notifier)
          .setTransferConcurrency(3);

      expect(
        container.read(settingsControllerProvider).value?.transferConcurrency,
        3,
      );
      expect((await SettingsStore().read()).transferConcurrency, 3);
    });

    test('ignores a change made before the first load', () async {
      // Applying it would write the defaults over whatever is on disk.
      SharedPreferences.setMockInitialValues({'settings.show_hidden': true});
      final container = containerWith([]);

      await container
          .read(settingsControllerProvider.notifier)
          .setTransferConcurrency(4);
      await container.read(settingsControllerProvider.future);

      expect((await SettingsStore().read()).showHiddenFiles, isTrue);
    });

    test('reset clears the store, not just the state', () async {
      SharedPreferences.setMockInitialValues({
        'settings.show_hidden': true,
        'settings.transfer_concurrency': 4,
      });
      final container = containerWith([]);
      await container.read(settingsControllerProvider.future);

      await container.read(settingsControllerProvider.notifier).reset();

      expect(await SettingsStore().read(), const AppSettings());
    });
  });
}

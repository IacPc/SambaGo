// Section 8's settings screen, and -- more to the point -- that changing a
// setting there actually reaches the thing it names.
//
// A settings screen full of switches that persist nothing is the classic way
// this goes wrong, and nothing but a test like this notices: each toggle
// writes, so the UI looks right either way.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/settings/application/settings_store.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/settings/ui/settings_screen.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/harness.dart';

void main() {
  final en = AppL10nEn();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) async {
    await pumpApp(
      tester,
      const SettingsScreen(),
      locale: locale,
      // Tall, so that the SMB and diagnostics groups are reachable without a
      // scroll in every test that touches them.
      surface: const Size(500, 2400),
    );
    await tester.pumpAndSettle();
  }

  /// What is on disk now.
  Future<AppSettings> stored() => SettingsStore().read();

  /// Taps the switch inside the row titled [title].
  Future<void> toggle(WidgetTester tester, String title) async {
    final row = find.ancestor(
      of: find.text(title),
      matching: find.byType(SwitchListTile),
    );
    await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
  }

  group('what the screen shows', () {
    testWidgets('every group section 8 lists', (tester) async {
      await open(tester);

      for (final heading in [
        en.settingsPlayback,
        en.settingsBrowsing,
        en.settingsStorage,
        en.settingsTransfers,
        en.settingsSmb,
        en.settingsDiagnostics,
        en.settingsAbout,
      ]) {
        expect(find.text(heading), findsOneWidget, reason: heading);
      }
    });

    testWidgets('the defaults, as the spec sets them', (tester) async {
      await open(tester);

      // Signing on, hidden files off, 500 MB, two at a time.
      expect(find.text('500 MiB'), findsWidgets);
      expect(find.text(en.settingsThumbnailsUnmetered), findsWidgets);
      final signing = tester.widget<SwitchListTile>(
        find.ancestor(
          of: find.text(en.settingsSigning),
          matching: find.byType(SwitchListTile),
        ),
      );
      expect(signing.value, isTrue);
    });

    testWidgets('builds without a value, rather than throwing', (tester) async {
      // The load resolves in a microtask here, so the spinner is not
      // observable. What is observable, and what the loading branch exists
      // for, is that the first frame does not throw: without it the screen
      // would read `.value` on an `AsyncLoading` and take the app down on
      // every cold start.
      await pumpApp(tester, const SettingsScreen());
      await tester.pump();

      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsWidgets);
    });

    testWidgets('is translated', (tester) async {
      await open(tester, locale: const Locale('it'));

      expect(find.text('Impostazioni'), findsWidgets);
      expect(find.text('Riproduzione'), findsOneWidget);
    });
  });

  group('changing a setting persists it', () {
    testWidgets('show hidden files', (tester) async {
      await open(tester);

      await toggle(tester, en.settingsShowHidden);

      expect((await stored()).showHiddenFiles, isTrue);
    });

    testWidgets('require signing', (tester) async {
      await open(tester);

      await toggle(tester, en.settingsSigning);

      expect((await stored()).signingRequired, isFalse);
    });

    testWidgets('prefer encryption', (tester) async {
      await open(tester);

      await toggle(tester, en.settingsEncryption);

      expect((await stored()).encryptionPreferred, isTrue);
    });

    testWidgets('verbose logging', (tester) async {
      await open(tester);

      await toggle(tester, en.settingsVerboseLogging);

      expect((await stored()).verboseLogging, isTrue);
    });

    testWidgets('the default open action', (tester) async {
      await open(tester);

      await tester.tap(find.text(en.settingsOpenInApp));
      await tester.pumpAndSettle();

      expect((await stored()).defaultOpenAction, DefaultOpenAction.inApp);
    });

    testWidgets('the cache size', (tester) async {
      await open(tester);

      await tester.tap(find.byType(DropdownButton<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1.0 GiB').last);
      await tester.pumpAndSettle();

      expect((await stored()).cacheSizeBytes, 1024 * 1024 * 1024);
    });

    testWidgets('the transfer concurrency', (tester) async {
      await open(tester);

      await tester.tap(find.byType(DropdownButton<int>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('4').last);
      await tester.pumpAndSettle();

      expect((await stored()).transferConcurrency, 4);
    });

    testWidgets('the thumbnail policy', (tester) async {
      await open(tester);

      await tester.tap(find.byType(DropdownButton<ThumbnailPolicy>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.settingsThumbnailsAlways).last);
      await tester.pumpAndSettle();

      expect((await stored()).thumbnails, ThumbnailPolicy.always);
    });
  });

  group('the metered-data warning', () {
    testWidgets('is absent at the default', (tester) async {
      await open(tester);

      expect(find.text(en.settingsThumbnailsMeteredWarning), findsNothing);
    });

    testWidgets('appears when thumbnails are set to always', (tester) async {
      // Section 8 wants thumbnails off on metered networks by default.
      // Overriding that is the user's call; doing it unwarned is not.
      SharedPreferences.setMockInitialValues({'settings.thumbnails': 'always'});
      await open(tester);

      expect(find.text(en.settingsThumbnailsMeteredWarning), findsOneWidget);
    });
  });

  group('restoring the defaults', () {
    testWidgets('asks first', (tester) async {
      SharedPreferences.setMockInitialValues({'settings.show_hidden': true});
      await open(tester);

      await tester.tap(find.byIcon(Icons.restart_alt));
      await tester.pumpAndSettle();

      expect(find.text(en.settingsResetConfirm), findsOneWidget);
      // Nothing written yet.
      expect((await stored()).showHiddenFiles, isTrue);
    });

    testWidgets('cancelling changes nothing', (tester) async {
      SharedPreferences.setMockInitialValues({'settings.show_hidden': true});
      await open(tester);

      await tester.tap(find.byIcon(Icons.restart_alt));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.actionCancel));
      await tester.pumpAndSettle();

      expect((await stored()).showHiddenFiles, isTrue);
    });

    testWidgets('confirming clears every setting and says so', (tester) async {
      SharedPreferences.setMockInitialValues({
        'settings.show_hidden': true,
        'settings.transfer_concurrency': 4,
        'settings.verbose_logging': true,
      });
      await open(tester);

      await tester.tap(find.byIcon(Icons.restart_alt));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, en.settingsReset));
      await tester.pumpAndSettle();

      expect(await stored(), const AppSettings());
      expect(find.text(en.settingsResetDone), findsOneWidget);
    });
  });

  group('about and licences', () {
    testWidgets('the licence page is reachable', (tester) async {
      // Section 3.5: the bundled native libraries' licences have to be in
      // front of the user, and this row is the only way to them.
      await open(tester);

      expect(find.text(en.settingsLicenses), findsOneWidget);
    });

    testWidgets('"Export diagnostics" is there, with its promise', (
      tester,
    ) async {
      // Section 5: "Export diagnostics produces a redacted log". The subtitle
      // is the app telling the user a password is never in it, which is a
      // claim the export itself has to keep.
      await open(tester);

      expect(find.text(en.settingsExportDiagnostics), findsOneWidget);
      expect(find.text(en.settingsExportDiagnosticsDetail), findsOneWidget);
    });
  });
}

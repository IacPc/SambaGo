/// Shared plumbing for the tier-L (Linux desktop) integration tests.
///
/// These drive the real app: `SambaGoApp` inside a real `ProviderScope`, real
/// database (in a throwaway XDG directory, see `run_linux.sh`), real SMB
/// against the containers from `./test_server/up.sh`. Only the entry point's
/// start-up steps are repeated here, because `main()` itself calls
/// `runApp`, which a test cannot await.
///
/// There is no `skip:` anywhere in this directory. A test that cannot reach
/// the matrix FAILS (`requireMatrix`), so a green run means it ran.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart' show Text, TextFormField;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:logging/logging.dart';
import 'package:media_kit/media_kit.dart';
import 'package:samba_go/app/app.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/secret_service.dart';
import 'package:samba_go/features/settings/application/settings_store.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_providers.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

import '../../test/integration/matrix.dart';

export '../../test/integration/matrix.dart'
    show
        matrixHost,
        matrixPassword,
        matrixPort,
        matrixSignedPort,
        matrixUser,
        requireMatrix;

/// The English strings, so finders use the same text the screen does.
final AppL10n en = lookupAppL10n(const Locale('en'));

bool _started = false;

/// The one-time process start-up `main()` does, minus `runApp`.
Future<void> initialiseProcess() async {
  if (_started) return;
  _started = true;
  installAppLog();
  MediaKit.ensureInitialized();
  Formatters.ensureInitialized();
  await initialiseThumbnailDirectory();
  await applyStoredVerbosity();
}

/// What the real entry point decides about the keyring.
Future<bool> keyringPresent() => hasSecretService();

/// Starts the app, as a fresh process launch would.
///
/// [keyring] false installs the same [UnavailableCredentialStore] `main()`
/// installs when there is no Secret Service.
Future<ProviderContainer> launchApp(
  WidgetTester tester, {
  bool keyring = true,
  List<Override> extra = const [],
}) async {
  await initialiseProcess();
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.localeTestValue = const Locale('en');
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);

  final key = UniqueKey();
  await tester.pumpWidget(
    ProviderScope(
      key: key,
      overrides: [
        if (!keyring)
          credentialStoreProvider.overrideWithValue(
            const UnavailableCredentialStore(),
          ),
        ...extra,
      ],
      child: const SambaGoApp(),
    ),
  );
  await settle(tester);
  return ProviderScope.containerOf(tester.element(find.byType(SambaGoApp)));
}

/// Tears the app down (the nearest thing to closing the window), so a second
/// [launchApp] is a cold start over the same on-disk state.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 300));
}

/// Pumps until [finder] matches, or fails with [what] after [timeout].
///
/// Real time, not fake time: the integration binding runs real I/O.
Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 30),
  String? what,
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  final texts = find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .whereType<String>()
      .take(40)
      .toList();
  fail('timed out after ${timeout.inSeconds}s waiting for ${what ?? finder}; '
      'on screen: $texts');
}

/// Pumps until [finder] no longer matches.
Future<void> waitGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  final texts = find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .whereType<String>()
      .take(40)
      .toList();
  fail('timed out after ${timeout.inSeconds}s waiting for $finder to go; '
      'on screen: $texts');
}

/// A few frames and a beat of real time, for navigation and async providers.
Future<void> settle(WidgetTester tester, {int ms = 600}) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.tap(finder.first, warnIfMissed: false);
  await settle(tester, ms: 400);
}

/// Types [text] into the form field labelled [label].
Future<void> enterField(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field.first);
  await tester.enterText(field.first, text);
  await tester.pump(const Duration(milliseconds: 100));
}

/// Collects log records for assertions about what the app said.
final class LogTap {
  LogTap() {
    _sub = Logger.root.onRecord.listen((r) => lines.add(
      '${r.loggerName}: ${r.message}',
    ));
  }
  final List<String> lines = [];
  late final StreamSubscription<LogRecord> _sub;
  Future<void> close() => _sub.cancel();
  bool contains(String needle) => lines.any((l) => l.contains(needle));
}

/// Where a run's isolated app data lives (see run_linux.sh).
String get sandboxHome =>
    Platform.environment['QA_SANDBOX'] ?? '/tmp/samba_go_qa_unset';

void initBinding() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
}

// Section 4.1's two promises, as a user meets them: "Manual entry always
// works; discovery never auto-connects."
//
// Both are testable, and both are the kind of thing that quietly stops being
// true. A sheet that connects on tap would still look identical; so would one
// whose failure state is a dead end with no way to type an address.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/discovery/application/discovery_controller.dart';
import 'package:samba_go/features/discovery/domain/discovered_server.dart';
import 'package:samba_go/features/discovery/ui/discovery_sheet.dart';
import 'package:samba_go/features/servers/ui/server_form_screen.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:samba_go/smb/smb_repository.dart';

import '../../ui/harness.dart';
import '../discovery_controller_test.dart' show FakeBrowser;

void main() {
  final en = AppL10nEn();
  late FakeBrowser browser;

  setUp(() {
    browser = FakeBrowser();
  });

  DiscoveredServer server(String name, {String? host, int port = 445}) =>
      DiscoveredServer(name: name, host: host ?? '192.168.1.10', port: port);

  /// Settles the frame without waiting for animations to stop.
  ///
  /// `pumpAndSettle` cannot be used on this sheet: a browse in progress puts a
  /// `CircularProgressIndicator` on screen, that animates for ever, and so
  /// nothing ever settles. Fixed pumps, enough of them for the sheet's
  /// entrance transition.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Holds whatever the sheet popped.
  final picked = <DiscoveredServer?>[];

  /// Opens the sheet over a stub page.
  ///
  /// Awaited in full, rather than left running: `pumpApp` sets the surface
  /// size, and a `setSurfaceSize` interleaved with the test's own pumps is a
  /// "guarded function conflict".
  Future<void> openSheet(
    WidgetTester tester, {
    SessionFactory? sessions,
  }) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked.add(await DiscoverySheet.show(context)),
          child: const Text('open'),
        ),
      ),
      overrides: [serviceBrowserProvider.overrideWithValue(browser)],
      sessions: sessions,
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  group('what the sheet says before anything is found', () {
    testWidgets('it is looking, and says so', (tester) async {
      await openSheet(tester);

      expect(find.text(en.discoverySearching), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('the promise is on screen before the user taps', (
      tester,
    ) async {
      // "Nothing connects until you say so", where it can be read rather than
      // discovered.
      await openSheet(tester);

      expect(find.text(en.discoveryNeverConnects), findsOneWidget);
    });

    testWidgets('typing an address is offered from the start', (tester) async {
      await openSheet(tester);

      expect(find.text(en.discoveryAddManually), findsOneWidget);
    });
  });

  group('when servers answer', () {
    testWidgets('they are listed by name and address', (tester) async {
      await openSheet(tester);

      browser.emit([server('Living room NAS')]);
      await settle(tester);

      expect(find.text('Living room NAS'), findsOneWidget);
      expect(find.text('192.168.1.10'), findsOneWidget);
    });

    testWidgets('a non-default port is shown, not hidden', (tester) async {
      // A server on 1445 that looks identical to one on 445 would be saved
      // wrong, and the failure would look like the server being down.
      await openSheet(tester);

      browser.emit([server('Odd port', port: 1445)]);
      await settle(tester);

      expect(find.textContaining('1445'), findsOneWidget);
    });

    testWidgets('the spinner stays, because more may arrive', (tester) async {
      await openSheet(tester);

      browser.emit([server('Living room NAS')]);
      await settle(tester);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('tapping one returns it and does not connect', (tester) async {
      // The structural half of "never auto-connects": the sheet's result is a
      // value, and it has no session, no repository and no credentials to
      // connect with even if it wanted to.
      await openSheet(
        tester,
        sessions: (_) => throw StateError('the sheet must not connect'),
      );
      browser.emit([server('Living room NAS', host: '10.0.0.9')]);
      await settle(tester);

      await tester.tap(find.text('Living room NAS'));
      await settle(tester);

      expect(picked.single?.host, '10.0.0.9');
    });
  });

  group('when nothing answers', () {
    testWidgets('it says so, and says why that is normal', (tester) async {
      // Plenty of NAS boxes do not advertise. "None found" without that reads
      // as the app being broken.
      await openSheet(tester);
      await tester.pump(DiscoveryController.searchWindow);
      await settle(tester);

      expect(find.text(en.discoveryNothingFound), findsOneWidget);
      expect(find.text(en.discoveryNothingFoundDetail), findsOneWidget);
    });

    testWidgets('and offers to search again', (tester) async {
      await openSheet(tester);
      await tester.pump(DiscoveryController.searchWindow);
      await settle(tester);

      expect(find.text(en.discoveryAgain), findsOneWidget);

      await tester.tap(find.text(en.discoveryAgain));
      await settle(tester);

      expect(find.text(en.discoverySearching), findsOneWidget);
    });

    testWidgets('the spinner stops', (tester) async {
      await openSheet(tester);
      await tester.pump(DiscoveryController.searchWindow);
      await settle(tester);

      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('when the device cannot search at all', () {
    testWidgets('it says so without pretending it is still looking', (
      tester,
    ) async {
      await openSheet(tester);

      browser.fail(StateError('no multicast'));
      await settle(tester);

      expect(find.text(en.discoveryUnavailable), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('typing an address is still offered', (tester) async {
      // The other half of section 4.1: manual entry always works. A dead end
      // here would strand a user on a network where mDNS is blocked.
      await openSheet(tester);

      browser.fail(StateError('no multicast'));
      await settle(tester);

      expect(find.text(en.discoveryAddManually), findsOneWidget);
      expect(find.text(en.discoveryUnavailableDetail), findsOneWidget);
    });
  });

  group('the add-server form', () {
    testWidgets('offers to find servers', (tester) async {
      await pumpApp(
        tester,
        const ServerFormScreen(),
        overrides: [serviceBrowserProvider.overrideWithValue(browser)],
      );
      await settle(tester);

      expect(find.text(en.discoveryFind), findsOneWidget);
    });

    testWidgets('a chosen server fills the form in, and nothing more', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const ServerFormScreen(),
        overrides: [serviceBrowserProvider.overrideWithValue(browser)],
        surface: const Size(500, 1200),
      );
      await settle(tester);

      await tester.tap(find.text(en.discoveryFind));
      await settle(tester);
      browser.emit([
        server('Living room NAS', host: '192.168.1.44', port: 1445),
      ]);
      await settle(tester);
      await tester.tap(find.text('Living room NAS'));
      await settle(tester);

      // Host, port and the name typed in; the user is left in front of the
      // same form, with the password still to enter.
      expect(find.text('192.168.1.44'), findsOneWidget);
      expect(find.text('1445'), findsOneWidget);
      expect(find.text('Living room NAS'), findsOneWidget);
    });

    testWidgets('dismissing it changes nothing', (tester) async {
      await pumpApp(
        tester,
        const ServerFormScreen(),
        overrides: [serviceBrowserProvider.overrideWithValue(browser)],
        surface: const Size(500, 1200),
      );
      await settle(tester);

      await tester.tap(find.text(en.discoveryFind));
      await settle(tester);
      await tester.tap(find.text(en.discoveryAddManually));
      await settle(tester);

      expect(find.text(SmbTarget.defaultPort.toString()), findsOneWidget);
    });
  });
}

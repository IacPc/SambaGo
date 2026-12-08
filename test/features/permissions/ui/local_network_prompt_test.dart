// Section 6.4's flow as a user meets it, and the one thing that must never
// happen: a rationale or an error shown on a device where the permission does
// not exist. That is every device today, so a regression here would be a
// dialog in front of every user before every connection.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/permissions/application/local_network_controller.dart';
import 'package:samba_go/features/permissions/ui/local_network_prompt.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:samba_go/platform/local_network.g.dart';

import '../../ui/harness.dart';
import '../local_network_controller_test.dart' show FakeGate;

void main() {
  final en = AppL10nEn();
  late FakeGate gate;

  setUp(() {
    gate = FakeGate();
  });

  /// Runs the gate from a tappable button and records what it answered.
  Future<List<bool>> run(WidgetTester tester) async {
    final answers = <bool>[];
    await pumpApp(
      tester,
      Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () async => answers.add(
            await ensureLocalNetworkAccess(context: context, ref: ref),
          ),
          child: const Text('connect'),
        ),
      ),
      overrides: [localNetworkGateProvider.overrideWithValue(gate)],
    );
    await tester.tap(find.text('connect'));
    await tester.pumpAndSettle();
    return answers;
  }

  group('where the permission does not exist', () {
    testWidgets('nothing is shown and the connection proceeds', (tester) async {
      // Every device today. A dialog here would be in front of every user
      // before every connection, and no test of the granted path would catch
      // it.
      gate.current = LocalNetworkAccess.notRequired;

      final answers = await run(tester);

      expect(answers, [true]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(gate.requestCalls, 0);
    });
  });

  group('where it is granted', () {
    testWidgets('nothing is shown either', (tester) async {
      gate.current = LocalNetworkAccess.granted;

      final answers = await run(tester);

      expect(answers, [true]);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('the rationale, before the first connection', () {
    testWidgets('explains why, before Android asks', (tester) async {
      // Section 6.4 asks for this screen because Android shows its dialog
      // once. A user who refuses it for want of an explanation then has to be
      // sent to Settings, which is a far worse journey.
      gate.current = LocalNetworkAccess.denied;

      await run(tester);

      expect(find.text(en.localNetworkTitle), findsOneWidget);
      expect(find.text(en.localNetworkRationale), findsOneWidget);
      expect(gate.requestCalls, 0);
    });

    testWidgets('and says the app does not scan the network', (tester) async {
      // The question a cautious user actually has when an app asks to see
      // their network.
      gate.current = LocalNetworkAccess.denied;

      await run(tester);

      expect(find.text(en.localNetworkRationaleNote), findsOneWidget);
    });

    testWidgets('continuing asks the system', (tester) async {
      gate
        ..current = LocalNetworkAccess.denied
        ..afterRequest = LocalNetworkAccess.granted;

      final answers = await run(tester);
      await tester.tap(find.text(en.localNetworkContinue));
      await tester.pumpAndSettle();

      expect(gate.requestCalls, 1);
      expect(answers, [true]);
    });

    testWidgets('"Not now" asks nothing and does not connect', (tester) async {
      // Declining must not be punished with an error dialog: the user said
      // no on purpose and knows what they did.
      gate.current = LocalNetworkAccess.denied;

      final answers = await run(tester);
      await tester.tap(find.text(en.localNetworkNotNow));
      await tester.pumpAndSettle();

      expect(gate.requestCalls, 0);
      expect(answers, [false]);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a pending system dialog shows no error over the top', (
      tester,
    ) async {
      // The usual outcome: the platform fired the dialog and could not wait
      // for it. An error stacked on the system dialog would be noise, and the
      // next attempt succeeds once `refresh` sees the grant.
      gate.current = LocalNetworkAccess.denied;

      final answers = await run(tester);
      await tester.tap(find.text(en.localNetworkContinue));
      await tester.pumpAndSettle();

      expect(answers, [false]);
      expect(find.text(en.localNetworkDeniedTitle), findsNothing);
    });
  });

  group('the dedicated error', () {
    testWidgets('a permanent denial says so instead of failing to connect', (
      tester,
    ) async {
      // Section 6.4's "dedicated 'local network permission denied' error".
      // Without it the user sees a connection failure identical to the server
      // being switched off, and goes looking for the wrong problem.
      gate.current = LocalNetworkAccess.permanentlyDenied;

      final answers = await run(tester);

      expect(find.text(en.localNetworkDeniedTitle), findsOneWidget);
      expect(find.text(en.localNetworkPermanentBody), findsOneWidget);
      // The answer arrives when the dialog closes, which is the point: the
      // caller is held until the user has read the error, rather than being
      // told "no" while the explanation is still appearing.
      expect(answers, isEmpty);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(answers, [false]);
    });

    testWidgets('and offers Settings, which is the only way out', (
      tester,
    ) async {
      gate.current = LocalNetworkAccess.permanentlyDenied;

      await run(tester);
      await tester.tap(find.text(en.localNetworkOpenSettings));
      await tester.pumpAndSettle();

      expect(gate.settingsCalls, 1);
    });

    testWidgets('with the path written out as well as a button', (
      tester,
    ) async {
      // `openSettings` can fail on a cut-down build. A user told only "Open
      // Settings" who then lands nowhere has no way forward.
      gate.current = LocalNetworkAccess.permanentlyDenied;

      await run(tester);

      expect(find.text(en.localNetworkSettingsPath), findsOneWidget);
    });

    testWidgets('no rationale is shown first, because it would be a lie', (
      tester,
    ) async {
      // After a permanent denial, "Continue" would do nothing at all: Android
      // will not show its dialog again.
      gate.current = LocalNetworkAccess.permanentlyDenied;

      await run(tester);

      expect(find.text(en.localNetworkTitle), findsNothing);
      expect(gate.requestCalls, 0);
    });

    testWidgets('a denial that turns permanent on asking shows the error', (
      tester,
    ) async {
      // The second refusal: Android answers at once because it shows no
      // dialog, so the error can be shown immediately rather than on the next
      // attempt.
      gate
        ..current = LocalNetworkAccess.denied
        ..afterRequest = LocalNetworkAccess.permanentlyDenied;

      final answers = await run(tester);
      await tester.tap(find.text(en.localNetworkContinue));
      await tester.pumpAndSettle();

      expect(find.text(en.localNetworkDeniedTitle), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(answers, [false]);
    });
  });

  group('the state is re-read each time', () {
    testWidgets('a grant made in Settings takes effect on the next tap', (
      tester,
    ) async {
      // `ensureLocalNetworkAccess` refreshes before deciding, so a user who
      // goes to Settings and comes back does not have to restart the app.
      gate.current = LocalNetworkAccess.permanentlyDenied;
      final answers = <bool>[];
      await pumpApp(
        tester,
        Consumer(
          builder: (context, ref, _) => TextButton(
            onPressed: () async => answers.add(
              await ensureLocalNetworkAccess(context: context, ref: ref),
            ),
            child: const Text('connect'),
          ),
        ),
        overrides: [localNetworkGateProvider.overrideWithValue(gate)],
      );
      await tester.tap(find.text('connect'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(en.localNetworkOpenSettings));
      await tester.pumpAndSettle();

      gate.current = LocalNetworkAccess.granted;
      await tester.tap(find.text('connect'));
      await tester.pumpAndSettle();

      expect(answers, [false, true]);
    });
  });
}

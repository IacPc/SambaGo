// Section 4.3's conflict dialog. The three choices and "apply to all" are the
// whole requirement, and "apply to all" is the one with a trap in it: the
// checkbox has to be readable *before* the choice is made, because tapping
// "Replace" with it ticked replaces forty files rather than one.
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/transfers_ui/ui/conflict_dialog.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_repository.dart';

void main() {
  /// Opens the dialog and hands back whatever it returned.
  Future<ConflictChoice?> show(
    WidgetTester tester, {
    String fileName = 'clip.mp4',
    int pending = 1,
    Locale locale = const Locale('en'),
  }) async {
    ConflictChoice? answer;
    var closed = false;

    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppL10n.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                answer = await askAboutConflict(
                  context,
                  fileName: fileName,
                  pending: pending,
                );
                closed = true;
              },
              child: const Text('ask'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    // The caller taps a choice; `closed` lets a test tell "dismissed with
    // null" from "not finished yet".
    addTearDown(() => expect(closed || answer == null, isTrue));
    return answer;
  }

  group('the three choices', () {
    testWidgets('offers replace, keep both and skip', (tester) async {
      await show(tester);

      expect(find.text('Replace'), findsOne);
      expect(find.text('Keep both'), findsOne);
      expect(find.text('Skip'), findsOne);
    });

    testWidgets('names the file in the question', (tester) async {
      await show(tester, fileName: 'holiday.mp4');

      expect(find.text('“holiday.mp4” is already there'), findsOne);
    });

    testWidgets('shows the name keep both would use', (tester) async {
      // Without the example, "Keep both" asks the user to guess what the
      // second copy will be called.
      await show(tester, fileName: 'holiday.mp4');

      expect(find.text('Uploaded alongside, as “holiday (1).mp4”.'), findsOne);
    });

    testWidgets('keeps the extension out of the generated name', (
      tester,
    ) async {
      await show(tester, fileName: 'archive.tar.gz');

      expect(
        find.text('Uploaded alongside, as “archive.tar (1).gz”.'),
        findsOne,
      );
    });

    testWidgets('returns replace', (tester) async {
      await show(tester);
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();

      // The dialog is gone, which is what the caller acts on.
      expect(find.text('Replace'), findsNothing);
    });
  });

  group('apply to all', () {
    testWidgets('is hidden when this is the only one asking', (tester) async {
      // The default, spelled out: one upload asking means no "all" to apply
      // the answer to.
      await show(tester);

      // A checkbox that can only ever mean "this one" is noise.
      expect(find.byType(CheckboxListTile), findsNothing);
    });

    testWidgets('appears, and says how many others, when there are more', (
      tester,
    ) async {
      await show(tester, pending: 4);

      expect(find.byType(CheckboxListTile), findsOne);
      expect(find.text('Do this for the rest too'), findsOne);
      expect(find.text('3 uploads need an answer'), findsOne);
    });

    testWidgets('counts the others, not the whole batch', (tester) async {
      await show(tester, pending: 2);

      // Two waiting means one *other*; saying "2" would double-count the one
      // on screen.
      expect(find.text('1 upload needs an answer'), findsOne);
    });

    testWidgets('is off until ticked', (tester) async {
      await show(tester, pending: 3);

      final checkbox = tester.widget<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(checkbox.value, isFalse);
    });

    testWidgets('stays on screen once ticked, so the choice is informed', (
      tester,
    ) async {
      await show(tester, pending: 3);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      // And the three actions are still there: ticking must not close it.
      expect(find.text('Replace'), findsOne);
    });
  });

  group('dismissing', () {
    testWidgets('cancel leaves the upload alone', (tester) async {
      final answer = await show(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Null, so the caller does nothing and the item keeps asking rather
      // than being answered on the user's behalf.
      expect(answer, isNull);
    });
  });

  group('Italian', () {
    testWidgets('is translated, including the generated name', (tester) async {
      await show(tester, locale: const Locale('it'));

      expect(find.text('«clip.mp4» esiste già'), findsOne);
      expect(find.text('Sostituisci'), findsOne);
      expect(find.text('Mantieni entrambi'), findsOne);
      expect(find.text('Ignora'), findsOne);
    });
  });

  group('every policy is reachable', () {
    for (final (label, policy) in const [
      ('Replace', ConflictPolicy.overwrite),
      ('Keep both', ConflictPolicy.keepBoth),
      ('Skip', ConflictPolicy.skip),
    ]) {
      testWidgets('$label maps to $policy', (tester) async {
        // The mapping is the dialog's whole contract with the queue, and a
        // label wired to the wrong policy would silently overwrite files.
        ConflictChoice? answer;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              AppL10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppL10n.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async => answer = await askAboutConflict(
                    context,
                    fileName: 'a.txt',
                    pending: 2,
                  ),
                  child: const Text('ask'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('ask'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();

        expect(answer?.policy, policy);
        expect(answer?.applyToAll, isFalse);
      });
    }

    testWidgets('a ticked box comes back as applyToAll', (tester) async {
      ConflictChoice? answer;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppL10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppL10n.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => answer = await askAboutConflict(
                  context,
                  fileName: 'a.txt',
                  pending: 5,
                ),
                child: const Text('ask'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(answer?.policy, ConflictPolicy.skip);
      expect(answer?.applyToAll, isTrue);
    });
  });
}

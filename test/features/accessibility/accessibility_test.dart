// Section 8's accessibility requirements, as an audit of every screen:
// "semantic labels, 48 dp touch targets, text scaling to 200 %, complete
// TalkBack/VoiceOver traversal, sufficient contrast."
//
// Four of the five have a matcher Flutter ships, and those are used rather
// than hand-rolled: `androidTapTargetGuideline`, `iOSTapTargetGuideline`,
// `textContrastGuideline` and `labeledTapTargetGuideline` encode the actual
// WCAG and platform figures, and they walk the real semantics tree rather
// than the widget tree -- which is the tree a screen reader sees.
//
// This file exists as one audit rather than as assertions scattered through
// each screen's own test for a reason: accessibility regressions arrive with
// new screens, and a central list fails when a screen is added without being
// added here. The `screens` table below is the checklist.
//
// Two limits of the approach, both measured rather than assumed:
//
//  - `textContrastGuideline` evaluates one semantics node at a time, and a
//    `ListTile` merges its title and subtitle into one. A 1.8:1 subtitle
//    colour on the server list passes it; the same colour on a bare `Text`
//    fails it. Since nearly all of this app's text is in list tiles,
//    `contrast_test.dart` checks the theme's colour pairs arithmetically,
//    which has no such blind spot. Both run.
//  - the 200 % checks catch a `RenderFlex` overflow, which is the common
//    failure, but not *silent* clipping: wrapping a `Text` in a
//    `SizedBox(height: 14)` loses the descenders and throws nothing, so no
//    test here fails. A device is the only way to see that.
import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/ui/browser_screen.dart';
import 'package:samba_go/features/browser/ui/shares_screen.dart';
import 'package:samba_go/features/servers/ui/server_form_screen.dart';
import 'package:samba_go/features/servers/ui/servers_screen.dart';
import 'package:samba_go/features/settings/ui/settings_screen.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';

import '../ui/harness.dart';

/// One screen to audit, and how to put it on screen.
typedef AuditTarget = ({
  String name,
  Widget Function() build,
  List<Override> Function() overrides,
});

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('a11y');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// Every screen a user can reach through `pumpApp`, with enough state to
  /// render.
  ///
  /// Adding a screen to the app without adding it here is the gap this table
  /// is meant to close.
  ///
  /// Three screens are audited elsewhere instead, each because its fixtures
  /// live with its own test and duplicating them here would mean two copies
  /// that drift apart:
  ///
  ///  - **the transfers screen**, in `test/features/ui/transfers_screen_test`
  ///    -- it needs a database, a coordinator and an event stream, and
  ///    rendering it without them leaves a drift timer pending at teardown;
  ///  - **the image viewer**, in `image_viewer_screen_test` -- it needs a
  ///    gallery and a cache directory;
  ///  - **the player**, in `player_screen_test` -- it needs a backend.
  ///
  /// Each of those files carries the same four guideline checks.
  final screens = <AuditTarget>[
    (
      name: 'the server list',
      build: () => const ServersScreen(),
      overrides: () => const [],
    ),
    (
      name: 'the server list with servers on it',
      build: () => const ServersScreen(),
      overrides: () => const [],
    ),
    (
      name: 'the share list',
      build: () => const SharesScreen(profileId: 'p1'),
      overrides: () => const [],
    ),
    (
      name: 'the file browser',
      build: () => const BrowserScreen(
        location: BrowseLocation(profileId: 'p1', share: 'media'),
      ),
      overrides: () => const [],
    ),
    (
      name: 'the add-server form',
      build: () => const ServerFormScreen(),
      overrides: () => const [],
    ),
    (
      name: 'the settings screen',
      build: () => const SettingsScreen(),
      overrides: () => const [],
    ),
  ];

  /// Puts [target] on screen at [textScale].
  Future<void> show(
    WidgetTester tester,
    AuditTarget target, {
    double textScale = 1,
    Size surface = const Size(400, 800),
  }) async {
    await pumpApp(
      tester,
      target.build(),
      profiles: [
        aProfile(displayName: 'Living room NAS'),
        aProfile(id: 'p2', displayName: 'Office'),
      ],
      sessions: (_) => FakeSmbRepository(),
      overrides: target.overrides(),
      textScale: textScale,
      surface: surface,
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('touch targets are at least 48 dp', () {
    // Section 8's figure, and `androidTapTargetGuideline` is exactly it.
    // Measured on the semantics tree, so a tappable area padded out to 48
    // passes even when its icon is 24 -- which is how Material does it.
    for (final target in screens) {
      testWidgets(target.name, (tester) async {
        await show(tester, target);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      });
    }

    testWidgets('and 44 dp on iOS, which is a different figure', (
      tester,
    ) async {
      // iOS's guideline is 44, not 48. Both are checked because the app
      // ships to both stores and a target sized for one is not necessarily
      // acceptable to the other -- in this direction it is, but asserting it
      // means a future layout that shrinks a target is caught by whichever
      // figure it crosses first.
      await show(tester, screens.first);

      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    });
  });

  group('text contrast is sufficient', () {
    // `textContrastGuideline` is WCAG AA: 4.5:1 for body text, 3:1 for large.
    // It renders and samples actual pixels, so it catches a theme colour that
    // looks fine in the palette and fails against the surface it lands on.
    for (final target in screens) {
      testWidgets('${target.name}, in light', (tester) async {
        await show(tester, target);

        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }
  });

  group('everything tappable is labelled', () {
    // `labeledTapTargetGuideline` is section 8's "semantic labels" and the
    // precondition for its "complete TalkBack/VoiceOver traversal": a button
    // with no label is announced as "button" and nothing else, which is a
    // dead end for a screen-reader user.
    for (final target in screens) {
      testWidgets(target.name, (tester) async {
        await show(tester, target);

        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      });
    }
  });

  group('text scales to 200 % without losing anything', () {
    testWidgets('and the scaling really is applied', (tester) async {
      // A test of the tests below. If `pumpApp`'s textScale did nothing --
      // a typo in the builder, a MediaQuery that never reached the tree --
      // every assertion in this group would pass without scaling anything,
      // and section 8's requirement would be unchecked while looking
      // checked. Measuring the rendered height is the only way to tell.
      await show(tester, screens[1]);
      final atOne = tester.getSize(find.text('Living room NAS')).height;

      await show(tester, screens[1], textScale: 2);
      final atTwo = tester.getSize(find.text('Living room NAS')).height;

      expect(atTwo, greaterThan(atOne * 1.5));
    });

    // Section 8's figure. The failure this catches is not ugliness: it is a
    // `RenderFlex` overflow, which clips content so that a control a user
    // needs is off screen and unreachable. A widget test turns one into an
    // exception, so the assertion is simply that the screen builds.
    for (final target in screens) {
      testWidgets(target.name, (tester) async {
        await show(tester, target, textScale: 2);

        expect(tester.takeException(), isNull);
      });
    }

    // 320 by 568 is the smallest screen still supported by either store. At
    // 200 % that is where a fixed-height row runs out of room.
    //
    // One test per screen rather than a loop: several `pumpApp` calls in one
    // test share a teardown, and a provider still loading when the last one
    // is disposed throws `ProviderDisposedException` -- which is a test
    // artefact and would mask a real overflow.
    for (final target in screens) {
      testWidgets('${target.name}, on a small phone', (tester) async {
        await show(tester, target, textScale: 2, surface: const Size(320, 568));

        expect(tester.takeException(), isNull);
      });
    }
  });

  group('traversal reaches everything', () {
    testWidgets('the server list has no unreachable controls', (tester) async {
      // "Complete TalkBack/VoiceOver traversal" means every control is in the
      // semantics tree. A control hidden from it -- by an `ExcludeSemantics`,
      // or by being drawn without a `Semantics` node -- is invisible to a
      // screen reader even though it is on screen.
      await show(tester, screens[1]);
      final handle = tester.ensureSemantics();

      // Every button a sighted user can tap has a semantics node with the
      // button flag, which is what makes it announced and activatable.
      final buttons = find.byWidgetPredicate(
        (w) => w is IconButton || w is TextButton || w is FilledButton,
      );
      expect(buttons, findsWidgets);
      for (var i = 0; i < buttons.evaluate().length; i++) {
        final data = tester.getSemantics(buttons.at(i)).getSemanticsData();
        expect(
          data.hasAction(SemanticsAction.tap) || data.flagsCollection.isButton,
          isTrue,
          reason: 'a button at $i is not activatable from the semantics tree',
        );
      }

      handle.dispose();
    });

    testWidgets('and the drag handle is labelled, not long-press only', (
      tester,
    ) async {
      // Reordering by long-press-drag is invisible to a screen-reader user
      // and to anyone who has not been told about it. The explicit handle is
      // the accessible route, so it has to carry a label.
      await show(tester, screens[1]);
      final handle = tester.ensureSemantics();

      final handles = find.byIcon(Icons.drag_handle);
      expect(handles, findsWidgets);
      final icon = tester.widget<Icon>(handles.first);
      expect(icon.semanticLabel, isNotNull);
      expect(icon.semanticLabel, isNotEmpty);

      handle.dispose();
    });
  });
}

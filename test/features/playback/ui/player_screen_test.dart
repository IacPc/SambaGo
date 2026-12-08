// Section 4.4.4's in-app player, as a user meets it.
//
// Driven over the fake backend from player_backend_test.dart, because libmpv
// is not loaded on a test host -- which is the practical payoff of the
// section's "behind an interface" requirement.
//
// The video surface is absent here (it needs the real Player), so the test
// asserts on the controls, the states and the position reported on exit.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/playback/application/player_backend.dart';
import 'package:samba_go/features/playback/domain/playback_target.dart';
import 'package:samba_go/features/playback/ui/player_screen.dart';
import 'package:samba_go/smb/smb_entry.dart';

import '../../ui/harness.dart';
import '../player_backend_test.dart' show FakePlayerBackend;

void main() {
  PlaybackTarget target({
    String name = 'holiday.mkv',
    List<PublishedSubtitle> subtitles = const [],
    int? resumeAtMillis,
  }) => PlaybackTarget(
    url: Uri.parse('http://127.0.0.1:38100/s/tok/$name'),
    entry: SmbEntry(
      name: name,
      type: SmbEntryType.file,
      size: 4 * 1024 * 1024 * 1024,
      modified: DateTime.utc(2026, 8, 9),
    ),
    mimeType: 'video/x-matroska',
    subtitles: subtitles,
    resumeAtMillis: resumeAtMillis,
  );

  /// Opens the player and returns the backend driving it.
  Future<FakePlayerBackend> open(
    WidgetTester tester, {
    PlaybackTarget? playing,
    Locale locale = const Locale('en'),
    void Function(Duration, Duration?)? onProgress,
  }) async {
    final backend = FakePlayerBackend();
    addTearDown(backend.dispose);
    await pumpApp(
      tester,
      PlayerScreen(
        target: playing ?? target(),
        backend: backend,
        onProgress: onProgress,
      ),
      locale: locale,
    );
    await tester.pump();
    return backend;
  }

  group('opening a file', () {
    testWidgets('names it and loads the proxy URL', (tester) async {
      final backend = await open(tester);

      expect(find.text('holiday.mkv'), findsOneWidget);
      expect(
        backend.openedUrls.single.toString(),
        'http://127.0.0.1:38100/s/tok/holiday.mkv',
      );
    });

    testWidgets('says it is buffering rather than showing a blank screen', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('Buffering…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('carries a remembered position into the backend', (
      tester,
    ) async {
      // Section 4.4.2's resume, on the in-app path.
      final backend = await open(
        tester,
        playing: target(resumeAtMillis: 1200000),
      );

      expect(backend.startedAt, const Duration(minutes: 20));
    });

    testWidgets('loads the best sidecar as an external track', (tester) async {
      final backend = await open(
        tester,
        playing: target(
          subtitles: [
            PublishedSubtitle(
              url: Uri.parse('http://127.0.0.1:38100/s/tok/holiday.eng.srt'),
              name: 'holiday.eng.srt',
              language: 'eng',
            ),
          ],
        ),
      );

      expect(backend.subtitleName, 'holiday.eng.srt');
      expect(find.byIcon(Icons.subtitles), findsOneWidget);
    });

    testWidgets('no sidecar means no subtitle indicator', (tester) async {
      await open(tester);

      expect(find.byIcon(Icons.subtitles), findsNothing);
    });
  });

  group('the controls', () {
    testWidgets('pause appears once playing, and pauses', (tester) async {
      final backend = await open(tester);

      backend.reportPlaying();
      await tester.pump();
      expect(find.byIcon(Icons.pause), findsOneWidget);

      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();

      expect(backend.state.phase, PlayerPhase.paused);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    });

    testWidgets('the end offers replay, not pause', (tester) async {
      final backend = await open(tester);
      backend.reportEnded();
      await tester.pump();

      expect(find.byIcon(Icons.replay), findsOneWidget);

      await tester.tap(find.byIcon(Icons.replay));
      await tester.pump();

      expect(backend.seeks, [Duration.zero]);
    });

    testWidgets('the scrub bar is dead until a duration is known', (
      tester,
    ) async {
      // A bar enabled at zero length jumps under the user's thumb the moment
      // the demuxer reports the real one.
      final backend = await open(tester);
      backend.reportPlaying();
      await tester.pump();

      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);

      backend.reportDuration(const Duration(minutes: 90));
      await tester.pump();

      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNotNull);
    });

    testWidgets('dragging the bar seeks', (tester) async {
      final backend = await open(tester);
      backend
        ..reportPlaying()
        ..reportDuration(const Duration(minutes: 100));
      await tester.pump();

      await tester.tapAt(tester.getCenter(find.byType(Slider)));
      await tester.pump();

      expect(backend.seeks, hasLength(1));
      expect(backend.seeks.single, greaterThan(const Duration(minutes: 30)));
    });

    testWidgets('shows the position, and the length once it is known', (
      tester,
    ) async {
      final backend = await open(tester);
      backend.reportPosition(const Duration(minutes: 3, seconds: 7));
      await tester.pump();
      expect(find.text('3:07'), findsOneWidget);

      backend.reportDuration(const Duration(hours: 1, minutes: 32));
      await tester.pump();

      expect(find.textContaining('1:32:00'), findsOneWidget);
    });

    testWidgets('tapping hides the controls, and shows them again', (
      tester,
    ) async {
      final backend = await open(tester);
      backend.reportPlaying();
      await tester.pump();
      expect(find.byType(Slider), findsOneWidget);

      await tester.tap(find.byType(Stack).first, warnIfMissed: false);
      await tester.pump();
      expect(find.byType(Slider), findsNothing);

      await tester.tap(find.byType(Stack).first, warnIfMissed: false);
      await tester.pump();
      expect(find.byType(Slider), findsOneWidget);
    });
  });

  group('when it cannot be played', () {
    testWidgets('says so, and suggests an external player', (tester) async {
      // Section 4.4.3: "A file the device cannot decode will not play, and the
      // app says so rather than pretending otherwise."
      final backend = await open(tester);

      backend.reportFailure('no decoder for hevc');
      await tester.pump();

      expect(find.text('This file could not be played'), findsOneWidget);
      expect(find.textContaining('external player'), findsOneWidget);
    });

    testWidgets('hides the controls, which would do nothing', (tester) async {
      final backend = await open(tester);

      backend.reportFailure('no decoder for hevc');
      await tester.pump();

      expect(find.byType(Slider), findsNothing);
    });

    testWidgets('the failure is translated', (tester) async {
      final backend = await open(tester, locale: const Locale('it'));

      backend.reportFailure('nessun decoder');
      await tester.pump();

      expect(find.text('Impossibile riprodurre questo file'), findsOneWidget);
    });

    testWidgets('a technical message is never put on screen', (tester) async {
      // Section 5: the error carries whatever libmpv said, which can include
      // the proxy URL and so the token.
      final backend = await open(tester);

      backend.reportFailure('http://127.0.0.1:38100/s/tok/x: 403');
      await tester.pump();

      expect(find.textContaining('127.0.0.1'), findsNothing);
      expect(find.textContaining('tok'), findsNothing);
    });
  });

  group('remembering the position', () {
    testWidgets('reports progress as it moves', (tester) async {
      final seen = <Duration>[];
      final backend = await open(tester, onProgress: (p, _) => seen.add(p));

      backend
        ..reportPosition(const Duration(minutes: 5))
        ..reportPosition(const Duration(minutes: 6));
      await tester.pump();

      expect(seen, contains(const Duration(minutes: 6)));
    });

    testWidgets('reports the length too, so the end can be detected', (
      tester,
    ) async {
      // `ResumePositions` drops a position within 10 s of the end, which it
      // cannot do without knowing where the end is.
      Duration? length;
      final backend = await open(tester, onProgress: (_, d) => length = d);

      backend.reportDuration(const Duration(minutes: 90));
      await tester.pump();

      expect(length, const Duration(minutes: 90));
    });

    testWidgets('stops the backend when the screen goes away', (tester) async {
      final backend = await open(tester);
      backend.reportPlaying();
      await tester.pump();

      await pumpApp(tester, const SizedBox());
      await tester.pump();

      // Stopped, not disposed: the backend is app-wide and the next file
      // reuses it.
      expect(backend.state.phase, PlayerPhase.idle);
      expect(backend.states, isNotNull);
    });
  });

  group('accessibility (section 8)', () {
    // Audited here rather than in the central accessibility test, because
    // this screen needs a backend; a second fake would drift from this one.
    //
    // Contrast is not checked. The player draws white-on-black chrome over
    // video deliberately, and `textContrastGuideline` samples the rendered
    // pixels -- over a fake backend that paints nothing, it would be
    // measuring the test's own black rectangle rather than the app.
    testWidgets('touch targets are at least 48 dp', (tester) async {
      await open(tester);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('everything tappable is labelled', (tester) async {
      // Play, pause, seek and the subtitle picker are all icons with no text
      // beside them, so a label is the only thing a screen reader can read.
      await open(
        tester,
        playing: target(
          subtitles: [
            PublishedSubtitle(
              url: Uri.parse('http://127.0.0.1:38100/s/tok/holiday.eng.srt'),
              name: 'holiday.eng.srt',
              language: 'eng',
            ),
          ],
        ),
      );

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('and 200 % text does not break the controls', (tester) async {
      final backend = FakePlayerBackend();
      addTearDown(backend.dispose);
      await pumpApp(
        tester,
        PlayerScreen(
          target: target(name: 'a-rather-long-holiday-film-name.mkv'),
          backend: backend,
        ),
        textScale: 2,
        surface: const Size(320, 568),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });
}

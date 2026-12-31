// The ordering section 4.4 depends on and no single piece of it owns: the
// proxy starts, then the foreground service starts *while the app is still
// foreground*, and only then may a player be launched. Getting the last two
// the wrong way round is not a slow failure -- the service start throws and
// the process is frozen ten seconds later, with no error anywhere.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/resume_positions.dart';
import 'package:samba_go/features/playback/application/streaming_host.dart';
import 'package:samba_go/features/playback/application/streaming_session.dart';
import 'package:samba_go/features/playback/domain/playback_target.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/streaming/local_media_server.dart';

/// A host that records the order it was called in.

class RecordingHost implements StreamingHost {
  final events = <String>[];
  bool refuse = false;
  String? lastBody;
  String? lastTitle;

  @override
  String get describe => 'recording';

  @override
  Future<bool> get isRunning async => events.contains('start');

  @override
  Future<bool> start(
    StreamingNotificationText text, {
    required String body,
  }) async {
    events.add('start');
    lastBody = body;
    lastTitle = text.title;
    return !refuse;
  }

  @override
  Future<void> update({required String title, required String body}) async {
    events.add('update');
    lastTitle = title;
    lastBody = body;
  }

  @override
  Future<void> stop() async => events.add('stop');

  @override
  Future<void> dispose() async => events.add('dispose');
}

void main() {
  const text = StreamingNotificationText(
    channelName: 'Streaming',
    channelDescription: 'While a file is being streamed to a player',
    title: 'Streaming',
    stopAction: 'Stop',
  );

  late AppDatabase db;
  late RecordingHost host;
  late StreamingSession session;
  late FakeSmbRepository smb;

  setUp(() {
    db = AppDatabase.memory();
    host = RecordingHost();
    smb = FakeSmbRepository()
      ..addNode('films', FakeNode.directory())
      ..addNode('films/clip.mp4', FakeNode.pattern(4096))
      ..addNode('films/clip.srt', FakeNode.text('1\n'))
      ..addNode('films/clip.it.srt', FakeNode.text('1\n'))
      ..addNode('films/other.srt', FakeNode.text('1\n'));
    session = StreamingSession(
      host: host,
      resumePositions: ResumePositions(database: db),
    );
  });

  tearDown(() async {
    await session.dispose();
    await db.close();
  });

  SmbEntry entry(String name, {int size = 4096}) => SmbEntry(
    name: name,
    type: SmbEntryType.file,
    size: size,
    modified: DateTime.utc(2026),
  );

  Future<Result<PlaybackTarget>> publish({
    Iterable<SmbEntry> siblings = const [],
    String name = 'clip.mp4',
    String path = 'films/clip.mp4',
  }) => session.publish(
    serverId: 's1',
    share: 'media',
    entry: entry(name),
    path: SmbPath.parseOrThrow(path),
    repository: smb,
    poolKey: 'test',
    text: text,
    siblings: siblings,
  );

  PlaybackTarget ok(Result<PlaybackTarget> result) => switch (result) {
    Ok(:final value) => value,
    Err(:final failure) => fail('expected Ok, got ${failure.message}'),
  };

  group('publishing', () {
    test('starts the proxy and returns a loopback URL', () async {
      final target = ok(await publish());

      expect(session.isRunning, isTrue);
      expect(target.url.host, '127.0.0.1');
      expect(target.url.scheme, 'http');
      expect(target.url.port, greaterThan(0));
    });

    test('keeps the filename last, with its extension', () async {
      // Section 4.4.1: some players decide how to demux from the URL's
      // extension rather than from Content-Type.
      final target = ok(await publish());

      expect(target.url.pathSegments.last, 'clip.mp4');
    });

    test('never hands out an smb:// URL', () async {
      // Section 4.4.2 rejects passing credentials to another app, and this is
      // the one place a path could leak into one.
      final target = ok(await publish());

      expect(target.url.toString(), isNot(contains('smb://')));
      expect(target.url.toString(), isNot(contains('films')));
    });

    test(
      'gives an explicit MIME type, not a wildcard, for a known type',
      () async {
        final target = ok(await publish());

        expect(target.mimeType, 'video/mp4');
      },
    );

    test(
      'starts the service, and names the file in the notification',
      () async {
        await publish();

        expect(host.events, ['start']);
        expect(host.lastBody, 'clip.mp4');
      },
    );

    test('the service is started before publish returns', () async {
      // The whole reason this class exists. A caller that launches a player
      // the moment it has a URL must find the service already up, because by
      // then the app is no longer foreground and a start would be refused.
      final target = ok(await publish());

      expect(target.url, isNotNull);
      expect(host.events, contains('start'));
    });

    test('a refused service is not a failure', () async {
      // Section 6.2: without the service the proxy still works while the app
      // is foreground, which is exactly the in-app player's case.
      host.refuse = true;

      final result = await publish();

      expect(result, isA<Ok<PlaybackTarget>>());
      expect(session.isRunning, isTrue);
    });
  });

  group('subtitles', () {
    test('an exact sidecar is published and comes first', () async {
      final target = ok(
        await publish(
          siblings: [
            entry('clip.it.srt', size: 2),
            entry('clip.srt', size: 2),
            entry('other.srt', size: 2),
          ],
        ),
      );

      expect(target.primarySubtitle?.name, 'clip.srt');
      expect(target.primarySubtitle?.language, isNull);
    });

    test(
      'a language-tagged sidecar keeps the tag the server spelled',
      () async {
        final target = ok(
          await publish(siblings: [entry('clip.it.srt', size: 2)]),
        );

        expect(target.primarySubtitle?.language, 'it');
      },
    );

    test('each sidecar gets its own proxy URL', () async {
      final target = ok(
        await publish(
          siblings: [entry('clip.srt', size: 2), entry('clip.it.srt', size: 2)],
        ),
      );

      expect(target.subtitles, hasLength(2));
      final urls = target.subtitles.map((s) => s.url.toString()).toSet();
      expect(urls, hasLength(2));
      expect(target.subtitles.first.url.pathSegments.last, 'clip.srt');
    });

    test('an unrelated sidecar is not published', () async {
      final target = ok(await publish(siblings: [entry('other.srt', size: 2)]));

      expect(target.subtitles, isEmpty);
      expect(target.primarySubtitle, isNull);
    });

    test('no siblings means no search and no subtitles', () async {
      final target = ok(await publish());

      expect(target.subtitles, isEmpty);
    });

    test('a video at the share root still publishes', () async {
      // `parent` is null there, so the sidecar search has nowhere to look --
      // which must not stop the video playing.
      smb.addNode('root.mp4', FakeNode.pattern(16));

      final target = ok(await publish(name: 'root.mp4', path: 'root.mp4'));

      expect(target.url.pathSegments.last, 'root.mp4');
      expect(target.subtitles, isEmpty);
    });
  });

  group('resume', () {
    test('a remembered position is attached to the target', () async {
      await session.remember(
        serverId: 's1',
        share: 'media',
        path: SmbPath.parseOrThrow('films/clip.mp4'),
        position: const Duration(minutes: 20),
      );

      final target = ok(await publish());

      expect(target.resumeAtMillis, const Duration(minutes: 20).inMilliseconds);
    });

    test('a file never watched has no position', () async {
      final target = ok(await publish());

      expect(target.resumeAtMillis, isNull);
    });

    test('a position at the end is not offered again', () async {
      await session.remember(
        serverId: 's1',
        share: 'media',
        path: SmbPath.parseOrThrow('films/clip.mp4'),
        position: const Duration(minutes: 90),
        duration: const Duration(minutes: 90),
      );

      final target = ok(await publish());

      expect(target.resumeAtMillis, isNull);
    });
  });

  group('stopping', () {
    test('stops the proxy and the service', () async {
      await publish();
      await session.stop();

      expect(session.isRunning, isFalse);
      expect(host.events, ['start', 'stop']);
      expect(session.current, isNull);
    });

    test('the URLs a player still holds stop working', () async {
      // Section 4.4.1 rotates the token on every start for this reason, and
      // clearing the registry means even the right token resolves nothing.
      final target = ok(await publish());
      await session.stop();
      await publish();

      final again = ok(await publish());
      expect(again.url, isNot(target.url));
    });

    test('stopping twice is not an error', () async {
      await publish();
      await session.stop();
      await session.stop();

      expect(session.isRunning, isFalse);
    });
  });

  group('a player that is open but silent', () {
    // A paused player holds no connection once its stalled response is
    // dropped. The proxy stopped five minutes later, under a player that was
    // still on screen, and the seek that followed failed.
    const idle = Duration(milliseconds: 40);

    setUp(() async {
      await session.dispose();
      host.events.clear();
      session = StreamingSession(
        host: host,
        resumePositions: ResumePositions(database: db),
        proxy: LocalMediaServer(idleTimeout: idle),
      );
    });

    test('keeps the proxy up for as long as it is open', () async {
      await publish();
      final closed = Completer<void>();

      final playing = session.whilePlaying(() => closed.future);
      await Future<void>.delayed(idle * 4);
      expect(session.isRunning, isTrue);

      closed.complete();
      await playing;
    });

    test('and lets it idle out again once it has closed', () async {
      await publish();

      await session.whilePlaying(() async {});
      await Future<void>.delayed(idle * 4);

      expect(session.isRunning, isFalse);
    });

    test('a player that throws does not hold it for ever', () async {
      await publish();

      await expectLater(
        session.whilePlaying<void>(() async => throw StateError('no player')),
        throwsStateError,
      );
      await Future<void>.delayed(idle * 4);

      expect(session.isRunning, isFalse);
    });

    test('idling out takes the foreground service with it', () async {
      // It used to stay up, keeping alive a proxy that was no longer there.
      await publish();

      await Future<void>.delayed(idle * 4);

      expect(host.events, ['start', 'stop']);
    });

    test('a player closing late does not release the next one', () async {
      await publish();
      final first = Completer<void>();
      final second = Completer<void>();
      final one = session.whilePlaying(() => first.future);
      await session.stop();
      await publish();
      final two = session.whilePlaying(() => second.future);

      first.complete();
      await one;
      await Future<void>.delayed(idle * 4);
      expect(session.isRunning, isTrue);

      second.complete();
      await two;
    });
  });

  group('now playing', () {
    test('renames the notification without republishing', () async {
      final target = ok(await publish());
      await session.nowPlaying(target, text);

      expect(host.events, ['start', 'update']);
      expect(host.lastBody, 'clip.mp4');
      expect(session.current, target);
    });
  });
}

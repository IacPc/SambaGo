// Files arriving from the share sheet. The reason this code exists is that
// the plugin leaves them in the *cache*, which Android empties under storage
// pressure -- so an upload queued from a share can lose its source before it
// runs. These tests assert the file has actually left the cache.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:samba_go/features/transfers_ui/application/shared_files.dart';
import 'package:samba_go/platform/share.g.dart';

void main() {
  late Directory root;
  late Directory cache;
  late Directory staging;

  setUp(() {
    root = Directory.systemTemp.createTempSync('sambago_shared_test');
    cache = Directory('${root.path}/cache')..createSync();
    staging = Directory('${root.path}/staging');
  });

  tearDown(() => root.deleteSync(recursive: true));

  /// A file where the plugin would have put one.
  File inCache(String name, {String content = 'shared bytes'}) =>
      File('${cache.path}/$name')..writeAsStringSync(content);

  SharedMediaFile shared(File file) =>
      SharedMediaFile(path: file.path, type: SharedMediaType.file);

  SharedFileIntake intakeOver(_FakeSource source) =>
      SharedFileIntake(stagingDirectory: staging, source: source);

  group('staging out of the cache', () {
    test(
      'moves the file, so the cache being cleared cannot break it',
      () async {
        final file = inCache('clip.mp4');
        final source = _FakeSource(initial: [shared(file)]);

        final picked = await intakeOver(source).initial();

        expect(picked, hasLength(1));
        // Gone from the cache: this is the whole point.
        expect(file.existsSync(), isFalse);
        final staged = File(picked.single.localTarget);
        expect(staged.existsSync(), isTrue);
        expect(staged.parent.path, staging.path);
        expect(staged.readAsStringSync(), 'shared bytes');
      },
    );

    test('keeps the original name, which is the name on the server', () async {
      final source = _FakeSource(initial: [shared(inCache('holiday.mp4'))]);

      final picked = await intakeOver(source).initial();

      expect(picked.single.name, 'holiday.mp4');
      // The staged path is uniquified, but the *name* is not: the file must
      // arrive on the NAS called what the user shared.
      expect(picked.single.localTarget, isNot(endsWith('/holiday.mp4')));
      expect(picked.single.localTarget, endsWith('-holiday.mp4'));
    });

    test('reports the size, so a progress bar starts out meaningful', () async {
      final source = _FakeSource(
        initial: [shared(inCache('a.txt', content: '0123456789'))],
      );

      final picked = await intakeOver(source).initial();

      expect(picked.single.sizeBytes, 10);
    });

    test('creates the staging directory when it is not there', () async {
      expect(staging.existsSync(), isFalse);
      final source = _FakeSource(initial: [shared(inCache('a.txt'))]);

      await intakeOver(source).initial();

      expect(staging.existsSync(), isTrue);
    });

    test('two shares of the same name do not land on each other', () async {
      final first = _FakeSource(initial: [shared(inCache('same.txt'))]);
      final one = await intakeOver(first).initial();
      final second = _FakeSource(
        initial: [shared(inCache('same.txt', content: 'different'))],
      );
      final two = await intakeOver(second).initial();

      expect(one.single.localTarget, isNot(two.single.localTarget));
      expect(File(one.single.localTarget).readAsStringSync(), 'shared bytes');
      expect(File(two.single.localTarget).readAsStringSync(), 'different');
    });

    test('stages a whole batch', () async {
      final source = _FakeSource(
        initial: [
          shared(inCache('a.txt')),
          shared(inCache('b.txt')),
          shared(inCache('c.txt')),
        ],
      );

      final picked = await intakeOver(source).initial();

      expect(picked.map((p) => p.name), ['a.txt', 'b.txt', 'c.txt']);
      expect(cache.listSync(), isEmpty);
    });
  });

  group('acknowledging', () {
    test('happens only after the files are safely staged', () async {
      final file = inCache('a.txt');
      final source = _FakeSource(initial: [shared(file)]);

      await intakeOver(source).initial();

      // Order matters: acknowledging first and then failing to stage would
      // lose the share with nothing to redeliver.
      expect(source.acknowledgedAfterStaging, isTrue);
    });

    test('does not happen when nothing was shared', () async {
      final source = _FakeSource(initial: const []);

      final picked = await intakeOver(source).initial();

      expect(picked, isEmpty);
      expect(source.acknowledgements, 0);
    });
  });

  group('what can go wrong', () {
    test('a file already gone is skipped, not thrown on', () async {
      final file = inCache('gone.txt')..deleteSync();
      final source = _FakeSource(initial: [shared(file)]);

      final picked = await intakeOver(source).initial();

      expect(picked, isEmpty);
    });

    test('one bad file does not lose the others', () async {
      final good = inCache('good.txt');
      final gone = inCache('gone.txt')..deleteSync();
      final source = _FakeSource(initial: [shared(gone), shared(good)]);

      final picked = await intakeOver(source).initial();

      expect(picked.map((p) => p.name), ['good.txt']);
    });
  });

  group('shares arriving while the app runs', () {
    test('come through the stream, staged the same way', () async {
      final file = inCache('later.txt');
      final source = _FakeSource(initial: const [])
        ..later = [
          [shared(file)],
        ];

      final batches = await intakeOver(source).stream().take(1).toList();

      expect(batches.single.single.name, 'later.txt');
      expect(file.existsSync(), isFalse);
    });
  });

  group('the Android source', () {
    test('offers what was shared before Dart was listening', () async {
      final source = AndroidSharedFileSource(
        host: _FakeShareHost([
          ['/cache/shared/a/notes.txt'],
        ]),
        registerEvents: (_) {},
      );

      final first = await source.initial();

      expect(first.map((f) => f.path), ['/cache/shared/a/notes.txt']);
      expect(await source.initial(), isEmpty);
    });

    test('takes again when something new is shared', () async {
      ShareIntentEvents? events;
      final source = AndroidSharedFileSource(
        host: _FakeShareHost([
          ['/cache/shared/b/photo.jpg'],
        ]),
        registerEvents: (e) => events = e,
      );

      final next = source.stream().first;
      events!.onShared();

      expect((await next).single.path, '/cache/shared/b/photo.jpg');
    });
  });
}

/// A source standing in for the plugin, which needs a real intent.
class _FakeSource implements SharedFileSource {
  new({required List<SharedMediaFile> initial}) : initialFiles = initial;

  final List<SharedMediaFile> initialFiles;
  List<List<SharedMediaFile>> later = const [];
  int acknowledgements = 0;
  bool acknowledgedAfterStaging = false;

  @override
  Future<List<SharedMediaFile>> initial() async => initialFiles;

  @override
  Stream<List<SharedMediaFile>> stream() => Stream.fromIterable(later);

  @override
  Future<void> acknowledge() async {
    acknowledgements++;
    // Every file the intake was given has left the cache by now, or the
    // ordering is wrong.
    acknowledgedAfterStaging = initialFiles.every(
      (f) => !File(f.path).existsSync(),
    );
  }
}

class _FakeShareHost implements ShareIntentHost {
  new(this._shares);

  final List<List<String>> _shares;

  @override
  Future<List<String>> take() async =>
      _shares.isEmpty ? const [] : _shares.removeAt(0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

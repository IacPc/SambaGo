// Section 4.4.2's resume SHOULD: "Persist per file and pass it back next
// time." The thresholds are where the value is -- a store that faithfully
// remembers "0:04" or "the credits" makes a watched film unplayable.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/db/app_database.dart';
import 'package:samba_go/features/playback/application/resume_positions.dart';

void main() {
  late AppDatabase db;
  late ResumePositions positions;

  setUp(() {
    db = AppDatabase.memory();
    positions = ResumePositions(database: db);
  });

  tearDown(() => db.close());

  Future<void> save(
    Duration position, {
    Duration? duration,
    String path = 'films/clip.mp4',
  }) => positions.write(
    serverId: 's1',
    share: 'media',
    path: path,
    position: position,
    duration: duration,
  );

  Future<Duration?> load({String path = 'films/clip.mp4'}) =>
      positions.read(serverId: 's1', share: 'media', path: path);

  group('remembering', () {
    test('a position in the middle comes back', () async {
      await save(const Duration(minutes: 42, seconds: 7));

      expect(await load(), const Duration(minutes: 42, seconds: 7));
    });

    test('nothing is remembered for a file never watched', () async {
      expect(await load(), isNull);
    });

    test('watching again replaces the position', () async {
      await save(const Duration(minutes: 5));
      await save(const Duration(minutes: 20));

      expect(await load(), const Duration(minutes: 20));
    });

    test('millisecond precision survives the round trip', () async {
      await save(const Duration(milliseconds: 1234567));

      expect(await load(), const Duration(milliseconds: 1234567));
    });
  });

  group('what is not worth remembering', () {
    test('the first few seconds are not', () async {
      // Opening a file and closing it again is not "watching to 0:04".
      await save(const Duration(seconds: 4));

      expect(await load(), isNull);
    });

    test('exactly at the threshold is not', () async {
      await save(ResumePositions.startThreshold - const Duration(seconds: 1));

      expect(await load(), isNull);
    });

    test('just past the threshold is', () async {
      await save(ResumePositions.startThreshold + const Duration(seconds: 1));

      expect(await load(), isNotNull);
    });

    test('a position at the end forgets rather than remembers', () async {
      // Several players report the duration as the position on a normal
      // exit. Keeping it would make the film resume four seconds before the
      // credits for ever.
      await save(const Duration(minutes: 5));
      await save(
        const Duration(minutes: 90),
        duration: const Duration(minutes: 90),
      );

      expect(await load(), isNull);
    });

    test('near the end counts as the end', () async {
      await save(
        const Duration(minutes: 90) - const Duration(seconds: 5),
        duration: const Duration(minutes: 90),
      );

      expect(await load(), isNull);
    });

    test('well before the end is kept', () async {
      await save(
        const Duration(minutes: 80),
        duration: const Duration(minutes: 90),
      );

      expect(await load(), const Duration(minutes: 80));
    });

    test('without a duration, only the start threshold applies', () async {
      // Most players report no duration, so a late position has to be kept:
      // there is no way to tell it from the end.
      await save(const Duration(hours: 3));

      expect(await load(), const Duration(hours: 3));
    });
  });

  group('the key', () {
    test('two files on one share are independent', () async {
      await save(const Duration(minutes: 10), path: 'a.mp4');
      await save(const Duration(minutes: 20), path: 'b.mp4');

      expect(await load(path: 'a.mp4'), const Duration(minutes: 10));
      expect(await load(path: 'b.mp4'), const Duration(minutes: 20));
    });

    test('the same path on two shares is two files', () async {
      await positions.write(
        serverId: 's1',
        share: 'media',
        path: 'clip.mp4',
        position: const Duration(minutes: 10),
      );
      await positions.write(
        serverId: 's1',
        share: 'backup',
        path: 'clip.mp4',
        position: const Duration(minutes: 30),
      );

      expect(
        await positions.read(serverId: 's1', share: 'media', path: 'clip.mp4'),
        const Duration(minutes: 10),
      );
    });

    test('the same path on two servers is two files', () async {
      await positions.write(
        serverId: 's1',
        share: 'media',
        path: 'clip.mp4',
        position: const Duration(minutes: 10),
      );
      await positions.write(
        serverId: 's2',
        share: 'media',
        path: 'clip.mp4',
        position: const Duration(minutes: 30),
      );

      expect(
        await positions.read(serverId: 's2', share: 'media', path: 'clip.mp4'),
        const Duration(minutes: 30),
      );
    });
  });

  group('forgetting', () {
    test('one file', () async {
      await save(const Duration(minutes: 10));
      await positions.forget(
        serverId: 's1',
        share: 'media',
        path: 'films/clip.mp4',
      );

      expect(await load(), isNull);
    });

    test('forgetting a file never watched is not an error', () async {
      await positions.forget(serverId: 's1', share: 'media', path: 'x.mp4');

      expect(await load(path: 'x.mp4'), isNull);
    });

    test('everything, for "clear watch history"', () async {
      await save(const Duration(minutes: 10), path: 'a.mp4');
      await save(const Duration(minutes: 10), path: 'b.mp4');

      await positions.forgetAll();

      expect(await load(path: 'a.mp4'), isNull);
      expect(await load(path: 'b.mp4'), isNull);
    });
  });

  group('the schema', () {
    test('survives a position written with no server row', () async {
      // Deliberately not a foreign key: a watch history should outlive a
      // server being removed and re-added, and cascading would lose it for
      // an edit to a hostname.
      await positions.write(
        serverId: 'never-saved',
        share: 'media',
        path: 'clip.mp4',
        position: const Duration(minutes: 10),
      );

      expect(
        await positions.read(
          serverId: 'never-saved',
          share: 'media',
          path: 'clip.mp4',
        ),
        const Duration(minutes: 10),
      );
    });
  });
}

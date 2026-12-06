import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';

void main() {
  group('ConflictNaming.split', () {
    test('splits a plain name', () {
      expect(ConflictNaming.split('clip.mkv'), ('clip', '.mkv'));
    });

    test('a double extension keeps only the last part', () {
      // What desktop file managers do: archive.tar.gz -> archive.tar (1).gz
      expect(ConflictNaming.split('archive.tar.gz'), ('archive.tar', '.gz'));
    });

    test('a name with no extension is all stem', () {
      expect(ConflictNaming.split('README'), ('README', ''));
    });

    test('a dotfile is all stem, not an extension', () {
      expect(ConflictNaming.split('.profile'), ('.profile', ''));
    });

    test('a trailing dot is not an extension', () {
      expect(ConflictNaming.split('weird.'), ('weird.', ''));
    });
  });

  group('ConflictNaming.nth', () {
    test('produces the "name (n).ext" form section 4.3 specifies', () {
      expect(ConflictNaming.nth('clip.mkv', 1), 'clip (1).mkv');
      expect(ConflictNaming.nth('clip.mkv', 2), 'clip (2).mkv');
      expect(ConflictNaming.nth('clip.mkv', 42), 'clip (42).mkv');
    });

    test('works without an extension', () {
      expect(ConflictNaming.nth('README', 1), 'README (1)');
    });

    test('keeps a double extension intact', () {
      expect(
        ConflictNaming.nth('archive.tar.gz', 1),
        'archive.tar (1).gz',
      );
    });

    test('keeps Unicode and spaces', () {
      expect(
        ConflictNaming.nth('città notturna.mkv', 3),
        'città notturna (3).mkv',
      );
    });

    test('an already-numbered name gets numbered again, not parsed', () {
      // Deliberate: re-parsing "clip (1).mkv" would risk colliding with a
      // file the user named that way themselves.
      expect(ConflictNaming.nth('clip (1).mkv', 1), 'clip (1) (1).mkv');
    });
  });

  group('ConflictNaming.candidates', () {
    test('counts up from 1 and is bounded', () {
      final first = ConflictNaming.candidates('a.txt').take(3).toList();
      expect(first, ['a (1).txt', 'a (2).txt', 'a (3).txt']);
      expect(
        ConflictNaming.candidates('a.txt').length,
        ConflictNaming.maxAttempts,
      );
    });

    test('is lazy, so an unused candidate costs nothing', () {
      final iterator = ConflictNaming.candidates('a.txt').iterator;
      expect(iterator.moveNext(), isTrue);
      expect(iterator.current, 'a (1).txt');
    });
  });
}

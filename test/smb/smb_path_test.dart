import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/smb_path.dart';

void main() {
  group('SmbPath.parse', () {
    test('the share root is an empty path', () {
      for (final raw in ['', '/', r'\', '//', '.', './']) {
        final path = SmbPath.parseOrThrow(raw);
        expect(path.isRoot, isTrue, reason: 'for "$raw"');
        expect(path.segments, isEmpty);
        expect(path.libraryPath, '');
        expect(path.display, '/');
      }
    });

    test('accepts either separator and collapses repeats', () {
      for (final raw in [
        'Movies/2026/clip.mkv',
        r'Movies\2026\clip.mkv',
        r'Movies/2026\clip.mkv',
        '//Movies//2026///clip.mkv',
        '/Movies/2026/clip.mkv/',
      ]) {
        final path = SmbPath.parseOrThrow(raw);
        expect(
          path.segments,
          ['Movies', '2026', 'clip.mkv'],
          reason: 'for "$raw"',
        );
      }
    });

    test('renders forward slashes for the library, backslashes for the wire',
        () {
      final path = SmbPath.parseOrThrow('Movies/2026/clip.mkv');
      // dart_smb2 takes forward slashes; SMB itself uses backslashes, which
      // is what a packet capture or a server log shows.
      expect(path.libraryPath, 'Movies/2026/clip.mkv');
      expect(path.wirePath, r'Movies\2026\clip.mkv');
      expect(path.display, '/Movies/2026/clip.mkv');
    });

    test('rejects a ".." segment anywhere', () {
      for (final raw in [
        '..',
        '../etc',
        'Movies/../../etc',
        r'Movies\..\secret',
        'a/b/..',
      ]) {
        final result = SmbPath.parse(raw);
        expect(result, isA<Err<SmbPath>>(), reason: 'for "$raw"');
        expect(result.failureOrNull, isA<InvalidPathFailure>());
      }
    });

    test('a name that merely contains dots is fine', () {
      expect(
        SmbPath.parseOrThrow('Movies/..hidden/a..b.mkv').segments,
        ['Movies', '..hidden', 'a..b.mkv'],
      );
    });

    test('rejects characters SMB forbids', () {
      for (final raw in [
        'a<b',
        'a>b',
        'a:b',
        'a"b',
        'a|b',
        'a?b',
        'a*b',
        'a\u0000b',
        'a\u0001b',
      ]) {
        expect(
          SmbPath.parse(raw),
          isA<Err<SmbPath>>(),
          reason: 'for ${raw.codeUnits}',
        );
      }
    });

    test('accepts names with spaces, #, % and emoji', () {
      // Section 10.3 puts exactly these in the test dataset.
      for (final name in [
        'my file.mkv',
        'a#b.mkv',
        'a%20b.mkv',
        '100% done.mkv',
        'città notturna.mkv',
        'film 🎬.mkv',
        "o'brien.mkv",
        'a+b=c.mkv',
      ]) {
        final path = SmbPath.parseOrThrow('Movies/$name');
        expect(path.name, name);
      }
    });
  });

  group('navigation', () {
    test('parent walks up to the root and then stops', () {
      final path = SmbPath.parseOrThrow('a/b/c');
      expect(path.parent!.libraryPath, 'a/b');
      expect(path.parent!.parent!.libraryPath, 'a');
      expect(path.parent!.parent!.parent!.isRoot, isTrue);
      expect(SmbPath.root.parent, isNull);
    });

    test('ancestry gives the breadcrumb trail, root first', () {
      final trail = SmbPath.parseOrThrow('a/b/c').ancestry;
      expect(trail.map((p) => p.display), ['/', '/a', '/a/b', '/a/b/c']);
    });

    test('child appends one segment', () {
      final parent = SmbPath.parseOrThrow('Movies');
      final child = parent.child('clip.mkv').valueOrNull!;
      expect(child.libraryPath, 'Movies/clip.mkv');
      expect(child.name, 'clip.mkv');
    });

    test('child refuses a separator, "." and ".."', () {
      final parent = SmbPath.parseOrThrow('Movies');
      for (final name in ['', '.', '..', 'a/b', r'a\b', 'a:b']) {
        expect(
          parent.child(name),
          isA<Err<SmbPath>>(),
          reason: 'for "$name"',
        );
      }
    });

    test('name is empty at the root', () {
      expect(SmbPath.root.name, '');
    });
  });

  group('Unicode NFC and NFD', () {
    // macOS file sharing hands out decomposed names, so the same file would
    // otherwise appear twice or miss its cache entry (section 3.4).
    const precomposed = 'città.mkv'; // à as one code point
    const decomposed = 'città.mkv'; // a + combining grave

    test('the two spellings really are different strings', () {
      expect(precomposed, isNot(decomposed));
      expect(precomposed.length, isNot(decomposed.length));
    });

    test('sameName treats them as one file', () {
      expect(SmbPath.sameName(precomposed, decomposed), isTrue);
      expect(SmbPath.sameName(decomposed, precomposed), isTrue);
    });

    test('paths compare equal across the two spellings', () {
      final a = SmbPath.parseOrThrow('Film/$precomposed');
      final b = SmbPath.parseOrThrow('Film/$decomposed');
      expect(a, b);
      expect(a.hashCode, b.hashCode, reason: 'needed for map keys');
      expect({a, b}, hasLength(1), reason: 'a Set must see one entry');
    });

    test('but genuinely different names stay different', () {
      expect(SmbPath.sameName('citta.mkv', precomposed), isFalse);
      expect(SmbPath.sameName('Città.mkv', precomposed), isFalse);
    });

    test('case is preserved: Samba can be case-sensitive', () {
      final lower = SmbPath.parseOrThrow('a/clip.mkv');
      final upper = SmbPath.parseOrThrow('a/CLIP.mkv');
      expect(lower, isNot(upper));
      expect(lower.name, 'clip.mkv');
    });

    test('normalized rewrites every segment to NFC', () {
      final path = SmbPath.parseOrThrow('Film/$decomposed').normalized;
      expect(path.name, precomposed);
    });

    test('emoji and astral characters survive normalisation', () {
      const name = 'film 🎬.mkv';
      expect(SmbPath.normalizeName(name), name);
      expect(SmbPath.sameName(name, name), isTrue);
    });
  });

  test('compareTo sorts by normalised path', () {
    final paths = [
      SmbPath.parseOrThrow('b/a'),
      SmbPath.parseOrThrow('a/b'),
      SmbPath.parseOrThrow('a/a'),
    ]..sort();
    expect(paths.map((p) => p.libraryPath), ['a/a', 'a/b', 'b/a']);
  });

  test('parseOrThrow throws ArgumentError on a bad path', () {
    expect(() => SmbPath.parseOrThrow('../x'), throwsArgumentError);
  });
}

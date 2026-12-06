import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/streaming/subtitle_finder.dart';

SmbEntry file(String name) => SmbEntry(
      name: name,
      type: SmbEntryType.file,
      size: 100,
      modified: DateTime.utc(2026),
    );

SmbEntry dir(String name) => SmbEntry(
      name: name,
      type: SmbEntryType.directory,
      size: 0,
      modified: DateTime.utc(2026),
    );

void main() {
  group('SubtitleFinder', () {
    test('finds an exact sidecar', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie.mkv'),
        file('movie.srt'),
        file('unrelated.srt'),
      ]);
      expect(found, hasLength(1));
      expect(found.single.entry.name, 'movie.srt');
      expect(found.single.isExact, isTrue);
      expect(found.single.language, isNull);
    });

    test('finds the language-tagged variants section 4.4.1 names', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie.it.srt'),
        file('movie.eng.srt'),
      ]);
      expect(found, hasLength(2));
      expect(
        found.map((m) => m.language),
        containsAll(<String>['it', 'eng']),
      );
      expect(found.every((m) => !m.isExact), isTrue);
    });

    test('puts the exact match first', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie.it.srt'),
        file('movie.srt'),
        file('movie.eng.srt'),
      ]);
      expect(found.first.entry.name, 'movie.srt');
      expect(found.first.isExact, isTrue);
      expect(found, hasLength(3));
    });

    test('accepts every subtitle extension', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie.srt'),
        file('movie.ass'),
        file('movie.ssa'),
        file('movie.vtt'),
        file('movie.sub'),
        file('movie.idx'),
      ]);
      expect(found, hasLength(6));
    });

    test('ignores a different film, even a prefix of this one', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie2.srt'),
        file('movie part 2.srt'),
        file('themovie.srt'),
        file('mov.srt'),
      ]);
      expect(found, isEmpty);
    });

    test('ignores non-subtitle files and directories', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie.txt'),
        file('movie.nfo'),
        file('movie.jpg'),
        dir('movie.srt'),
      ]);
      expect(found, isEmpty);
    });

    test('is case-insensitive about the name and the extension', () {
      final found = SubtitleFinder.findFor('Movie.MKV', [
        file('movie.SRT'),
        file('MOVIE.EN.srt'),
      ]);
      expect(found, hasLength(2));
    });

    test('matches across NFC and NFD spellings', () {
      // A macOS server hands out decomposed names, so the sidecar beside a
      // precomposed video name would otherwise never be found.
      final found = SubtitleFinder.findFor('città.mkv', [
        file('città.srt'),
      ]);
      expect(found, hasLength(1));
      expect(found.single.isExact, isTrue);
    });

    test('does not treat a long dotted segment as a language', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie.directors-commentary.srt'),
      ]);
      expect(found, isEmpty);
    });

    test('does not treat two dotted segments as a language', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie.en.forced.srt'),
      ]);
      expect(found, isEmpty);
    });

    test('accepts a regional tag', () {
      final found = SubtitleFinder.findFor('movie.mkv', [
        file('movie.pt-BR.srt'),
        file('movie.zh-Hans.srt'),
      ]);
      expect(found, hasLength(2));
      expect(
        found.map((m) => m.language),
        containsAll(<String>['pt-BR', 'zh-Hans']),
      );
    });

    test('a video with no extension finds nothing rather than everything', () {
      expect(SubtitleFinder.findFor('', [file('a.srt')]), isEmpty);
    });

    test('reports the subtitle MIME type', () {
      final found = SubtitleFinder.findFor('movie.mkv', [file('movie.srt')]);
      expect(found.single.contentType, 'application/x-subrip');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/mime_map.dart';

void main() {
  group('extensionOf', () {
    test('lowercases and drops the dot', () {
      expect(MimeMap.extensionOf('clip.MKV'), 'mkv');
      expect(MimeMap.extensionOf('a/b/clip.Mp4'), 'mp4');
      expect(MimeMap.extensionOf(r'a\b\clip.TS'), 'ts');
    });

    test('a dotfile has no extension', () {
      expect(MimeMap.extensionOf('.hidden'), '');
      expect(MimeMap.extensionOf('.srt'), '');
    });

    test('no extension, or a trailing dot, yields empty', () {
      expect(MimeMap.extensionOf('README'), '');
      expect(MimeMap.extensionOf('clip.'), '');
      expect(MimeMap.extensionOf(''), '');
    });

    test('a double extension keeps the last part', () {
      expect(MimeMap.extensionOf('archive.tar.gz'), 'gz');
      expect(MimeMap.extensionOf('movie.it.srt'), 'srt');
    });
  });

  group('contentType', () {
    test('maps the video containers section 4.4.2 names', () {
      expect(MimeMap.contentType('a.mp4'), 'video/mp4');
      expect(MimeMap.contentType('a.mkv'), 'video/x-matroska');
      expect(MimeMap.contentType('a.webm'), 'video/webm');
      expect(MimeMap.contentType('a.mov'), 'video/quicktime');
      expect(MimeMap.contentType('a.ts'), 'video/mp2t');
      expect(MimeMap.contentType('a.flac'), 'audio/flac');
    });

    test('never answers video/* , which is not a valid Content-Type', () {
      // A wildcard is fine on an Android intent but illegal in a header.
      expect(MimeMap.contentType('a.unknownext'), MimeMap.octetStream);
      expect(MimeMap.contentType('README'), MimeMap.octetStream);
      expect(
        MimeMap.contentType('a.xyz'),
        isNot(MimeMap.genericVideo),
      );
    });

    test('maps images and subtitles', () {
      expect(MimeMap.contentType('a.jpg'), 'image/jpeg');
      expect(MimeMap.contentType('a.heic'), 'image/heic');
      expect(MimeMap.contentType('a.srt'), 'application/x-subrip');
      expect(MimeMap.contentType('a.vtt'), 'text/vtt');
      expect(MimeMap.contentType('a.ass'), 'text/x-ssa');
    });
  });

  group('intentMimeType', () {
    test('an unknown extension becomes video/* so players still match', () {
      // Section 4.4.2: unknown -> video/*, never a wrong guess.
      expect(MimeMap.intentMimeType('a.xyz'), MimeMap.genericVideo);
      expect(MimeMap.intentMimeType('noextension'), MimeMap.genericVideo);
    });

    test('a known container gets its explicit type', () {
      expect(MimeMap.intentMimeType('a.mkv'), 'video/x-matroska');
      expect(MimeMap.intentMimeType('a.mp4'), 'video/mp4');
      expect(MimeMap.intentMimeType('a.flac'), 'audio/flac');
      expect(MimeMap.intentMimeType('a.jpg'), 'image/jpeg');
    });
  });

  group('kindOf', () {
    test('classifies each family', () {
      expect(MimeMap.kindOf('a.mkv'), MediaKind.video);
      expect(MimeMap.kindOf('a.flac'), MediaKind.audio);
      expect(MimeMap.kindOf('a.heic'), MediaKind.image);
      expect(MimeMap.kindOf('a.srt'), MediaKind.subtitle);
      expect(MimeMap.kindOf('a.pdf'), MediaKind.other);
      expect(MimeMap.kindOf('a.unknown'), MediaKind.other);
    });
  });

  group('isSubtitle', () {
    test('covers exactly the extensions section 4.4.1 lists', () {
      for (final ext in ['srt', 'ass', 'ssa', 'vtt', 'sub', 'idx']) {
        expect(MimeMap.isSubtitle('movie.$ext'), isTrue, reason: ext);
      }
      expect(MimeMap.isSubtitle('movie.mkv'), isFalse);
      expect(MimeMap.isSubtitle('movie.txt'), isFalse);
    });

    test('is case-insensitive', () {
      expect(MimeMap.isSubtitle('movie.SRT'), isTrue);
    });
  });

  test('isVideo', () {
    expect(MimeMap.isVideo('a.mkv'), isTrue);
    expect(MimeMap.isVideo('a.flac'), isFalse);
    expect(MimeMap.isVideo('a.srt'), isFalse);
  });
}

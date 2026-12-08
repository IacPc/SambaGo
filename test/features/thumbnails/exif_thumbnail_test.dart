// Section 4.2's fast path: "First read the first 64-128 KiB and extract the
// embedded EXIF thumbnail if present."
//
// Two halves. The first works on real camera-style files produced by
// exiftool, which is what the feature actually meets. The second feeds the
// parser bytes built here -- big-endian files, SHORT-typed tags, truncated
// heads, markers that lie about their length -- because those are the cases a
// real fixture cannot produce on demand and are exactly where a hand-written
// binary parser goes wrong.
//
// Nothing in here is allowed to throw. These are bytes off a network share.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/thumbnails/application/exif_thumbnail.dart';

void main() {
  group('a real photo with an embedded thumbnail', () {
    late Uint8List photo;

    setUpAll(() {
      // 1200x800, orientation 6, with a 1413-byte JPEG thumbnail written by
      // exiftool -- the shape a phone produces.
      photo = File('test/fixtures/photo_with_thumb.jpg').readAsBytesSync();
    });

    test('the thumbnail is found', () {
      final found = ExifThumbnailReader.read(photo);

      expect(found, isNotNull);
      expect(found!.bytes, isNotEmpty);
    });

    test('and it is a complete JPEG, not a slice of the photo', () {
      // The classic failure of this parser is treating IFD offsets as
      // file-relative instead of TIFF-relative, which yields bytes from the
      // middle of the image: plausible-looking, and not decodable.
      final found = ExifThumbnailReader.read(photo)!;

      expect(found.bytes.sublist(0, 2), [0xFF, 0xD8]);
      expect(found.bytes.sublist(found.bytes.length - 2), [0xFF, 0xD9]);
    });

    test('and it is far smaller than the photo, which is the point', () {
      // A tile from 1.4 KB instead of 31 KB here, and instead of 40 MB on a
      // real camera file. If this ever stops holding, the fast path is not
      // fast.
      final found = ExifThumbnailReader.read(photo)!;

      expect(found.bytes.length, lessThan(photo.length ~/ 10));
    });

    test('the orientation comes with it', () {
      // The reason this returns a record and not bytes. The embedded JPEG
      // carries no orientation tag of its own, so without IFD0's tag every
      // portrait photo in the grid would sit on its side.
      final found = ExifThumbnailReader.read(photo)!;

      expect(found.orientation, 6);
      expect(found.quarterTurns, 1);
    });

    test('64 KiB is enough, which is the lower bound in the spec', () {
      // EXIF sits at the front of the file, so the cheaper fetch works. Worth
      // pinning: if a future change moved the search later, this would be the
      // test that noticed.
      final head = Uint8List.sublistView(photo, 0, 64 * 1024);

      expect(ExifThumbnailReader.read(head), isNotNull);
    });
  });

  group('a real photo without one', () {
    test('returns null rather than inventing something', () {
      final photo = File('test/fixtures/photo_without_thumb.jpg')
          .readAsBytesSync();

      expect(ExifThumbnailReader.read(photo), isNull);
    });

    test('a JPEG with no EXIF at all returns null', () {
      // orient1.jpg has an EXIF block; a plain re-encode has none. Both must
      // be null, not an exception.
      final plain = Uint8List.fromList([
        0xFF, 0xD8, // SOI
        0xFF, 0xDB, 0x00, 0x04, 0x00, 0x00, // a DQT, contents irrelevant
        0xFF, 0xDA, 0x00, 0x02, // SOS: image data starts
      ]);

      expect(ExifThumbnailReader.read(plain), isNull);
    });
  });

  group('orientation, mapped to quarter turns', () {
    test('the four rotations are honoured', () {
      expect(_thumb(1).quarterTurns, 0);
      expect(_thumb(3).quarterTurns, 2);
      expect(_thumb(6).quarterTurns, 1);
      expect(_thumb(8).quarterTurns, 3);
    });

    test('the mirrored ones are shown unmirrored, not sideways', () {
      // 2, 4, 5 and 7 flip as well as turn. Essentially no camera writes
      // them, and a mirrored tile is a far smaller error than a sideways one.
      for (final value in [2, 4, 5, 7]) {
        expect(_thumb(value).quarterTurns, 0, reason: 'orientation $value');
      }
    });
  });

  group('byte order', () {
    test('a little-endian file is read', () {
      final bytes = _jpegWithExif(littleEndian: true, orientation: 6);

      final found = ExifThumbnailReader.read(bytes);

      expect(found, isNotNull);
      expect(found!.orientation, 6);
      expect(found.bytes, _syntheticThumbnail);
    });

    test('a big-endian one is too', () {
      // `MM` files come off some scanners and older Nikons. A parser that
      // assumed little-endian would read the magic number as 0x2A00 and bail,
      // which at least fails safe -- but a parser that skipped the magic
      // check would read every offset byte-swapped.
      final bytes = _jpegWithExif(littleEndian: false, orientation: 8);

      final found = ExifThumbnailReader.read(bytes);

      expect(found, isNotNull);
      expect(found!.orientation, 8);
      expect(found.bytes, _syntheticThumbnail);
    });

    test('a SHORT tag is not read as a LONG', () {
      // Orientation is a SHORT, whose two bytes sit in the *low* half of the
      // 4-byte value field. Reading it as a LONG on a big-endian file gives
      // 0x00060000 rather than 6 -- the single likeliest bug in this parser,
      // and invisible on little-endian files.
      final bytes = _jpegWithExif(littleEndian: false, orientation: 6);

      expect(ExifThumbnailReader.read(bytes)!.orientation, 6);
    });

    test('nonsense in the byte-order field is rejected', () {
      final bytes = _jpegWithExif(littleEndian: true, orientation: 1);
      // Overwrite `II` with something that is neither.
      final broken = Uint8List.fromList(bytes)
        ..[_tiffBase] = 0x58
        ..[_tiffBase + 1] = 0x58;

      expect(ExifThumbnailReader.read(broken), isNull);
    });

    test('a wrong magic number is rejected', () {
      final bytes = _jpegWithExif(littleEndian: true, orientation: 1);
      final broken = Uint8List.fromList(bytes)..[_tiffBase + 2] = 0x2B;

      expect(ExifThumbnailReader.read(broken), isNull);
    });
  });

  group('hostile and broken input', () {
    test('an empty buffer', () {
      expect(ExifThumbnailReader.read(Uint8List(0)), isNull);
    });

    test('something that is not a JPEG at all', () {
      expect(
        ExifThumbnailReader.read(Uint8List.fromList([1, 2, 3, 4, 5, 6])),
        isNull,
      );
    });

    test('a head that stops inside the thumbnail', () {
      // The real case this guards: a file with a huge maker note can push the
      // thumbnail past 128 KiB. A truncated JPEG decodes to a grey box, so
      // "absent" is the right answer and a second fetch is the caller's
      // business.
      final whole = _jpegWithExif(littleEndian: true, orientation: 1);
      final short = Uint8List.sublistView(whole, 0, whole.length - 20);

      expect(ExifThumbnailReader.read(short), isNull);
    });

    test('a head that stops inside the IFD', () {
      final whole = _jpegWithExif(littleEndian: true, orientation: 1);
      final short = Uint8List.sublistView(whole, 0, _tiffBase + 10);

      expect(ExifThumbnailReader.read(short), isNull);
    });

    test('a segment that claims a length of zero', () {
      // A length under 2 is malformed: it counts its own two bytes. The
      // reader rejects it rather than stepping over it.
      //
      // Deliberately not claimed here: that this prevents a hang. It does
      // not -- the loop advances by `2 + length`, so by at least 2 whatever
      // the segment says -- and removing the guard does not change this
      // test's result. It is kept as a bound on where the cursor may land,
      // not as a liveness fix.
      const bytes = [0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x00, 0xFF, 0xD9];

      expect(ExifThumbnailReader.read(Uint8List.fromList(bytes)), isNull);
    });

    test('an IFD claiming more entries than the buffer holds', () {
      final bytes = Uint8List.fromList(
        _jpegWithExif(littleEndian: true, orientation: 1),
      );
      // IFD0's entry count, little-endian, set to 60000.
      const ifd0 = _tiffBase + 8;
      bytes[ifd0] = 0x60;
      bytes[ifd0 + 1] = 0xEA;

      expect(ExifThumbnailReader.read(bytes), isNull);
    });

    test('a thumbnail offset pointing outside the file', () {
      final bytes = Uint8List.fromList(
        _jpegWithExif(littleEndian: true, orientation: 1),
      );
      // Find IFD1's 0x0201 entry and point it a long way away.
      final at = _findTagOffset(bytes, 0x0201);
      bytes.buffer.asByteData().setUint32(at + 8, 0xFFFFFF, Endian.little);

      expect(ExifThumbnailReader.read(bytes), isNull);
    });

    test('a thumbnail length of zero', () {
      final bytes = Uint8List.fromList(
        _jpegWithExif(littleEndian: true, orientation: 1),
      );
      final at = _findTagOffset(bytes, 0x0202);
      bytes.buffer.asByteData().setUint32(at + 8, 0, Endian.little);

      expect(ExifThumbnailReader.read(bytes), isNull);
    });

    test('a thumbnail that is not itself a JPEG', () {
      // IFD1 may describe an uncompressed RGB strip instead, which
      // `Image.memory` cannot decode. Better to fall through to the slow path
      // than to hand the widget bytes it will reject.
      final bytes = Uint8List.fromList(
        _jpegWithExif(littleEndian: true, orientation: 1),
      );
      final at = _findTagOffset(bytes, 0x0201);
      final offset = bytes.buffer.asByteData().getUint32(at + 8, Endian.little);
      bytes[_tiffBase + offset] = 0x00;

      expect(ExifThumbnailReader.read(bytes), isNull);
    });

    test('an EXIF block with no IFD1 at all', () {
      final bytes = Uint8List.fromList(
        _jpegWithExif(littleEndian: true, orientation: 1),
      );
      // IFD0's "next IFD" link, zeroed: the file has no thumbnail IFD.
      const link = _tiffBase + 8 + 2 + _ifd0Entries * 12;
      bytes.buffer.asByteData().setUint32(link, 0, Endian.little);

      expect(ExifThumbnailReader.read(bytes), isNull);
    });

    test(r'the bytes `Exif\0\0` inside image data are not parsed', () {
      // The reason the marker chain is walked rather than searched: that
      // string can occur in compressed image data, and a false positive would
      // be parsed as a TIFF header.
      const bytes = [
        0xFF, 0xD8,
        0xFF, 0xDA, 0x00, 0x02, // SOS
        0x45, 0x78, 0x69, 0x66, 0x00, 0x00, // "Exif\0\0" in the scan
        0x49, 0x49, 0x2A, 0x00, 0x08, 0x00, 0x00, 0x00,
      ];

      expect(ExifThumbnailReader.read(Uint8List.fromList(bytes)), isNull);
    });

    test('every truncation of a real photo is survivable', () {
      // The blunt version of every test above: no prefix of a real file may
      // throw. This is what actually runs when a fetch is cut short.
      final photo = File('test/fixtures/photo_with_thumb.jpg')
          .readAsBytesSync();

      for (var length = 0; length <= photo.length; length += 97) {
        expect(
          () =>
              ExifThumbnailReader.read(Uint8List.sublistView(photo, 0, length)),
          returnsNormally,
          reason: 'truncated to $length bytes',
        );
      }
    });

    test('and so is every single-byte corruption of its header', () {
      final photo = File('test/fixtures/photo_with_thumb.jpg')
          .readAsBytesSync();

      for (var at = 0; at < 2048; at++) {
        final broken = Uint8List.fromList(photo)..[at] ^= 0xFF;
        expect(
          () => ExifThumbnailReader.read(broken),
          returnsNormally,
          reason: 'byte $at flipped',
        );
      }
    });
  });
}

/// A thumbnail with the given orientation, for the mapping tests.
ExifThumbnail _thumb(int orientation) =>
    ExifThumbnail(bytes: Uint8List(0), orientation: orientation);

/// The smallest thing that passes the "is it a JPEG" check.
final _syntheticThumbnail = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);

/// How many entries the synthetic IFD0 carries.
const _ifd0Entries = 1;

/// Where the TIFF header starts in a buffer from [_jpegWithExif].
///
/// SOI (2) + APP1 marker and length (4) + `Exif\0\0` (6).
const _tiffBase = 12;

/// Builds a JPEG whose EXIF holds one thumbnail, in the given byte order.
///
/// Hand-built because the cases that matter -- big-endian, a truncated head, a
/// zero-length segment -- cannot be asked of exiftool, and because a parser
/// tested only against files from one writer is tested against one writer's
/// habits.
Uint8List _jpegWithExif({
  required bool littleEndian,
  required int orientation,
}) {
  final endian = littleEndian ? Endian.little : Endian.big;

  // Laid out relative to the TIFF header:
  //   0  : byte order, magic, IFD0 offset   (8 bytes)
  //   8  : IFD0: 1 entry (orientation)      (2 + 12 + 4 bytes)
  //   26 : IFD1: 2 entries (offset, length) (2 + 24 + 4 bytes)
  //   56 : the thumbnail
  const ifd0At = 8;
  const ifd1At = 26;
  const thumbnailAt = 56;

  final tiff = ByteData(thumbnailAt + _syntheticThumbnail.length);

  if (littleEndian) {
    tiff
      ..setUint8(0, 0x49)
      ..setUint8(1, 0x49);
  } else {
    tiff
      ..setUint8(0, 0x4D)
      ..setUint8(1, 0x4D);
  }
  tiff
    ..setUint16(2, 42, endian)
    ..setUint32(4, ifd0At, endian)
    // IFD0.
    ..setUint16(ifd0At, _ifd0Entries, endian)
    ..setUint16(ifd0At + 2, 0x0112, endian) // Orientation
    ..setUint16(ifd0At + 4, 3, endian) // SHORT
    ..setUint32(ifd0At + 6, 1, endian) // one value
    ..setUint16(ifd0At + 10, orientation, endian) // in the low half
    ..setUint32(ifd0At + 14, ifd1At, endian) // next IFD
    // IFD1.
    ..setUint16(ifd1At, 2, endian)
    ..setUint16(ifd1At + 2, 0x0201, endian) // JPEGInterchangeFormat
    ..setUint16(ifd1At + 4, 4, endian) // LONG
    ..setUint32(ifd1At + 6, 1, endian)
    ..setUint32(ifd1At + 10, thumbnailAt, endian)
    ..setUint16(ifd1At + 14, 0x0202, endian) // JPEGInterchangeFormatLength
    ..setUint16(ifd1At + 16, 4, endian) // LONG
    ..setUint32(ifd1At + 18, 1, endian)
    ..setUint32(ifd1At + 22, _syntheticThumbnail.length, endian)
    ..setUint32(ifd1At + 26, 0, endian); // no further IFD

  final tiffBytes = tiff.buffer.asUint8List()
    ..setRange(
      thumbnailAt,
      thumbnailAt + _syntheticThumbnail.length,
      _syntheticThumbnail,
    );

  // `Exif\0\0` plus the TIFF block, and the segment length counts itself.
  final payload = <int>[0x45, 0x78, 0x69, 0x66, 0x00, 0x00, ...tiffBytes];
  final segmentLength = payload.length + 2;

  return Uint8List.fromList([
    0xFF, 0xD8, // SOI
    0xFF, 0xE1, // APP1
    (segmentLength >> 8) & 0xFF, segmentLength & 0xFF,
    ...payload,
    0xFF, 0xD9, // EOI
  ]);
}

/// Where the 12-byte IFD entry for [tag] starts, as a buffer offset.
int _findTagOffset(Uint8List bytes, int tag) {
  final data = ByteData.sublistView(bytes);
  for (var at = _tiffBase; at + 12 <= bytes.length; at += 2) {
    if (data.getUint16(at, Endian.little) == tag) return at;
  }
  throw StateError('tag ${tag.toRadixString(16)} is not in this buffer');
}

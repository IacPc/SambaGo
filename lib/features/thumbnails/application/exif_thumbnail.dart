/// Pulling the embedded thumbnail out of a JPEG's EXIF block.
library;

import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

/// A thumbnail found inside a photo, and how it must be turned.
@immutable
final class ExifThumbnail {
  /// Creates a thumbnail.
  const new({required this.bytes, required this.orientation});

  /// The embedded image, a complete JPEG of its own.
  final Uint8List bytes;

  /// The EXIF orientation tag that applies to it, 1 to 8.
  ///
  /// This is the whole reason the reader returns a record rather than bytes.
  /// The embedded thumbnail is a *standalone* JPEG and usually carries no
  /// orientation tag of its own, so Flutter's decoder -- which does apply the
  /// tag when it is there -- leaves it as stored. A portrait photo from a
  /// phone held upright is stored landscape with orientation 6, and its
  /// thumbnail is stored landscape too. Showing it unrotated puts every
  /// portrait photo in the grid on its side.
  final int orientation;

  /// Quarter-turns clockwise needed to display it upright.
  ///
  /// Only the four rotations are honoured. Orientations 2, 4, 5 and 7 are
  /// mirrored, which essentially no camera produces, and a mirrored thumbnail
  /// shown unmirrored is a far smaller error than one shown sideways.
  int get quarterTurns => switch (orientation) {
    3 => 2,
    6 => 1,
    8 => 3,
    _ => 0,
  };
}

/// Reads the EXIF thumbnail from the head of a JPEG.
///
/// Section 4.2: "First read the first 64-128 KiB and extract the embedded EXIF
/// thumbnail if present." That is the fast path worth having -- a 40 MB photo
/// yields a grid tile from 64 KiB, which is three orders of magnitude less
/// traffic than decoding the whole thing.
///
/// Written by hand rather than taken from a package because the job is small
/// and the input is hostile: these are bytes off a network share, and a
/// malformed or truncated header must produce null, never an exception and
/// never an out-of-range read. Every offset below is bounds-checked against
/// the buffer actually in hand.
abstract final class ExifThumbnailReader {
  static final _log = Logger('thumbnails.exif');

  /// How much of a file to ask for. Section 4.2's upper bound.
  ///
  /// EXIF lives immediately after the SOI marker and a thumbnail is a few
  /// kilobytes, so 128 KiB is generous. It is the upper figure because the
  /// cost of guessing low is a second round trip.
  static const int headBytes = 128 * 1024;

  /// The thumbnail in [head], or null when there is none to be had.
  ///
  /// [head] may be a prefix of the file; a thumbnail that runs past its end is
  /// treated as absent rather than returned truncated.
  static ExifThumbnail? read(Uint8List head) {
    try {
      return _read(head);
    } on Object {
      // Defence in depth. The parser below is written not to throw, but it
      // parses attacker-influenced bytes, and a grid of tiles is not the
      // place to discover a missed bound.
      _log.fine('a malformed EXIF header');
      return null;
    }
  }

  static ExifThumbnail? _read(Uint8List head) {
    // SOI.
    if (head.length < 4 || head[0] != 0xFF || head[1] != 0xD8) return null;

    final exif = _findExifSegment(head);
    if (exif == null) return null;

    final tiff = _TiffReader.at(head, exif);
    if (tiff == null) return null;

    final ifd0 = tiff.ifdAt(tiff.firstIfdOffset);
    if (ifd0 == null) return null;

    // IFD1 holds the thumbnail; IFD0 holds the orientation that applies to
    // both. A file with one and not the other is common enough to handle.
    final orientation = ifd0.entries[_orientationTag]?.value ?? 1;
    if (ifd0.nextIfdOffset == 0) return null;

    final ifd1 = tiff.ifdAt(ifd0.nextIfdOffset);
    if (ifd1 == null) return null;

    final start = ifd1.entries[_thumbnailOffsetTag]?.value;
    final length = ifd1.entries[_thumbnailLengthTag]?.value;
    if (start == null || length == null || length <= 0) return null;

    // Offsets inside the TIFF block are relative to the TIFF header, not to
    // the file. Getting this wrong reads from the middle of the image.
    final from = tiff.base + start;
    final to = from + length;
    if (from < 0 || to > head.length) {
      // The head we fetched stops short of the thumbnail. Rare -- EXIF is at
      // the front -- but a 128 KiB prefix of a file with a huge maker note
      // can do it, and a truncated JPEG shows as a grey box.
      _log.fine('the EXIF thumbnail runs past the fetched head');
      return null;
    }

    final bytes = Uint8List.sublistView(head, from, to);
    // It must itself be a JPEG. IFD1 can describe an uncompressed RGB
    // thumbnail instead, which is a different format entirely and which
    // `Image.memory` would reject.
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) {
      _log.fine('the EXIF thumbnail is not a JPEG');
      return null;
    }

    return ExifThumbnail(
      bytes: Uint8List.fromList(bytes),
      orientation: orientation >= 1 && orientation <= 8 ? orientation : 1,
    );
  }

  /// The offset of the TIFF header inside an `Exif\0\0` APP1 segment.
  ///
  /// Walks the JPEG's marker chain rather than searching for the bytes
  /// `Exif\0\0`: that string can occur inside image data, and a false
  /// positive would be parsed as a TIFF header.
  static int? _findExifSegment(Uint8List head) {
    var at = 2;
    while (at + 4 <= head.length) {
      if (head[at] != 0xFF) return null;
      final marker = head[at + 1];

      // Standalone markers carry no length.
      if (marker == 0xD8 ||
          marker == 0x01 ||
          (marker >= 0xD0 && marker <= 0xD7)) {
        at += 2;
        continue;
      }
      // Start of scan: image data begins, and EXIF is not after it.
      if (marker == 0xDA || marker == 0xD9) return null;

      final length = (head[at + 2] << 8) | head[at + 3];
      // A segment length counts its own two bytes, so anything under 2 is
      // malformed. Rejecting it outright rather than stepping over it: the
      // cursor would land mid-segment and read a length out of image data.
      // The loop itself cannot hang either way, since it advances by
      // `2 + length` and so by at least 2.
      if (length < 2) return null;

      if (marker == 0xE1 && at + 4 + 6 <= head.length) {
        const signature = [0x45, 0x78, 0x69, 0x66, 0x00, 0x00];
        var matches = true;
        for (var i = 0; i < signature.length; i++) {
          if (head[at + 4 + i] != signature[i]) {
            matches = false;
            break;
          }
        }
        if (matches) return at + 4 + 6;
      }
      at += 2 + length;
    }
    return null;
  }

  static const _orientationTag = 0x0112;
  static const _thumbnailOffsetTag = 0x0201;
  static const _thumbnailLengthTag = 0x0202;
}

/// One IFD entry, reduced to the scalar this reader needs.
@immutable
final class _Entry {
  const new(this.value);

  final int value;
}

/// An IFD: its entries, and where the next one is.
@immutable
final class _Ifd {
  const new({required this.entries, required this.nextIfdOffset});

  final Map<int, _Entry> entries;
  final int nextIfdOffset;
}

/// Reads the TIFF block an EXIF segment contains.
final class _TiffReader {
  const new _({
    required this.bytes,
    required this.base,
    required this.littleEndian,
    required this.firstIfdOffset,
  });

  /// Validates the TIFF header at [base], or returns null.
  static _TiffReader? at(Uint8List bytes, int base) {
    if (base + 8 > bytes.length) return null;

    final bool littleEndian;
    if (bytes[base] == 0x49 && bytes[base + 1] == 0x49) {
      littleEndian = true;
    } else if (bytes[base] == 0x4D && bytes[base + 1] == 0x4D) {
      littleEndian = false;
    } else {
      return null;
    }

    final data = ByteData.sublistView(bytes);
    final endian = littleEndian ? Endian.little : Endian.big;
    // The magic number, which also confirms the byte order was read right.
    if (data.getUint16(base + 2, endian) != 42) return null;

    final offset = data.getUint32(base + 4, endian);
    return _TiffReader._(
      bytes: bytes,
      base: base,
      littleEndian: littleEndian,
      firstIfdOffset: offset,
    );
  }

  final Uint8List bytes;

  /// Where the TIFF header starts. Every offset inside is relative to it.
  final int base;

  final bool littleEndian;

  /// The offset of IFD0, relative to [base].
  final int firstIfdOffset;

  Endian get _endian => littleEndian ? Endian.little : Endian.big;

  /// The IFD at [offset], or null when it does not fit in the buffer.
  _Ifd? ifdAt(int offset) {
    final data = ByteData.sublistView(bytes);
    final start = base + offset;
    if (offset < 0 || start + 2 > bytes.length) return null;

    final count = data.getUint16(start, _endian);
    // A 12-byte entry each, then a 4-byte link to the next IFD.
    final end = start + 2 + count * 12 + 4;
    if (end > bytes.length) return null;
    // 65535 entries is 768 KiB of entries. Nothing real has more than a few
    // dozen, and the bound above already caught it, but the explicit cap says
    // so.
    if (count > 512) return null;

    final entries = <int, _Entry>{};
    for (var i = 0; i < count; i++) {
      final at = start + 2 + i * 12;
      final tag = data.getUint16(at, _endian);
      final type = data.getUint16(at + 2, _endian);
      // Only the two integer types the three tags of interest use. A SHORT's
      // value sits in the low half of the 4-byte value field, which on a
      // big-endian file is *not* where a LONG's is -- reading a SHORT as a
      // LONG is the classic way to get 0x00060000 instead of 6.
      final value = switch (type) {
        3 => data.getUint16(at + 8, _endian),
        4 => data.getUint32(at + 8, _endian),
        _ => null,
      };
      if (value != null) entries[tag] = _Entry(value);
    }

    return _Ifd(
      entries: entries,
      nextIfdOffset: data.getUint32(start + 2 + count * 12, _endian),
    );
  }
}

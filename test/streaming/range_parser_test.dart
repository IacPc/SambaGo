import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/streaming/range_parser.dart';

void main() {
  group('RangeParser', () {
    const total = 1000;

    test('absent header means serve the whole body', () {
      final parsed = RangeParser.parse(null, total);
      expect(parsed.outcome, RangeOutcome.absent);
      expect(parsed.isPartial, isFalse);
    });

    test("AVPlayer's opening probe yields exactly two bytes", () {
      // Section 4.4.1: this must become a 206 with two bytes, never a 200.
      final parsed = RangeParser.parse('bytes=0-1', total);
      expect(parsed.outcome, RangeOutcome.satisfiable);
      expect(parsed.first, const ByteRange(0, 1));
      expect(parsed.first.length, 2);
      expect(parsed.first.contentRange(total), 'bytes 0-1/1000');
    });

    test('open-ended range reaches the last byte', () {
      // How ffmpeg-based players (VLC, mpv, media_kit) usually open a file.
      final parsed = RangeParser.parse('bytes=0-', total);
      expect(parsed.first, const ByteRange(0, 999));
      expect(parsed.first.length, total);
    });

    test('open-ended range from the middle', () {
      final parsed = RangeParser.parse('bytes=500-', total);
      expect(parsed.first, const ByteRange(500, 999));
      expect(parsed.first.length, 500);
    });

    test('suffix range returns the last n bytes', () {
      final parsed = RangeParser.parse('bytes=-200', total);
      expect(parsed.first, const ByteRange(800, 999));
      expect(parsed.first.length, 200);
    });

    test('suffix longer than the file clamps to the whole file', () {
      final parsed = RangeParser.parse('bytes=-5000', total);
      expect(parsed.first, const ByteRange(0, 999));
    });

    test('suffix of zero is valid syntax but unsatisfiable', () {
      expect(
        RangeParser.parse('bytes=-0', total).outcome,
        RangeOutcome.unsatisfiable,
      );
    });

    test('end past EOF is clamped, not refused', () {
      final parsed = RangeParser.parse('bytes=900-5000', total);
      expect(parsed.outcome, RangeOutcome.satisfiable);
      expect(parsed.first, const ByteRange(900, 999));
    });

    test('start past EOF is unsatisfiable', () {
      expect(
        RangeParser.parse('bytes=1000-', total).outcome,
        RangeOutcome.unsatisfiable,
      );
      expect(
        RangeParser.parse('bytes=5000-6000', total).outcome,
        RangeOutcome.unsatisfiable,
      );
    });

    test('a backwards range is malformed, not unsatisfiable', () {
      // RFC 9110: last-pos < first-pos is invalid syntax, and an invalid
      // Range header must be ignored -- so this is a 200, not a 416.
      expect(
        RangeParser.parse('bytes=500-100', total).outcome,
        RangeOutcome.malformed,
      );
    });

    test('the last byte of the file is satisfiable', () {
      final parsed = RangeParser.parse('bytes=999-999', total);
      expect(parsed.first, const ByteRange(999, 999));
      expect(parsed.first.length, 1);
    });

    group('multi-range', () {
      test('parses every range in order', () {
        final parsed = RangeParser.parse('bytes=0-1,500-599', total);
        expect(parsed.outcome, RangeOutcome.satisfiable);
        expect(parsed.isMultiRange, isTrue);
        expect(parsed.ranges, const [
          ByteRange(0, 1),
          ByteRange(500, 599),
        ]);
      });

      test('serves the first range, which is the documented choice', () {
        final parsed = RangeParser.parse('bytes=10-20,30-40', total);
        expect(parsed.first, const ByteRange(10, 20));
      });

      test('drops the unsatisfiable parts but keeps the rest', () {
        final parsed = RangeParser.parse('bytes=0-9,5000-6000', total);
        expect(parsed.outcome, RangeOutcome.satisfiable);
        expect(parsed.ranges, const [ByteRange(0, 9)]);
      });

      test('is unsatisfiable only when every part is', () {
        expect(
          RangeParser.parse('bytes=5000-,6000-', total).outcome,
          RangeOutcome.unsatisfiable,
        );
      });

      test('one malformed part invalidates the whole header', () {
        expect(
          RangeParser.parse('bytes=0-9,500-100', total).outcome,
          RangeOutcome.malformed,
        );
      });

      test('too many ranges is refused outright', () {
        final many =
            List.generate(RangeParser.maxRanges + 1, (i) => '$i-$i')
                .join(',');
        expect(
          RangeParser.parse('bytes=$many', total).outcome,
          RangeOutcome.malformed,
        );
      });
    });

    group('garbage is malformed and therefore ignored', () {
      for (final header in <String>[
        '',
        '   ',
        'bytes',
        'bytes=',
        'bytes=-',
        'bytes=abc-def',
        'bytes=1-2-3',
        'bytes=0-1,',
        'bytes=,0-1',
        'bytes=+5-10',
        'bytes=0x10-0x20',
        'bytes= 0 - 1 x',
        'items=0-1',
        '0-1',
        'bytes=99999999999999999999-',
      ]) {
        test('"$header"', () {
          final parsed = RangeParser.parse(header, total);
          expect(
            parsed.outcome,
            RangeOutcome.malformed,
            reason: 'a malformed Range must be ignored, giving a 200',
          );
        });
      }

      test('whitespace around a valid spec is tolerated', () {
        final parsed = RangeParser.parse(' bytes = 0 - 1 ', total);
        expect(parsed.outcome, RangeOutcome.satisfiable);
        expect(parsed.first, const ByteRange(0, 1));
      });

      test('the unit is matched case-insensitively', () {
        expect(
          RangeParser.parse('BYTES=0-1', total).outcome,
          RangeOutcome.satisfiable,
        );
      });
    });

    group('empty resource', () {
      test('every range is unsatisfiable', () {
        expect(
          RangeParser.parse('bytes=0-', 0).outcome,
          RangeOutcome.unsatisfiable,
        );
        expect(
          RangeParser.parse('bytes=0-0', 0).outcome,
          RangeOutcome.unsatisfiable,
        );
        expect(
          RangeParser.parse('bytes=-1', 0).outcome,
          RangeOutcome.unsatisfiable,
        );
      });
    });

    test('a single-byte file is addressable', () {
      final parsed = RangeParser.parse('bytes=0-0', 1);
      expect(parsed.first, const ByteRange(0, 0));
      expect(parsed.first.length, 1);
    });
  });
}

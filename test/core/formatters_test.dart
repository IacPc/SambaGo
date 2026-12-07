// Section 8 asks for locale-aware sizes and dates. The separator differs
// between en and it, which is the part a hand-rolled formatter gets wrong.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/formatters.dart';

void main() {
  group('fileSize', () {
    test('shows bytes whole', () {
      expect(Formatters.fileSize(0, locale: 'en'), '0 B');
      expect(Formatters.fileSize(1, locale: 'en'), '1 B');
      expect(Formatters.fileSize(1023, locale: 'en'), '1,023 B');
    });

    test('uses binary multiples, labelled as binary', () {
      // A file manager that divides by 1024 and writes "KB" is off by 2.4%
      // and rising, which a user notices when the same file reads
      // differently here and on their desktop.
      expect(Formatters.fileSize(1024, locale: 'en'), '1.0 KiB');
      expect(Formatters.fileSize(1024 * 1024, locale: 'en'), '1.0 MiB');
      expect(Formatters.fileSize(1024 * 1024 * 1024, locale: 'en'), '1.0 GiB');
    });

    test('drops the decimal once the number is big enough not to need it', () {
      expect(Formatters.fileSize(9 * 1024, locale: 'en'), '9.0 KiB');
      expect(Formatters.fileSize(20 * 1024, locale: 'en'), '20 KiB');
    });

    test('follows the locale for the decimal separator', () {
      expect(Formatters.fileSize(1536, locale: 'en'), '1.5 KiB');
      expect(Formatters.fileSize(1536, locale: 'it'), '1,5 KiB');
    });

    test('follows the locale for the thousands separator', () {
      expect(Formatters.fileSize(1023, locale: 'en'), '1,023 B');
      expect(Formatters.fileSize(1023, locale: 'it'), '1.023 B');
    });

    test('stops at the largest unit it knows', () {
      final huge = Formatters.fileSize(
        1024 * 1024 * 1024 * 1024 * 1024 * 4,
        locale: 'en',
      );
      expect(huge, contains('PiB'));
    });

    test('treats a negative size as zero rather than rendering nonsense', () {
      expect(Formatters.fileSize(-1, locale: 'en'), '0 B');
    });
  });

  group('dateTime', () {
    test('renders in the device time zone, not the server', () {
      // A server reports UTC; showing UTC would put every file an hour or
      // two from when the user remembers touching it.
      final utc = DateTime.utc(2026, 3, 14, 15, 9);
      expect(
        Formatters.dateTime(utc, locale: 'en'),
        contains(utc.toLocal().hour.toString().padLeft(2, '0')),
      );
    });

    test('follows the locale for month order', () {
      final when = DateTime.utc(2026, 3, 14, 12);
      expect(Formatters.date(when, locale: 'en'), contains('Mar'));
      expect(Formatters.date(when, locale: 'it'), contains('mar'));
    });
  });

  group('friendlyDateTime', () {
    test('shows only the time for today', () {
      final now = DateTime(2026, 6, 15, 18, 30);
      final earlier = DateTime(2026, 6, 15, 9, 5);
      expect(
        Formatters.friendlyDateTime(earlier, now: now, locale: 'en'),
        '09:05',
      );
    });

    test('shows the day and time for yesterday', () {
      final now = DateTime(2026, 6, 15, 18, 30);
      final yesterday = DateTime(2026, 6, 14, 9, 5);
      final text = Formatters.friendlyDateTime(
        yesterday,
        now: now,
        locale: 'en',
      );
      expect(text, contains('09:05'));
      expect(text, contains('14'));
    });

    test('falls back to a full date once it is not recent', () {
      // "3 months ago" is not useful; by then what the user wants is the
      // actual date.
      final now = DateTime(2026, 6, 15, 18, 30);
      final old = DateTime(2025, 2, 3, 9, 5);
      final text = Formatters.friendlyDateTime(old, now: now, locale: 'en');
      expect(text, contains('2025'));
      expect(text, isNot(contains('09:05')));
    });
  });

  group('shortDuration', () {
    test('minutes and seconds, zero-padded', () {
      expect(Formatters.shortDuration(const Duration(minutes: 4, seconds: 5)),
          '4:05');
      expect(Formatters.shortDuration(const Duration(seconds: 59)), '0:59');
    });

    test('hours once there are any', () {
      expect(
        Formatters.shortDuration(
          const Duration(hours: 1, minutes: 2, seconds: 3),
        ),
        '1:02:03',
      );
      expect(
        Formatters.shortDuration(const Duration(hours: 10)),
        '10:00:00',
      );
    });

    test('never counts down to zero while bytes are still moving', () {
      // A countdown that reads 0:00 and keeps going looks stuck, so anything
      // under a second rounds up rather than down.
      expect(Formatters.shortDuration(Duration.zero), '0:01');
      expect(
        Formatters.shortDuration(const Duration(milliseconds: 400)),
        '0:01',
      );
    });
  });

}

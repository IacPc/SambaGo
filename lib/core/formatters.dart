/// Locale-aware formatting for the sizes and dates the browser shows.
library;

import 'dart:async';

import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:intl/intl.dart';

/// Formats byte counts and timestamps for display.
///
/// Section 8 asks for locale-aware sizes and dates. That is not only about
/// translated month names: a thousands separator is a full stop in Italian
/// and a comma in English, and getting it from `intl` rather than string
/// concatenation is the whole point of having this in one place.
abstract final class Formatters {
  /// Loads the locale data [DateFormat] needs. Call once per isolate.
  ///
  /// `flutter_localizations` registers date symbols only for the locale it
  /// has loaded, which is not enough in two places: a background isolate has
  /// no localizations at all (M2's transfer notifications run there), and
  /// formatting in any locale other than the active one throws
  /// `UninitializedLocaleData`. Doing it explicitly costs the bundle the
  /// symbol tables and buys formatting that works wherever it is called from.
  static var _dateFormattingReady = false;

  /// Prepares [DateFormat] for use. Idempotent.
  static void ensureInitialized() {
    if (_dateFormattingReady) return;
    // `initializeDateFormatting` is declared to return a `Future` but its
    // body is synchronous -- it installs the symbol and pattern maps and
    // returns an already-completed future, for API compatibility only. So
    // the data is in place by the time this returns, and awaiting it would
    // force every caller to be async for no benefit. Checked against
    // intl 0.20.2, date_symbol_data_local.dart:30.
    unawaited(initializeDateFormatting());
    _dateFormattingReady = true;
  }

  /// Byte-count units. Binary multiples, labelled as such.
  ///
  /// KiB rather than KB because the number is a true 1024-based one: a file
  /// manager that divides by 1024 and writes "KB" is off by 2.4% and rising,
  /// and the discrepancy is exactly the kind a user notices when the same
  /// file reads differently here and in their desktop file manager.
  static const _units = ['B', 'KiB', 'MiB', 'GiB', 'TiB', 'PiB'];

  /// [bytes] as a short human-readable size, in [locale].
  ///
  /// Bytes are shown whole; everything larger gets one decimal below 10 and
  /// none above, which keeps the column narrow without ever being so coarse
  /// that two visibly different files read the same.
  static String fileSize(int bytes, {String? locale}) {
    if (bytes < 0) return '${_number(0, 0, locale)} ${_units.first}';
    if (bytes < 1024) return '${_number(bytes, 0, locale)} ${_units.first}';

    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < _units.length - 1) {
      value /= 1024;
      unit++;
    }
    final decimals = value < 10 ? 1 : 0;
    return '${_number(value, decimals, locale)} ${_units[unit]}';
  }

  /// [when] as a date and time, in [locale] and the device's own time zone.
  ///
  /// A server reports modification times in UTC; showing them in UTC would
  /// put every file an hour or two away from when the user remembers touching
  /// it. [DateTime.toLocal] is what makes the column trustworthy.
  static String dateTime(DateTime when, {String? locale}) {
    ensureInitialized();
    return DateFormat.yMMMd(locale).add_Hm().format(when.toLocal());
  }

  /// [when] as a date alone, for a grid tile or a narrow column.
  static String date(DateTime when, {String? locale}) {
    ensureInitialized();
    return DateFormat.yMMMd(locale).format(when.toLocal());
  }

  /// [when] relative to [now], falling back to a date once it is not recent.
  ///
  /// "Today 14:32" is immediately useful; "3 months ago" is not, because the
  /// moment a timestamp stops being recent what the user wants is the actual
  /// date. So this only special-cases today and yesterday.
  static String friendlyDateTime(
    DateTime when, {
    DateTime? now,
    String? locale,
  }) {
    ensureInitialized();
    final local = when.toLocal();
    final today = (now ?? DateTime.now()).toLocal();
    final startOfToday = DateTime(today.year, today.month, today.day);
    final time = DateFormat.Hm(locale).format(local);
    if (!local.isBefore(startOfToday)) {
      return time;
    }
    if (!local.isBefore(startOfToday.subtract(const Duration(days: 1)))) {
      return '${DateFormat.MMMd(locale).format(local)} $time';
    }
    return DateFormat.yMMMd(locale).format(local);
  }

  /// [d] as a compact "1:02:03" or "4:05" clock, for a transfer's ETA.
  ///
  /// Digits rather than words, and no localisation of the separator: a colon
  /// reads as a duration in every locale the app ships, and "about 4 minutes
  /// remaining" is both longer than the row it has to fit in and less honest
  /// than the number it is rounding.
  ///
  /// Anything under a second is "0:01" rather than "0:00", because a countdown
  /// that reaches zero while bytes are still moving looks stuck.
  static String shortDuration(Duration d) {
    final total = d.inSeconds < 1 ? 1 : d.inSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final paddedSeconds = seconds.toString().padLeft(2, '0');
    if (hours == 0) return '$minutes:$paddedSeconds';
    return '$hours:${minutes.toString().padLeft(2, '0')}:$paddedSeconds';
  }

  static String _number(num value, int decimals, String? locale) =>
      NumberFormat.decimalPatternDigits(
        locale: locale,
        decimalDigits: decimals,
      ).format(value);
}

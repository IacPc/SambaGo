/// The path value object used everywhere a remote location is named.
///
/// Three rules from section 3.4 of the spec are enforced here rather than at
/// every call site:
///
/// * `..` is rejected, so a crafted or mistyped name cannot walk out of the
///   share it belongs to.
/// * The wire format is backslash-separated, while the `dart_smb2` API takes
///   forward slashes, so both renderings are available and neither is built
///   by hand with string concatenation.
/// * Names are compared tolerant of NFC/NFD differences, because macOS file
///   sharing hands out decomposed names and the same file would otherwise
///   appear twice or not match a cache key.
library;

import 'package:meta/meta.dart';
import 'package:samba_go/core/result.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// A path was not usable as a remote location.
final class InvalidPathFailure extends Failure {
  /// Creates an invalid-path failure describing [message].
  const new({required super.message, super.technicalDetail});
}

/// A location inside one SMB share, as a list of canonical segments.
///
/// A path is always relative to the root of its share: [segments] is empty for
/// the share root. The share and server are not part of the value, because a
/// path is only ever used together with the pool it belongs to.
@immutable
final class SmbPath implements Comparable<SmbPath> {
  const new _(this.segments);

  /// The root of the share.
  static const SmbPath root = SmbPath._([]);

  /// The path's segments, parent first, with no empty, `.` or `..` entries.
  final List<String> segments;

  /// Parses [raw], accepting either separator and tolerating repeats.
  ///
  /// Returns an [InvalidPathFailure] when [raw] contains a `..` segment, a
  /// `:` (which would name an NTFS alternate data stream) or a character SMB
  /// forbids in a filename.
  static Result<SmbPath> parse(String raw) {
    final unified = raw.replaceAll(r'\', '/');
    final parts = unified.split('/').where((s) => s.isNotEmpty).toList();
    final kept = <String>[];
    for (final part in parts) {
      if (part == '.') continue;
      if (part == '..') {
        return const Err(
          InvalidPathFailure(
            message: 'That path is not allowed',
            technicalDetail: 'a ".." segment would leave the share',
          ),
        );
      }
      final invalid = firstForbiddenCharacter(part);
      if (invalid != null) {
        return Err(
          InvalidPathFailure(
            message: 'That name contains a character SMB does not allow',
            technicalDetail: 'forbidden character: $invalid',
          ),
        );
      }
      kept.add(part);
    }
    return Ok(SmbPath._(List.unmodifiable(kept)));
  }

  /// Parses [raw] or throws [ArgumentError].
  ///
  /// For constants, tests and in-memory fixtures, where a malformed literal is
  /// a programming error rather than something to report. Production code that
  /// parses user or server input uses [parse], so that a bad path becomes a
  /// [Failure] instead of an exception.
  static SmbPath parseOrThrow(String raw) {
    final result = parse(raw);
    return switch (result) {
      Ok<SmbPath>(:final value) => value,
      Err<SmbPath>(:final failure) => throw ArgumentError.value(
        raw,
        'raw',
        failure.technicalDetail ?? failure.message,
      ),
    };
  }

  /// Characters SMB and Windows forbid in a path segment.
  static const _forbidden =
      '"*:<>?|'
      '\u0000';

  /// The first character of [segment] that SMB cannot express, or `null`.
  ///
  /// Public so that a form can reject a name *before* a request is built and
  /// explain which character is the problem. Anything needing this rule must
  /// call here rather than keep its own copy of [_forbidden]: two copies of a
  /// rule drift apart, and the one in the form would then promise something
  /// the wire does not honour.
  static String? firstForbiddenCharacter(String segment) {
    for (final rune in segment.runes) {
      if (rune < 0x20) return 'control U+${rune.toRadixString(16)}';
      final char = String.fromCharCode(rune);
      if (_forbidden.contains(char)) return char;
    }
    return null;
  }

  /// Whether this is the share root.
  bool get isRoot => segments.isEmpty;

  /// The last segment, or `''` for the share root.
  String get name => segments.isEmpty ? '' : segments.last;

  /// The containing directory, or `null` for the share root.
  SmbPath? get parent {
    if (segments.isEmpty) return null;
    return SmbPath._(List.unmodifiable(segments.take(segments.length - 1)));
  }

  /// Every ancestor from the root down to this path, inclusive.
  ///
  /// Used to build the breadcrumb bar.
  List<SmbPath> get ancestry {
    final result = <SmbPath>[root];
    for (var i = 1; i <= segments.length; i++) {
      result.add(SmbPath._(List.unmodifiable(segments.take(i))));
    }
    return result;
  }

  /// This path with [name] appended as a child segment.
  ///
  /// Returns an [InvalidPathFailure] when [name] is empty, is `.`/`..`, or
  /// holds a separator or forbidden character.
  Result<SmbPath> child(String name) {
    if (name.isEmpty || name == '.' || name == '..') {
      return const Err(InvalidPathFailure(message: 'That name is not allowed'));
    }
    if (name.contains('/') || name.contains(r'\')) {
      return const Err(
        InvalidPathFailure(
          message: 'A file name cannot contain a path separator',
        ),
      );
    }
    final invalid = firstForbiddenCharacter(name);
    if (invalid != null) {
      return Err(
        InvalidPathFailure(
          message: 'That name contains a character SMB does not allow',
          technicalDetail: 'forbidden character: $invalid',
        ),
      );
    }
    return Ok(SmbPath._(List.unmodifiable([...segments, name])));
  }

  /// The rendering `dart_smb2` expects: forward slashes, `''` for the root.
  String get libraryPath => segments.join('/');

  /// The rendering SMB uses on the wire: backslashes, `''` for the root.
  ///
  /// `dart_smb2` converts [libraryPath] itself, so this exists for log and
  /// error text that should match what a server or a packet capture shows.
  String get wirePath => segments.join(r'\');

  /// A leading-slash rendering for display, `/` for the share root.
  String get display => segments.isEmpty ? '/' : '/${segments.join('/')}';

  /// [name] in the form used for equality and cache keys.
  ///
  /// Normalising to NFC makes a decomposed name from a macOS server match the
  /// precomposed form a user typed. Case is preserved: whether a server is
  /// case-sensitive is the server's business, and folding it here would merge
  /// two genuinely different files on Samba.
  static String normalizeName(String name) =>
      _isAscii(name) ? name : unorm.nfc(name);

  /// Whether [value] is pure ASCII, and so already in NFC.
  ///
  /// ASCII has no combining marks and no decomposable code points, so an
  /// ASCII string is its own NFC form and `unorm.nfc` would return it
  /// unchanged. Checking is a scan of code units; normalising is not, and
  /// this runs once per entry per keystroke while filtering a folder. On a
  /// 10,000-entry listing the scan took filtering from 20 ms to the figure
  /// in docs/reports/M1.md.
  static bool _isAscii(String value) {
    for (var i = 0; i < value.length; i++) {
      if (value.codeUnitAt(i) >= 0x80) return false;
    }
    return true;
  }

  /// Whether [a] and [b] name the same file, ignoring NFC/NFD differences.
  static bool sameName(String a, String b) =>
      a == b || normalizeName(a) == normalizeName(b);

  /// This path with every segment normalised to NFC.
  SmbPath get normalized =>
      SmbPath._(List.unmodifiable(segments.map(normalizeName)));

  @override
  bool operator ==(Object other) {
    if (other is! SmbPath) return false;
    if (other.segments.length != segments.length) return false;
    for (var i = 0; i < segments.length; i++) {
      if (!sameName(segments[i], other.segments[i])) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(segments.map(normalizeName));

  @override
  int compareTo(SmbPath other) =>
      normalizeName(libraryPath).compareTo(normalizeName(other.libraryPath));

  @override
  String toString() => 'SmbPath($display)';
}

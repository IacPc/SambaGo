/// Parsing of HTTP `Range` headers, to RFC 9110 section 14.
///
/// The rules that matter, and that the tests in section 10.1 of the spec
/// pin down:
///
/// * A syntactically invalid `Range` makes the **whole header** invalid, and
///   the server must then ignore it and serve `200` with the full body
///   (RFC 9110 section 14.2). It is not a `416`.
/// * A syntactically valid range that cannot be met is a `416`, with
///   `Content-Range: bytes * /total`.
/// * `bytes=a-b` with `a > b` is invalid syntax, not an unsatisfiable range.
/// * `bytes=-0` is valid syntax but unsatisfiable: the last zero bytes.
/// * `bytes=a-b` where `b` is past the end is satisfiable and clamped.
/// * A range unit other than `bytes` is ignored, like an invalid header.
///
/// AVPlayer's opening `Range: bytes=0-1` must come back as a `206` carrying
/// exactly two bytes; a `200` makes it give up on the asset (section 4.4.1).
library;

import 'package:meta/meta.dart';

/// One resolved byte range, inclusive at both ends.
@immutable
final class ByteRange {
  /// Creates a range from [start] to [endInclusive].
  const new(this.start, this.endInclusive);

  /// The first byte offset, counted from 0.
  final int start;

  /// The last byte offset, included in the range.
  final int endInclusive;

  /// How many bytes the range covers.
  int get length => endInclusive - start + 1;

  /// The value for a `Content-Range` header against a [total]-byte resource.
  String contentRange(int total) => 'bytes $start-$endInclusive/$total';

  @override
  bool operator ==(Object other) =>
      other is ByteRange &&
      other.start == start &&
      other.endInclusive == endInclusive;

  @override
  int get hashCode => Object.hash(start, endInclusive);

  @override
  String toString() => 'ByteRange($start-$endInclusive)';
}

/// What a `Range` header turned out to be.
enum RangeOutcome {
  /// There was no `Range` header: serve the whole body as `200`.
  absent,

  /// The header was malformed, or named a unit other than `bytes`.
  ///
  /// RFC 9110 requires it be ignored, so this is also served as `200`.
  malformed,

  /// Every range in the header falls outside the resource: serve `416`.
  unsatisfiable,

  /// At least one range can be served: serve `206`.
  satisfiable,
}

/// The result of parsing a `Range` header against a known resource length.
@immutable
final class ParsedRange {
  const new _(this.outcome, this.ranges);

  /// No `Range` header was present.
  static const ParsedRange absent = ParsedRange._(
    RangeOutcome.absent,
    <ByteRange>[],
  );

  /// The header could not be parsed and must be ignored.
  static const ParsedRange malformed = ParsedRange._(
    RangeOutcome.malformed,
    <ByteRange>[],
  );

  /// The header parsed but asks for bytes the resource does not have.
  static const ParsedRange unsatisfiable = ParsedRange._(
    RangeOutcome.unsatisfiable,
    <ByteRange>[],
  );

  /// What kind of result this is.
  final RangeOutcome outcome;

  /// The satisfiable ranges, clamped to the resource, in header order.
  ///
  /// Empty unless [outcome] is [RangeOutcome.satisfiable].
  final List<ByteRange> ranges;

  /// Whether the response should be a `206`.
  bool get isPartial => outcome == RangeOutcome.satisfiable;

  /// Whether more than one range was asked for.
  bool get isMultiRange => ranges.length > 1;

  /// The single range to serve.
  ///
  /// Section 4.4.1 lets the server answer a multi-range request with just the
  /// first range as a `206`, which is the option this app takes: a
  /// `multipart/byteranges` body buys nothing for a video player and costs a
  /// second code path. The choice is documented in
  /// `docs/decisions/0004-streaming-server.md`.
  ByteRange get first => ranges.first;

  @override
  String toString() => 'ParsedRange(${outcome.name}, $ranges)';
}

/// Parses `Range` headers.
abstract final class RangeParser {
  /// The only range unit this server supports.
  static const unit = 'bytes';

  /// How many ranges one header may list before it is rejected.
  ///
  /// A long range list is a cheap way to make a server do a lot of work, and
  /// no real player sends more than a handful.
  static const maxRanges = 16;

  /// Parses [header] against a resource of [totalLength] bytes.
  ///
  /// [header] is the raw field value, or `null` when the request had none.
  static ParsedRange parse(String? header, int totalLength) {
    if (header == null) return ParsedRange.absent;
    final trimmed = header.trim();
    if (trimmed.isEmpty) return ParsedRange.malformed;

    final equals = trimmed.indexOf('=');
    if (equals <= 0) return ParsedRange.malformed;
    if (trimmed.substring(0, equals).trim().toLowerCase() != unit) {
      // RFC 9110: an unrecognised range unit must be ignored.
      return ParsedRange.malformed;
    }

    final specs = trimmed.substring(equals + 1).split(',');
    if (specs.length > maxRanges) return ParsedRange.malformed;

    final satisfiable = <ByteRange>[];
    var sawAny = false;
    for (final raw in specs) {
      final spec = raw.trim();
      if (spec.isEmpty) return ParsedRange.malformed;
      final parsed = _parseSpec(spec, totalLength);
      switch (parsed) {
        case _SpecResult.invalid:
          // One bad spec invalidates the entire header.
          return ParsedRange.malformed;
        case _SpecResult.unsatisfiable:
          sawAny = true;
        case _SpecResult(:final range?):
          sawAny = true;
          satisfiable.add(range);
        case _SpecResult():
          return ParsedRange.malformed;
      }
    }
    if (!sawAny) return ParsedRange.malformed;
    if (satisfiable.isEmpty) return ParsedRange.unsatisfiable;
    return ParsedRange._(
      RangeOutcome.satisfiable,
      List.unmodifiable(satisfiable),
    );
  }

  /// Parses one `first-last`, `first-` or `-suffix` spec.
  static _SpecResult _parseSpec(String spec, int totalLength) {
    final dash = spec.indexOf('-');
    if (dash < 0) return _SpecResult.invalid;
    final firstText = spec.substring(0, dash).trim();
    final lastText = spec.substring(dash + 1).trim();

    if (firstText.isEmpty) {
      // Suffix form: the last N bytes.
      final suffix = _parseDigits(lastText);
      if (suffix == null) return _SpecResult.invalid;
      // `-0` is well-formed but asks for nothing, so it cannot be met.
      if (suffix == 0 || totalLength == 0) return _SpecResult.unsatisfiable;
      final start = suffix >= totalLength ? 0 : totalLength - suffix;
      return _SpecResult.range(ByteRange(start, totalLength - 1));
    }

    final start = _parseDigits(firstText);
    if (start == null) return _SpecResult.invalid;

    if (lastText.isEmpty) {
      // Open-ended: `a-`, which ffmpeg-based players open with as `0-`.
      if (totalLength == 0 || start >= totalLength) {
        return _SpecResult.unsatisfiable;
      }
      return _SpecResult.range(ByteRange(start, totalLength - 1));
    }

    final end = _parseDigits(lastText);
    if (end == null) return _SpecResult.invalid;
    // A backwards range is a syntax error, not an unsatisfiable range.
    if (end < start) return _SpecResult.invalid;
    if (totalLength == 0 || start >= totalLength) {
      return _SpecResult.unsatisfiable;
    }
    // An end past the last byte is clamped rather than refused.
    final clampedEnd = end >= totalLength ? totalLength - 1 : end;
    return _SpecResult.range(ByteRange(start, clampedEnd));
  }

  /// Parses a run of ASCII digits, rejecting signs, spaces and overflow.
  ///
  /// `int.tryParse` would accept `+5`, `-5` and `0x10`, all of which are
  /// invalid in a range spec.
  static int? _parseDigits(String text) {
    if (text.isEmpty) return null;
    for (final code in text.codeUnits) {
      if (code < 0x30 || code > 0x39) return null;
    }
    // A 19-digit run can still overflow; reject absurd lengths outright.
    if (text.length > 18) return null;
    return int.tryParse(text);
  }
}

/// The outcome of parsing one range spec.
@immutable
final class _SpecResult {
  const new _({this.range, this.isInvalid = false});

  /// The spec parsed to a satisfiable [range].
  const new range(ByteRange range) : this._(range: range);

  /// The spec was syntactically invalid.
  static const _SpecResult invalid = _SpecResult._(isInvalid: true);

  /// The spec was valid but cannot be met.
  static const _SpecResult unsatisfiable = _SpecResult._();

  final ByteRange? range;
  final bool isInvalid;
}

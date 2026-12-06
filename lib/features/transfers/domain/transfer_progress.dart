/// Turns a stream of byte counts into a speed and an ETA fit to show a user.
library;

import 'dart:math' as math;

import 'package:meta/meta.dart';

/// A smoothed transfer rate and the estimate that follows from it.
@immutable
final class TransferRate {
  /// Creates a rate of [bytesPerSecond], with [eta] when one can be given.
  const new({required this.bytesPerSecond, this.eta});

  /// No measurement yet.
  static const TransferRate unknown = TransferRate(bytesPerSecond: 0);

  /// The smoothed rate. Zero when nothing has been measured.
  final double bytesPerSecond;

  /// How long the rest is expected to take, or `null` when unknowable.
  final Duration? eta;

  /// Whether there is a rate worth showing.
  bool get hasRate => bytesPerSecond > 0;

  @override
  bool operator ==(Object other) =>
      other is TransferRate &&
      other.bytesPerSecond == bytesPerSecond &&
      other.eta == eta;

  @override
  int get hashCode => Object.hash(bytesPerSecond, eta);

  @override
  String toString() =>
      'TransferRate(${bytesPerSecond.toStringAsFixed(0)} B/s, eta: $eta)';
}

/// Tracks one transfer's rate, smoothing it enough to be readable.
///
/// A raw rate -- bytes since the last callback, divided by the time since --
/// is useless on screen. SMB reads arrive in bursts, so the instantaneous
/// figure swings between zero and the link speed several times a second, and
/// an ETA computed from it is unreadable noise.
///
/// This keeps an exponentially weighted moving average instead, which is the
/// standard answer and needs no history buffer: each sample moves the average
/// a fraction of the way towards itself. The fraction depends on *elapsed
/// time* rather than on sample count, so a tracker fed ten times a second and
/// one fed twice a second settle at the same speed.
class TransferRateTracker {
  /// Creates a tracker with a [halfLife] of smoothing.
  ///
  /// At one half-life after a step change, the average has covered half the
  /// distance to the new value. Two seconds is a compromise found by use:
  /// shorter and the number flickers, longer and a transfer that stalls goes
  /// on claiming to be fast long enough to be a lie.
  new({this.halfLife = const Duration(seconds: 2), DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// How quickly the average forgets.
  final Duration halfLife;

  final DateTime Function() _clock;

  /// Samples closer together than this are accumulated rather than used.
  ///
  /// Two reads completing in the same millisecond would otherwise divide by
  /// an interval of zero. Waiting for a floor also keeps the average from
  /// being dominated by the timing jitter of very frequent callbacks.
  static const minimumInterval = Duration(milliseconds: 100);

  double? _bytesPerSecond;
  DateTime? _lastSampleAt;
  int? _lastBytes;
  int _pendingBytes = 0;

  /// The rate as it stands, with no ETA.
  double get bytesPerSecond => _bytesPerSecond ?? 0;

  /// Records that [bytesDone] bytes have been transferred in total.
  ///
  /// Takes a running total rather than a delta because that is what the
  /// callers have, and because a total cannot drift out of step with the
  /// item's recorded progress the way accumulated deltas can.
  void sample(int bytesDone) {
    final now = _clock();
    final previousBytes = _lastBytes;
    final previousAt = _lastSampleAt;

    if (previousBytes == null || previousAt == null) {
      _lastBytes = bytesDone;
      _lastSampleAt = now;
      return;
    }

    // A total that went backwards means the transfer restarted -- a resume
    // that had to discard its `.part` file, say. Carrying the old average
    // over would describe a transfer that no longer exists.
    if (bytesDone < previousBytes) {
      reset();
      _lastBytes = bytesDone;
      _lastSampleAt = now;
      return;
    }

    _pendingBytes += bytesDone - previousBytes;
    _lastBytes = bytesDone;

    final elapsed = now.difference(previousAt);
    if (elapsed < minimumInterval) return;

    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final instant = _pendingBytes / seconds;
    _pendingBytes = 0;
    _lastSampleAt = now;

    final current = _bytesPerSecond;
    if (current == null) {
      _bytesPerSecond = instant;
      return;
    }

    // weight = 1 - 2^(-elapsed / halfLife): the share of the distance to the
    // new sample that this interval is worth. Time-based, so an irregular
    // callback rate does not change how fast the average moves.
    final halfLives = elapsed.inMicroseconds / halfLife.inMicroseconds;
    final weight = 1 - math.pow(2, -halfLives);
    _bytesPerSecond = current + (instant - current) * weight;
  }

  /// Records that the transfer stopped, so the rate stops being claimed.
  ///
  /// Without this, pausing a transfer leaves the last rate on screen and an
  /// ETA counting down against bytes that are not moving.
  void reset() {
    _bytesPerSecond = null;
    _lastSampleAt = null;
    _lastBytes = null;
    _pendingBytes = 0;
  }

  /// The current rate, with an ETA for [bytesRemaining] when one is possible.
  TransferRate rateFor(int? bytesRemaining) {
    final rate = _bytesPerSecond;
    if (rate == null || rate <= 0) return TransferRate.unknown;
    if (bytesRemaining == null) {
      return TransferRate(bytesPerSecond: rate);
    }
    if (bytesRemaining <= 0) {
      return TransferRate(bytesPerSecond: rate, eta: Duration.zero);
    }
    final seconds = bytesRemaining / rate;
    // A transfer whose ETA is measured in days is stalled or mis-measured,
    // and "4 days remaining" reads as a bug rather than as information.
    if (seconds > const Duration(days: 1).inSeconds) {
      return TransferRate(bytesPerSecond: rate);
    }
    return TransferRate(
      bytesPerSecond: rate,
      eta: Duration(microseconds: (seconds * 1e6).round()),
    );
  }
}

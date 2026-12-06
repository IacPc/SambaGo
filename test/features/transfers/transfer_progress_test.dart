// The smoothed rate and the ETA that follows from it. Section 4.3 asks for
// "speed (smoothed)", and the reason is that a raw rate is unreadable: these
// tests pin that smoothing actually happens and that it cannot claim a speed
// for a transfer that has stopped.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';

void main() {
  late DateTime now;
  TransferRateTracker build({Duration? halfLife}) => TransferRateTracker(
    halfLife: halfLife ?? const Duration(seconds: 2),
    clock: () => now,
  );

  setUp(() => now = DateTime.utc(2026, 6, 1, 12));

  void advance(Duration d) => now = now.add(d);

  group('before anything is measured', () {
    test('there is no rate and no ETA', () {
      final tracker = build();
      expect(tracker.bytesPerSecond, 0);
      expect(tracker.rateFor(1000), TransferRate.unknown);
      expect(TransferRate.unknown.hasRate, isFalse);
    });

    test('a single sample is not enough', () {
      // One total with no earlier total gives no interval to divide by.
      final tracker = build()..sample(1000);
      expect(tracker.bytesPerSecond, 0);
    });
  });

  group('measuring', () {
    test('a steady transfer settles on its true rate', () {
      final tracker = build()..sample(0);
      // 1 MiB/s, sampled four times a second for ten seconds.
      for (var i = 1; i <= 40; i++) {
        advance(const Duration(milliseconds: 250));
        tracker.sample(i * 262144);
      }
      expect(
        tracker.bytesPerSecond,
        closeTo(1048576, 1048576 * 0.02),
        reason: 'within 2% of 1 MiB/s',
      );
    });

    test('the rate is independent of how often it is sampled', () {
      // The weight is derived from elapsed time, not from sample count, so a
      // worker reporting ten times a second and one reporting twice a second
      // must agree. Sample-count weighting is the usual bug here.
      final fast = build();
      final slow = build();
      final startedAt = now;

      fast.sample(0);
      for (var i = 1; i <= 100; i++) {
        advance(const Duration(milliseconds: 100));
        fast.sample(i * 104857);
      }
      final fastRate = fast.bytesPerSecond;

      now = startedAt;
      slow.sample(0);
      for (var i = 1; i <= 20; i++) {
        advance(const Duration(milliseconds: 500));
        slow.sample(i * 524288);
      }

      expect(slow.bytesPerSecond, closeTo(fastRate, fastRate * 0.05));
    });

    test('a burst does not become the reported rate', () {
      // This is what "smoothed" has to mean. SMB reads arrive in bursts, so
      // an unsmoothed figure swings between zero and the link speed several
      // times a second.
      final tracker = build()..sample(0);
      for (var i = 1; i <= 20; i++) {
        advance(const Duration(milliseconds: 250));
        tracker.sample(i * 25000); // 100 kB/s
      }
      final before = tracker.bytesPerSecond;

      // One 10 MB burst in a quarter second: 40 MB/s instantaneous.
      const burstRate = 40000000.0;
      advance(const Duration(milliseconds: 250));
      tracker.sample(20 * 25000 + 10000000);

      // The guarantee is the half-life, not a round number: a 250 ms
      // interval against a 2 s half-life covers 1 - 2^(-0.125), about 8.3%,
      // of the distance to the new sample. Assert that share rather than an
      // arbitrary multiple of the old rate -- the point is that the burst
      // *moves* the average by a known, small amount instead of becoming it.
      final absorbed = (tracker.bytesPerSecond - before) / (burstRate - before);
      expect(absorbed, closeTo(0.083, 0.01));
      expect(
        tracker.bytesPerSecond,
        lessThan(burstRate * 0.1),
        reason: 'nowhere near the instantaneous figure',
      );
    });

    test('samples closer than the floor are accumulated, not dropped', () {
      // Two reads completing in the same millisecond would divide by zero.
      // Accumulating keeps those bytes in the next real measurement rather
      // than losing them, so the reported rate is not systematically low.
      final tracker = build()..sample(0);
      for (var i = 1; i <= 100; i++) {
        advance(const Duration(milliseconds: 10));
        tracker.sample(i * 10000);
      }
      // 10,000 bytes per 10 ms is 1 MB/s.
      expect(tracker.bytesPerSecond, closeTo(1000000, 100000));
    });

    test('a total that goes backwards resets the average', () {
      // A resume that had to discard its .part file restarts at zero, and
      // carrying the old rate over would describe a transfer that is over.
      final tracker = build()..sample(0);
      advance(const Duration(seconds: 1));
      tracker.sample(1000000);
      expect(tracker.bytesPerSecond, greaterThan(0));

      tracker.sample(0);
      expect(tracker.bytesPerSecond, 0);
    });
  });

  group('the ETA', () {
    test('is the remaining bytes at the current rate', () {
      final tracker = build()..sample(0);
      for (var i = 1; i <= 40; i++) {
        advance(const Duration(milliseconds: 250));
        tracker.sample(i * 250000); // 1 MB/s
      }
      final rate = tracker.rateFor(10000000);
      expect(rate.eta, isNotNull);
      expect(rate.eta!.inSeconds, closeTo(10, 1));
    });

    test('is zero when there is nothing left', () {
      final tracker = build()..sample(0);
      advance(const Duration(seconds: 1));
      tracker.sample(1000);
      expect(tracker.rateFor(0).eta, Duration.zero);
    });

    test('is absent when the size is unknown', () {
      final tracker = build()..sample(0);
      advance(const Duration(seconds: 1));
      tracker.sample(1000);
      final rate = tracker.rateFor(null);
      expect(rate.hasRate, isTrue);
      expect(rate.eta, isNull, reason: 'a rate is still worth showing');
    });

    test('is withheld rather than absurd when the transfer has crawled', () {
      // "4 days remaining" reads as a bug, not as information.
      final tracker = build()..sample(0);
      advance(const Duration(seconds: 1));
      tracker.sample(10); // 10 B/s
      final rate = tracker.rateFor(10 * 1024 * 1024 * 1024);
      expect(rate.hasRate, isTrue);
      expect(rate.eta, isNull);
    });
  });

  group('reset', () {
    test('stops the tracker claiming a speed for a stopped transfer', () {
      // Without this, pausing leaves the last rate on screen and an ETA
      // counting down against bytes that are not moving.
      final tracker = build()..sample(0);
      advance(const Duration(seconds: 1));
      tracker.sample(1000000);
      expect(tracker.bytesPerSecond, greaterThan(0));

      tracker.reset();
      expect(tracker.bytesPerSecond, 0);
      expect(tracker.rateFor(1000), TransferRate.unknown);
    });

    test('a resumed transfer measures afresh', () {
      final tracker = build()..sample(0);
      advance(const Duration(seconds: 1));
      tracker
        ..sample(5000000)
        ..reset()
        // The same total again: a resumed transfer starts measuring afresh
        // from where it already is.
        ..sample(5000000);
      advance(const Duration(seconds: 1));
      tracker.sample(5100000);
      expect(tracker.bytesPerSecond, closeTo(100000, 1000));
    });
  });

  group('TransferRate', () {
    test('compares by value, so a rebuild is not a change', () {
      expect(
        const TransferRate(bytesPerSecond: 100, eta: Duration(seconds: 3)),
        const TransferRate(bytesPerSecond: 100, eta: Duration(seconds: 3)),
      );
    });

    test('toString carries no path or identifier', () {
      expect(
        const TransferRate(bytesPerSecond: 100).toString(),
        'TransferRate(100 B/s, eta: null)',
      );
    });
  });
}

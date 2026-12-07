// The wire format between the UI and the service isolate. These two engines
// can only exchange simple types, so the tests care about two things: that a
// round trip is lossless for the fields the UI actually draws, and that
// nothing on the channel can crash the service -- it is a shared channel, and
// a message from somewhere else must be ignored rather than thrown on.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/application/transfer_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';

void main() {
  group('TransferCommand', () {
    test('round-trips an enqueue with every field', () {
      const command = TransferCommand(
        kind: TransferCommandKind.enqueueDownload,
        serverId: 'p1',
        share: 'media',
        remotePath: 'films/a film.mkv',
        fileName: 'a film.mkv',
        totalBytes: 5 * 1024 * 1024 * 1024,
        remoteModifiedMillis: 1764979200000,
      );

      final back = TransferCommand.fromWire(command.toWire())!;

      expect(back.kind, TransferCommandKind.enqueueDownload);
      expect(back.serverId, 'p1');
      expect(back.share, 'media');
      expect(back.remotePath, 'films/a film.mkv');
      expect(back.fileName, 'a film.mkv');
      // Section 4.3's 64-bit offsets: a 5 GB size must survive the crossing,
      // and it is past the 32-bit boundary a web-targeted codec would clip.
      expect(back.totalBytes, 5 * 1024 * 1024 * 1024);
      expect(back.remoteModifiedMillis, 1764979200000);
    });

    test('round-trips every kind', () {
      for (final kind in TransferCommandKind.values) {
        final wire = TransferCommand(kind: kind, id: 'x').toWire();
        expect(TransferCommand.fromWire(wire)?.kind, kind, reason: kind.name);
      }
    });

    test('carries only the fields that were set', () {
      final wire = const TransferCommand(
        kind: TransferCommandKind.pause,
        id: 'a',
      ).toWire();

      // Absent rather than null, so the message stays as small as the
      // channel's per-send cost makes worthwhile.
      expect(wire.keys, containsAll(<String>['cmd', 'id']));
      expect(wire.containsKey('share'), isFalse);
      expect(wire.containsKey('totalBytes'), isFalse);
    });

    test('ignores a message that is not a command', () {
      expect(TransferCommand.fromWire(null), isNull);
      expect(TransferCommand.fromWire('hello'), isNull);
      expect(TransferCommand.fromWire(<String, Object?>{}), isNull);
      expect(TransferCommand.fromWire(<String, Object?>{'cmd': 7}), isNull);
    });

    test('ignores a command this build does not know', () {
      // A newer UI talking to an older service after an update that replaced
      // only one of the two engines' code. Dropping it is right: the queue's
      // state is in the database either way.
      expect(
        TransferCommand.fromWire(<String, Object?>{'cmd': 'teleport'}),
        isNull,
      );
    });
  });

  group('TransferEvent', () {
    QueueSnapshot snapshotWith({
      List<RunningTransfer> running = const [],
      int queued = 0,
      int waiting = 0,
      int paused = 0,
      int failed = 0,
      int bytesDone = 0,
      int bytesTotal = 0,
      double rate = 0,
    }) => QueueSnapshot(
      running: running,
      queued: queued,
      waitingForNetwork: waiting,
      paused: paused,
      failed: failed,
      bytesDone: bytesDone,
      bytesTotal: bytesTotal,
      combinedRate: rate,
    );

    RunningTransfer running({
      String id = 't1',
      String fileName = 'film.mkv',
      int bytesDone = 512,
      int? totalBytes = 2048,
      double rate = 1024,
      Duration? eta = const Duration(seconds: 90),
    }) => RunningTransfer(
      item: TransferItem(
        id: id,
        direction: TransferDirection.download,
        serverId: 'p1',
        share: 'media',
        remotePath: 'films/film.mkv',
        fileName: fileName,
        createdAt: DateTime.utc(2026),
        bytesDone: bytesDone,
        totalBytes: totalBytes,
        state: TransferState.running,
      ),
      rate: TransferRate(bytesPerSecond: rate, eta: eta),
    );

    test('round-trips the counts and totals', () {
      final event = TransferEvent(
        revision: 12,
        snapshot: snapshotWith(
          queued: 3,
          waiting: 1,
          paused: 2,
          failed: 4,
          bytesDone: 100,
          bytesTotal: 400,
          rate: 2048.5,
        ),
      );

      final back = TransferEvent.fromWire(event.toWire())!;

      expect(back.revision, 12);
      expect(back.snapshot.queued, 3);
      expect(back.snapshot.waitingForNetwork, 1);
      expect(back.snapshot.paused, 2);
      expect(back.snapshot.failed, 4);
      expect(back.snapshot.bytesDone, 100);
      expect(back.snapshot.bytesTotal, 400);
      expect(back.snapshot.combinedRate, 2048.5);
      expect(back.snapshot.fraction, 0.25);
    });

    test('round-trips what a progress row draws', () {
      final event = TransferEvent(
        revision: 1,
        snapshot: snapshotWith(running: [running()]),
      );

      final back = TransferEvent.fromWire(event.toWire())!;

      expect(back.snapshot.running, hasLength(1));
      final row = back.snapshot.running.single;
      expect(row.item.id, 't1');
      expect(row.item.fileName, 'film.mkv');
      expect(row.item.bytesDone, 512);
      expect(row.item.totalBytes, 2048);
      expect(row.item.fraction, 0.25);
      expect(row.rate.bytesPerSecond, 1024);
      expect(row.rate.eta, const Duration(seconds: 90));
    });

    test('keeps an unknown size unknown rather than guessing zero', () {
      // Before the first stat there is no total, and a row that showed 0 %
      // of 0 bytes would claim to know something it does not.
      final event = TransferEvent(
        revision: 1,
        snapshot: snapshotWith(running: [running(totalBytes: null, eta: null)]),
      );

      final row = TransferEvent.fromWire(event.toWire())!
          .snapshot
          .running
          .single;

      expect(row.item.totalBytes, isNull);
      expect(row.item.fraction, isNull);
      expect(row.rate.eta, isNull);
    });

    test('ignores a message that is not an event', () {
      expect(TransferEvent.fromWire(null), isNull);
      expect(TransferEvent.fromWire(<String, Object?>{'rev': 'soon'}), isNull);
      expect(
        TransferEvent.fromWire(<String, Object?>{'cmd': 'pause', 'id': 'a'}),
        isNull,
      );
    });

    test('drops a running row with no id instead of inventing one', () {
      final back = TransferEvent.fromWire(<String, Object?>{
        'rev': 1,
        'running': [
          <String, Object?>{'fileName': 'orphan.mkv'},
          <String, Object?>{'id': 'good', 'fileName': 'ok.mkv'},
        ],
      })!;

      // An id is how every action finds its item, so a row without one is
      // worse than absent: its pause button would act on nothing.
      expect(back.snapshot.running.map((r) => r.item.id), ['good']);
    });
  });
}

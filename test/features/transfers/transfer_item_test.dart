// The state machine. A queue is driven from several directions at once --
// the user, a worker, connectivity, the service being killed -- so the bug
// to guard against is a finished item coming back to life.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/smb/smb_failure.dart';

void main() {
  TransferItem item({
    TransferState state = TransferState.queued,
    int bytesDone = 0,
    int? totalBytes,
  }) => TransferItem(
    id: 't1',
    direction: TransferDirection.download,
    serverId: 's1',
    share: 'media',
    remotePath: 'a/b.mp4',
    fileName: 'b.mp4',
    state: state,
    bytesDone: bytesDone,
    totalBytes: totalBytes,
    createdAt: DateTime.utc(2026),
  );

  group('wire names', () {
    test('every state round-trips', () {
      for (final state in TransferState.values) {
        expect(TransferState.fromWire(state.wireName), state);
      }
    });

    test('every direction round-trips', () {
      for (final d in TransferDirection.values) {
        expect(TransferDirection.fromWire(d.wireName), d);
      }
    });

    test('an unknown name is null rather than a wrong guess', () {
      // A row written by a later build must not silently become `queued`
      // and start transferring.
      expect(TransferState.fromWire('teleported'), isNull);
      expect(TransferDirection.fromWire('sideways'), isNull);
    });

    test('names are not the enum index', () {
      // Storing the index would make reordering the enum rewrite history.
      expect(TransferState.waitingForNetwork.wireName, 'waiting_for_network');
      expect(
        TransferState.values.map((s) => s.wireName).toSet(),
        hasLength(TransferState.values.length),
      );
    });
  });

  group('terminal states', () {
    test('completed and cancelled are terminal and nothing else is', () {
      final terminal = TransferState.values.where((s) => s.isTerminal);
      expect(terminal, {TransferState.completed, TransferState.cancelled});
    });

    test('a terminal state allows no further move', () {
      for (final state in TransferState.values.where((s) => s.isTerminal)) {
        expect(state.allowedNext, isEmpty, reason: '$state');
      }
    });

    test('a completed item cannot go back to running', () {
      expect(
        item(state: TransferState.completed)
            .transitionTo(TransferState.running),
        isNull,
      );
    });

    test('a cancelled item cannot be resurrected by a late worker', () {
      // The realistic race: the user cancels while the worker is in its
      // last read, and the worker then reports success.
      final cancelled = item(state: TransferState.cancelled);
      expect(cancelled.transitionTo(TransferState.completed), isNull);
      expect(cancelled.transitionTo(TransferState.queued), isNull);
    });
  });

  group('legal moves', () {
    test('queued can start, pause, wait, cancel or fail', () {
      expect(TransferState.queued.allowedNext, {
        TransferState.running,
        TransferState.paused,
        TransferState.waitingForNetwork,
        TransferState.cancelled,
        TransferState.failed,
      });
    });

    test('running can be re-queued, for the process-death case', () {
      // recoverInterrupted depends on this: a row left `running` by a dead
      // process goes back to `queued` with its progress intact.
      expect(TransferState.running.canBecome(TransferState.queued), isTrue);
    });

    test('a stopped item can only be resumed or cancelled', () {
      for (final state in [TransferState.paused, TransferState.failed]) {
        expect(state.allowedNext, {
          TransferState.queued,
          TransferState.cancelled,
        }, reason: '$state');
      }
    });

    test('waiting-for-network can also be paused by the user', () {
      // Otherwise a user who gives up on a stalled transfer has no way to
      // stop it other than cancelling and losing the partial file.
      expect(
        TransferState.waitingForNetwork.canBecome(TransferState.paused),
        isTrue,
      );
    });

    test('transitioning to the same state is a no-op, not a refusal', () {
      // Two workers reporting the same thing is not an error.
      final running = item(state: TransferState.running);
      expect(running.transitionTo(TransferState.running), running);
    });
  });

  group('timestamps', () {
    test('startedAt is set once and not moved by a later resume', () {
      final at = DateTime.utc(2026, 5);
      final started = item().transitionTo(TransferState.running, now: at)!;
      expect(started.startedAt, at);

      final paused = started.transitionTo(TransferState.paused)!;
      final again = paused
          .transitionTo(TransferState.queued)!
          .transitionTo(TransferState.running, now: DateTime.utc(2026, 5, 2))!;
      expect(again.startedAt, at, reason: 'when it first began');
    });

    test('finishedAt is set on completion', () {
      final at = DateTime.utc(2026, 5);
      final done = item(state: TransferState.running)
          .transitionTo(TransferState.completed, now: at)!;
      expect(done.finishedAt, at);
    });

    test('finishedAt is set on failure too, since that is when it stopped', () {
      final at = DateTime.utc(2026, 5);
      final failed = item(state: TransferState.running)
          .transitionTo(TransferState.failed, now: at)!;
      expect(failed.finishedAt, at);
    });
  });

  group('the failure attached to an item', () {
    test('is cleared when the item is queued again', () {
      // A stale reason on a retrying item would show the user an error for
      // an attempt that is no longer happening.
      final failed = item(state: TransferState.running)
          .transitionTo(TransferState.failed)!
          .copyWith(failure: SmbFailure.of(SmbFailureKind.timeout));
      expect(failed.failure, isNotNull);

      final retried = failed.transitionTo(TransferState.queued)!;
      expect(retried.failure, isNull);
    });

    test('survives while the item stays failed', () {
      final failed = item(state: TransferState.failed)
          .copyWith(failure: SmbFailure.of(SmbFailureKind.timeout));
      expect(failed.transitionTo(TransferState.failed)!.failure, isNotNull);
    });
  });

  group('progress arithmetic', () {
    test('fraction is null when the size is unknown', () {
      expect(item(bytesDone: 500).fraction, isNull);
      expect(item(bytesDone: 500).bytesRemaining, isNull);
    });

    test('fraction is the ratio when the size is known', () {
      expect(item(bytesDone: 250, totalBytes: 1000).fraction, 0.25);
      expect(item(bytesDone: 250, totalBytes: 1000).bytesRemaining, 750);
    });

    test('a server that under-reports its size cannot push the bar past 1', () {
      final over = item(bytesDone: 1500, totalBytes: 1000);
      expect(over.fraction, 1.0);
      expect(over.bytesRemaining, 0);
    });

    test('a zero-byte file has no meaningful fraction', () {
      // 0/0 is not 100%, and showing a full bar for a file with nothing in
      // it is less honest than showing none.
      expect(item(totalBytes: 0).fraction, isNull);
      expect(item(totalBytes: 0).hasKnownSize, isFalse);
    });

    test('isByteComplete needs a known size', () {
      expect(item(bytesDone: 10).isByteComplete, isFalse);
      expect(item(bytesDone: 10, totalBytes: 10).isByteComplete, isTrue);
    });
  });
}

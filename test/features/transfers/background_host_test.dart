import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/foreground_service_host.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';

/// Wording with each slot filled by something recognisable, so a test can
/// tell which branch produced the line.
const text = TransferNotificationText(
  channelName: 'Transfers',
  channelDescription: 'Shows progress while files are downloading.',
  idle: 'IDLE',
  downloading: _downloading,
  waitingForNetwork: 'WAITING',
  paused: 'PAUSED',
  permissionDenied: 'DENIED',
);

String _downloading(int count, int? percent) =>
    percent == null ? 'DOWNLOADING $count' : 'DOWNLOADING $count $percent%';

/// A minimal item. The notification line reports counts and bytes, so
/// nothing here but the id distinguishes one from another.
TransferItem aTransferItem({required String id}) => TransferItem(
  id: id,
  direction: TransferDirection.download,
  serverId: 's1',
  share: 'media',
  remotePath: 'a/$id.mp4',
  fileName: '$id.mp4',
  createdAt: DateTime.utc(2026),
  state: TransferState.running,
);

QueueSnapshot snapshot({
  int running = 0,
  int queued = 0,
  int waitingForNetwork = 0,
  int paused = 0,
  int failed = 0,
  int bytesDone = 0,
  int bytesTotal = 0,
}) => QueueSnapshot(
  running: List.generate(
    running,
    (i) => RunningTransfer(
      item: aTransferItem(id: 'r$i'),
      rate: TransferRate.unknown,
    ),
  ),
  queued: queued,
  waitingForNetwork: waitingForNetwork,
  paused: paused,
  failed: failed,
  bytesDone: bytesDone,
  bytesTotal: bytesTotal,
  combinedRate: 0,
);

void main() {
  group('the notification line', () {
    test('names how many are moving and how far along they are', () {
      expect(
        TransferNotificationBody.of(
          snapshot(running: 1, bytesDone: 50, bytesTotal: 200),
          text,
        ),
        'DOWNLOADING 1 25%',
      );
    });

    test('counts the queued items as part of the batch', () {
      // "Downloading 1 of 4" is what a user wants to read, not "downloading
      // 1" while three more wait invisibly.
      expect(
        TransferNotificationBody.of(
          snapshot(running: 2, queued: 2, bytesDone: 1, bytesTotal: 4),
          text,
        ),
        'DOWNLOADING 4 25%',
      );
    });

    test('omits the percentage when no size is known', () {
      // A server that reports no size still transfers; showing "0%" for
      // twenty minutes would be a lie, and showing nothing is honest.
      expect(
        TransferNotificationBody.of(snapshot(running: 1), text),
        'DOWNLOADING 1',
      );
    });

    test('says it is waiting when nothing can run', () {
      expect(
        TransferNotificationBody.of(snapshot(waitingForNetwork: 3), text),
        'WAITING',
      );
    });

    test('prefers running over waiting when both are true', () {
      // One item parked for the network while another downloads is still a
      // download as far as the user is concerned.
      expect(
        TransferNotificationBody.of(
          snapshot(running: 1, waitingForNetwork: 1),
          text,
        ),
        'DOWNLOADING 1',
      );
    });

    test('says it is paused when the user stopped everything', () {
      expect(TransferNotificationBody.of(snapshot(paused: 2), text), 'PAUSED');
    });

    test('falls back to idle', () {
      expect(TransferNotificationBody.of(QueueSnapshot.idle, text), 'IDLE');
    });

    test('a failure alone does not claim to be downloading', () {
      expect(TransferNotificationBody.of(snapshot(failed: 1), text), 'IDLE');
    });
  });

  group('the service configuration', () {
    // These assert requirements, not preferences. Several of the values
    // match the plugin's current defaults, so they are not written out in
    // `transferForegroundTaskOptions` -- the analyzer objects to redundant
    // arguments. A default is not a promise, though: if a future version of
    // flutter_foreground_task changes one, section 4.3 would quietly stop
    // being met. These tests are what notices.
    test('holds a wake lock, so the CPU keeps working on the transfer', () {
      expect(transferForegroundTaskOptions.allowWakeLock, isTrue);
    });

    test('holds a wifi lock, so the radio is not parked mid-transfer', () {
      expect(transferForegroundTaskOptions.allowWifiLock, isTrue);
    });

    test('asks for no repeating event', () {
      // The queue drives itself from its own callbacks. A repeating event
      // would wake the service isolate to find nothing to do.
      expect(
        transferForegroundTaskOptions.eventAction.type,
        ForegroundTaskEventType.nothing,
      );
    });

    test('does not start itself after a reboot', () {
      expect(transferForegroundTaskOptions.autoRunOnBoot, isFalse);
      expect(transferForegroundTaskOptions.autoRunOnMyPackageReplaced, isFalse);
    });

    test('keeps the filename off the lock screen', () {
      // The notification names a file from someone's private server. The
      // plugin would make it VISIBILITY_PUBLIC.
      expect(
        transferNotificationOptions(text).visibility,
        NotificationVisibility.VISIBILITY_SECRET,
      );
    });

    test('alerts once, not on every percent', () {
      // The plugin defaults this to false, which over a twenty-minute
      // transfer would buzz the device hundreds of times.
      expect(transferNotificationOptions(text).onlyAlertOnce, isTrue);
    });

    test('is quiet', () {
      expect(
        transferNotificationOptions(text).channelImportance,
        NotificationChannelImportance.LOW,
      );
    });

    test('carries the translated wording, not English literals', () {
      // Section 8: every user-visible string comes from the ARB files. The
      // service isolate has no BuildContext, so the only way its channel
      // name can be localised is for the caller to pass it in.
      final options = transferNotificationOptions(text);
      expect(options.channelName, text.channelName);
      expect(options.channelDescription, text.channelDescription);
    });
  });

  group('a start result', () {
    test('assumes notifications are allowed unless told otherwise', () {
      expect(
        const BackgroundHostStart(started: true).notificationsAllowed,
        isTrue,
      );
    });

    test('can report running without a notification', () {
      // Section 6.2: a refused POST_NOTIFICATIONS is not a failure to start.
      // The transfer matters more than the notification about it.
      const result = BackgroundHostStart(
        started: true,
        notificationsAllowed: false,
      );
      expect(result.started, isTrue);
      expect(result.notificationsAllowed, isFalse);
    });
  });
}

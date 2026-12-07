// The ordering and validation rules in StartUpload, which are the part a
// widget cannot check: the service must be started from the user's gesture
// before any command is sent, and a name SMB cannot carry must not take the
// rest of the batch down with it.

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/transfer_controller.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/features/transfers_ui/application/start_upload.dart';
import 'package:samba_go/l10n/generated/app_localizations_en.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

void main() {
  final l10n = AppL10nEn();

  PickedFile file(String name, {int? size}) =>
      PickedFile(name: name, localTarget: '/tmp/$name', sizeBytes: size);

  Future<Result<UploadQueued>> run(
    _FakeCoordinator coordinator,
    List<PickedFile> files, {
    String directory = 'incoming',
  }) => StartUpload(coordinator: coordinator, l10n: l10n).call(
    serverId: 's1',
    share: 'media',
    directory: SmbPath.parseOrThrow(directory),
    files: files,
  );

  group('queueing', () {
    test('starts the host before sending any command', () async {
      final coordinator = _FakeCoordinator();

      await run(coordinator, [file('a.txt')]);

      // Section 6.2: a foreground service may only be started while the app
      // is foregrounded, which is the gesture that got here. A command sent
      // first would run in the wrong isolate.
      expect(coordinator.log.first, 'ensureRunning');
      expect(coordinator.log, contains('enqueue:incoming/a.txt'));
    });

    test('queues every file, each under its own name', () async {
      final coordinator = _FakeCoordinator();

      final result = await run(coordinator, [
        file('a.txt'),
        file('b.txt'),
        file('c.txt'),
      ]);

      expect((result as Ok<UploadQueued>).value.queued, 3);
      expect(coordinator.log.where((e) => e.startsWith('enqueue:')), [
        'enqueue:incoming/a.txt',
        'enqueue:incoming/b.txt',
        'enqueue:incoming/c.txt',
      ]);
    });

    test('queues into the share root when that is where the user is', () async {
      final coordinator = _FakeCoordinator();

      await run(coordinator, [file('a.txt')], directory: '');

      expect(coordinator.log, contains('enqueue:a.txt'));
    });

    test(
      'passes the size the picker reported, for a useful progress bar',
      () async {
        final coordinator = _FakeCoordinator();

        await run(coordinator, [file('a.txt', size: 4096)]);

        expect(coordinator.lastTotalBytes, 4096);
      },
    );

    test('defaults to asking rather than guessing about a collision', () async {
      final coordinator = _FakeCoordinator();

      await run(coordinator, [file('a.txt')]);

      // The policy the user has not been asked about yet. Anything else here
      // would overwrite or duplicate a file on their say-so.
      expect(coordinator.lastConflict, ConflictPolicy.fail);
    });
  });

  group('names SMB cannot carry', () {
    test('are rejected without failing the batch', () async {
      final coordinator = _FakeCoordinator();

      final result = await run(coordinator, [
        file('fine.txt'),
        file('bad:name.txt'),
        file('also fine.txt'),
      ]);

      final queued = (result as Ok<UploadQueued>).value;
      expect(queued.queued, 2);
      expect(queued.rejected, ['bad:name.txt']);
    });

    test('a batch of nothing but bad names starts no service', () async {
      final coordinator = _FakeCoordinator();

      final result = await run(coordinator, [file('a:b'), file('c|d')]);

      expect((result as Ok<UploadQueued>).value.queued, 0);
      expect(result.value.rejected, hasLength(2));
      // The point: a foreground service left running for no transfers is a
      // notification the user cannot dismiss and a wake lock held for
      // nothing.
      expect(coordinator.log, isEmpty);
    });
  });

  group('edges', () {
    test('an empty pick does nothing at all', () async {
      final coordinator = _FakeCoordinator();

      final result = await run(coordinator, []);

      expect((result as Ok<UploadQueued>).value.isEmpty, isTrue);
      expect(coordinator.log, isEmpty);
    });

    test('a host that refuses is reported, not swallowed', () async {
      final coordinator = _FakeCoordinator()..refuse = true;

      final result = await run(coordinator, [file('a.txt')]);

      expect(result, isA<Err<UploadQueued>>());
      expect(
        coordinator.log.where((e) => e.startsWith('enqueue:')),
        isEmpty,
        reason: 'nothing should be queued into a queue that did not start',
      );
    });

    test('carries through that notifications were refused', () async {
      final coordinator = _FakeCoordinator()..notificationsAllowed = false;

      final result = await run(coordinator, [file('a.txt')]);

      // Section 6.2: the transfer still runs; the UI says the notification
      // is hidden rather than leaving the user to wonder.
      expect((result as Ok<UploadQueued>).value.notificationsAllowed, isFalse);
      expect(result.value.queued, 1);
    });
  });
}

/// A coordinator that records what it was asked to do.
class _FakeCoordinator implements TransferHost {
  final List<String> log = <String>[];
  bool refuse = false;
  bool notificationsAllowed = true;
  int? lastTotalBytes;
  ConflictPolicy? lastConflict;

  late final _controller = _RecordingController(this);

  @override
  Future<Result<TransfersReady>> ensureRunning(
    TransferNotificationText text,
  ) async {
    if (refuse) {
      return Err(SmbFailure.of(SmbFailureKind.unknown));
    }
    log.add('ensureRunning');
    return Ok(
      TransfersReady(
        notificationsAllowed: notificationsAllowed,
        inService: true,
      ),
    );
  }

  @override
  TransferController get controller => _controller;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} is not used here');
}

class _RecordingController implements TransferController {
  new(this.owner);

  final _FakeCoordinator owner;

  @override
  Future<void> enqueueUpload({
    required String serverId,
    required String share,
    required String remotePath,
    required String fileName,
    required String localTarget,
    ConflictPolicy conflict = ConflictPolicy.fail,
    int? totalBytes,
  }) async {
    owner.log.add('enqueue:$remotePath');
    owner.lastTotalBytes = totalBytes;
    owner.lastConflict = conflict;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} is not used here');
}

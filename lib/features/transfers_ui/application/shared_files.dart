/// Files arriving from the system share sheet (section 4.3).
library;

import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:samba_go/features/transfers_ui/application/start_upload.dart';
import 'package:samba_go/platform/share.g.dart';

/// Where shared files are read from.
///
/// A seam so the plumbing can be tested without the plugin, which needs a
/// real intent to say anything.
abstract interface class SharedFileSource {
  /// Files the app was launched with, if any.
  Future<List<SharedMediaFile>> initial();

  /// Files shared while the app was already running.
  Stream<List<SharedMediaFile>> stream();

  /// Tells the platform the files have been taken.
  Future<void> acknowledge();
}

/// The real source.
final class PluginSharedFileSource implements SharedFileSource {
  /// Creates a source.
  const new();

  @override
  Future<List<SharedMediaFile>> initial() =>
      ReceiveSharingIntent.instance.getInitialMedia();

  @override
  Stream<List<SharedMediaFile>> stream() =>
      ReceiveSharingIntent.instance.getMediaStream();

  @override
  Future<void> acknowledge() => ReceiveSharingIntent.instance.reset();
}

/// Android's own reading of the share sheet (ADR 0032). The plugin above
/// remains iOS's.
final class AndroidSharedFileSource implements SharedFileSource {
  /// Creates a source.
  new({ShareIntentHost? host, this._registerEvents = ShareIntentEvents.setUp})
    : _host = host ?? ShareIntentHost();

  final ShareIntentHost _host;
  final void Function(ShareIntentEvents?) _registerEvents;

  @override
  Future<List<SharedMediaFile>> initial() async => [
    for (final path in await _host.take())
      SharedMediaFile(path: path, type: SharedMediaType.file),
  ];

  @override
  Stream<List<SharedMediaFile>> stream() {
    late final StreamController<List<SharedMediaFile>> shared;
    shared = StreamController(
      onListen: () => _registerEvents(
        _ShareEvents(() async {
          try {
            shared.add(await initial());
          } on Object catch (error, stack) {
            shared.addError(error, stack);
          }
        }),
      ),
      onCancel: () => _registerEvents(null),
    );
    return shared.stream;
  }

  /// Nothing to do: taking a share consumes it.
  @override
  Future<void> acknowledge() async {}
}

class _ShareEvents implements ShareIntentEvents {
  new(this._take);

  final Future<void> Function() _take;

  /// Takes what has just arrived.
  @override
  void onShared() => unawaited(_take());
}

/// Turns shared files into uploads that will still be there when they run.
///
/// The plugin copies every shared file into the app's **cache** directory and
/// hands back a path into it. A queued upload may not start for minutes, and
/// Android empties the cache under storage pressure, so a share taken at face
/// value is an upload whose source can vanish before it is read. Each file is
/// therefore moved out of the cache into the app's support directory first --
/// a rename when they share a filesystem, which they do, and a copy and
/// delete when they do not.
final class SharedFileIntake {
  /// Creates an intake staging into [stagingDirectory].
  new({
    required this.stagingDirectory,
    this.source = const PluginSharedFileSource(),
  });

  /// Where a shared file is moved to before it is queued.
  final Directory stagingDirectory;

  /// Where shared files come from.
  final SharedFileSource source;

  static final _log = Logger('transfers.shared');

  /// The files the app was launched with, staged and ready to queue.
  Future<List<PickedFile>> initial() async {
    final shared = await source.initial();
    if (shared.isEmpty) return const [];
    final staged = await _stageAll(shared);
    // Acknowledged only once the files are safely ours, so a crash in
    // between leaves the intent to be delivered again rather than dropping
    // the share silently.
    await source.acknowledge();
    return staged;
  }

  /// Files shared while the app is running, staged as they arrive.
  Stream<List<PickedFile>> stream() => source.stream().asyncMap((shared) async {
    final staged = await _stageAll(shared);
    await source.acknowledge();
    return staged;
  });

  Future<List<PickedFile>> _stageAll(List<SharedMediaFile> shared) async {
    final staged = <PickedFile>[];
    for (final file in shared) {
      final picked = await _stage(file);
      if (picked != null) staged.add(picked);
    }
    return staged;
  }

  Future<PickedFile?> _stage(SharedMediaFile shared) async {
    final source = File(shared.path);
    if (!source.existsSync()) {
      _log.warning('a shared file was gone before it could be staged');
      return null;
    }
    final name = p.basename(shared.path);
    if (name.isEmpty) return null;

    if (!stagingDirectory.existsSync()) {
      await stagingDirectory.create(recursive: true);
    }
    // Prefixed with the clock, so two shares of files with the same name do
    // not land on each other while both are queued.
    final unique = '${DateTime.now().microsecondsSinceEpoch}-$name';
    final target = File(p.join(stagingDirectory.path, unique));

    try {
      await source.rename(target.path);
    } on FileSystemException {
      // Across filesystems a rename is not allowed; copy, then remove the
      // original so the cache does not keep a second copy.
      try {
        await source.copy(target.path);
        await source.delete();
      } on FileSystemException catch (error) {
        _log.warning(
          'could not stage a shared file: ${error.osError?.message}',
        );
        return null;
      }
    }

    return PickedFile(
      name: name,
      localTarget: target.path,
      sizeBytes: target.existsSync() ? target.lengthSync() : null,
    );
  }
}

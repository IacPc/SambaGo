/// An in-memory [SmbRepository] with instrumentation and fault injection.
///
/// Section 10.2 requires the streaming server to be tested against a fake and,
/// specifically, that aborting an HTTP client cancels the underlying SMB read
/// -- "assert that the fake saw the cancel". So this fake records what was
/// asked of it: how many reads were opened, how many were cancelled before
/// finishing, how many ran at once, and how many bytes each delivered.
///
/// It lives in `lib/` rather than `test/` because the integration harness and
/// the debug "demo server" screen use it too.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/conflict_naming.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';

import 'package:samba_go/smb/smb_repository.dart';

/// One file or directory held by a [FakeSmbRepository].
@immutable
final class FakeNode {
  /// Creates a file node holding [bytes].
  new file({
    required this.bytes,
    DateTime? modified,
    this.isHidden = false,
    this.isReadOnly = false,
  }) : type = SmbEntryType.file,
       modified = modified ?? DateTime.utc(2026);

  /// Creates a file node holding [text] encoded as UTF-8.
  new text(String text, {DateTime? modified, bool isHidden = false})
    : this.file(
        bytes: Uint8List.fromList(utf8.encode(text)),
        modified: modified,
        isHidden: isHidden,
      );

  /// Creates a file node of [size] bytes filled with a repeating pattern.
  ///
  /// The pattern is position-dependent, so a test can assert that a ranged
  /// read returned the bytes for the range it asked for rather than the right
  /// *number* of bytes from the wrong offset.
  factory pattern(int size, {DateTime? modified}) {
    final bytes = Uint8List(size);
    for (var i = 0; i < size; i++) {
      bytes[i] = i % 251;
    }
    return FakeNode.file(bytes: bytes, modified: modified);
  }

  /// Creates a directory node.
  new directory({DateTime? modified})
    : type = SmbEntryType.directory,
      bytes = _empty,
      isHidden = false,
      isReadOnly = false,
      modified = modified ?? DateTime.utc(2026);

  static final Uint8List _empty = Uint8List(0);

  /// What kind of node this is.
  final SmbEntryType type;

  /// The file's contents; empty for a directory.
  final Uint8List bytes;

  /// The node's last-modified time.
  final DateTime modified;

  /// Whether the node is hidden.
  final bool isHidden;

  /// Whether the node is read-only.
  final bool isReadOnly;

  /// The node's size in bytes.
  int get size => bytes.length;
}

/// What one `openRead` call did, for assertions.
final class FakeReadRecord {
  new _({
    required this.path,
    required this.offset,
    required this.requestedLength,
  });

  /// The path that was read.
  final String path;

  /// The offset the read started at.
  final int offset;

  /// The length asked for, or `null` for "to the end".
  final int? requestedLength;

  /// How many bytes the consumer actually received.
  int bytesDelivered = 0;

  /// Whether the read stopped early because it was cancelled or unsubscribed.
  bool wasCancelled = false;

  /// Whether the read ran to the end of its requested range.
  bool completed = false;

  @override
  String toString() =>
      'FakeReadRecord($path @$offset +$requestedLength, '
      'delivered: $bytesDelivered, cancelled: $wasCancelled)';
}

/// A fault the fake injects into the next matching read.
@immutable
final class FakeFault {
  /// Creates a fault that fires after [afterBytes] bytes of a read.
  const new({
    required this.afterBytes,
    this.kind = SmbFailureKind.connectionLost,
    this.occurrences = 1,
  });

  /// How many bytes to deliver before failing.
  final int afterBytes;

  /// The failure to raise.
  final SmbFailureKind kind;

  /// How many reads to fail before letting them through.
  ///
  /// `1` models a dropped connection that the next attempt recovers from,
  /// which is what the "recovers via reconnect" test in section 10.2 needs.
  final int occurrences;
}

/// An in-memory SMB share.
class FakeSmbRepository implements SmbRepository {
  /// Creates a fake holding [nodes], keyed by share-relative path.
  ///
  /// Parent directories are created implicitly, so
  /// `{'Movies/clip.mkv': FakeNode.pattern(1000)}` is a complete share.
  new({
    Map<String, FakeNode> nodes = const {},
    this.chunkSize = 64 * 1024,
    this.chunkDelay = Duration.zero,
  }) {
    nodes.forEach(addNode);
  }

  /// How many bytes each stream event carries.
  final int chunkSize;

  /// An artificial delay before each chunk, to model network latency.
  Duration chunkDelay;

  final Map<String, FakeNode> _nodes = <String, FakeNode>{};

  // ---------------------------------------------------------------- telemetry

  /// Every `openRead` this fake has served, in order.
  final List<FakeReadRecord> reads = <FakeReadRecord>[];

  /// How many reads are in flight right now.
  int get concurrentReads => _concurrentReads;
  int _concurrentReads = 0;

  /// The highest number of reads that were ever in flight at once.
  int peakConcurrentReads = 0;

  /// How many reads stopped early because the consumer went away.
  int get cancelledReadCount => reads.where((r) => r.wasCancelled).length;

  /// How many reads ran to completion.
  int get completedReadCount => reads.where((r) => r.completed).length;

  /// How many bytes every read has delivered in total.
  int get totalBytesDelivered =>
      reads.fold(0, (sum, r) => sum + r.bytesDelivered);

  /// How many times [disconnect] was called.
  int disconnectCount = 0;

  /// The faults queued for upcoming reads.
  FakeFault? fault;
  int _faultsFired = 0;

  /// Clears telemetry but keeps the share's contents.
  void resetTelemetry() {
    reads.clear();
    peakConcurrentReads = 0;
    _faultsFired = 0;
    disconnectCount = 0;
  }

  // ------------------------------------------------------------------ content

  /// Adds [node] at [path], creating parent directories as needed.
  void addNode(String path, FakeNode node) {
    final parsed = SmbPath.parseOrThrow(path);
    _nodes[_key(parsed)] = node;
    var parent = parsed.parent;
    while (parent != null && !parent.isRoot) {
      _nodes.putIfAbsent(_key(parent), FakeNode.directory);
      parent = parent.parent;
    }
  }

  /// Removes the node at [path], if any.
  void removeNode(String path) =>
      _nodes.remove(_key(SmbPath.parseOrThrow(path)));

  /// The node at [path], or `null`.
  FakeNode? nodeAt(SmbPath path) =>
      path.isRoot ? FakeNode.directory() : _nodes[_key(path)];

  static String _key(SmbPath path) => SmbPath.normalizeName(path.libraryPath);

  // --------------------------------------------------------------- repository

  @override
  Future<ConnectionReport> testConnection(
    SmbTarget target, {
    CancelToken? cancel,
  }) async => const ConnectionReport.success(
    negotiatedDialect: '3.1.1',
    signed: true,
    encrypted: false,
    elapsed: Duration(milliseconds: 1),
  );

  @override
  Future<Result<List<SmbShare>>> listShares(
    SmbTarget target, {
    CancelToken? cancel,
  }) async => const Ok([
    SmbShare(name: 'public', type: SmbShareType.disk),
    SmbShare(name: 'private', type: SmbShareType.disk),
    SmbShare(name: r'IPC$', type: SmbShareType.ipc),
  ]);

  @override
  Future<Result<List<SmbEntry>>> listDirectory(
    SmbPath path, {
    CancelToken? cancel,
  }) async {
    if (cancel?.isCancelled ?? false) {
      return Err(SmbFailure.of(SmbFailureKind.cancelled));
    }
    final prefix = path.isRoot ? '' : '${_key(path)}/';
    final seen = <String, SmbEntry>{};
    for (final entry in _nodes.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final rest = entry.key.substring(prefix.length);
      if (rest.isEmpty) continue;
      final slash = rest.indexOf('/');
      if (slash >= 0) {
        final dirName = rest.substring(0, slash);
        seen.putIfAbsent(
          dirName,
          () => SmbEntry(
            name: dirName,
            type: SmbEntryType.directory,
            size: 0,
            modified: entry.value.modified,
          ),
        );
      } else {
        seen[rest] = SmbEntry(
          name: rest,
          type: entry.value.type,
          size: entry.value.size,
          modified: entry.value.modified,
          isHidden: entry.value.isHidden,
          isReadOnly: entry.value.isReadOnly,
        );
      }
    }
    if (seen.isEmpty && nodeAt(path) == null) {
      return Err(SmbFailure.of(SmbFailureKind.notFound));
    }
    return Ok(seen.values.toList());
  }

  @override
  Future<Result<SmbStat>> stat(SmbPath path, {CancelToken? cancel}) async {
    final node = nodeAt(path);
    if (node == null) return Err(SmbFailure.of(SmbFailureKind.notFound));
    return Ok(
      SmbStat(
        path: path,
        entry: SmbEntry(
          name: path.name,
          type: node.type,
          size: node.size,
          modified: node.modified,
          isHidden: node.isHidden,
          isReadOnly: node.isReadOnly,
        ),
      ),
    );
  }

  @override
  Future<Result<SmbShareSpace>> shareSpace({CancelToken? cancel}) async =>
      const Ok(SmbShareSpace(totalBytes: 1 << 40, freeBytes: 1 << 39));

  @override
  Stream<Uint8List> openRead(
    SmbPath path, {
    int offset = 0,
    int? length,
    CancelToken? cancel,
  }) {
    final record = FakeReadRecord._(
      path: path.libraryPath,
      offset: offset,
      requestedLength: length,
    );
    reads.add(record);
    return _read(path, offset, length, cancel, record);
  }

  /// The generator behind [openRead].
  ///
  /// Written as an `async*` function so that backpressure is the language's
  /// job: when the consumer pauses, the `yield` suspends and no further bytes
  /// are produced. That is what keeps the "slow consumer keeps memory
  /// bounded" test honest -- a fake that buffered everything up front would
  /// make that test pass for the wrong reason.
  Stream<Uint8List> _read(
    SmbPath path,
    int offset,
    int? length,
    CancelToken? cancel,
    FakeReadRecord record,
  ) async* {
    _concurrentReads++;
    if (_concurrentReads > peakConcurrentReads) {
      peakConcurrentReads = _concurrentReads;
    }
    try {
      final node = nodeAt(path);
      if (node == null || node.type != SmbEntryType.file) {
        throw SmbFailure.of(SmbFailureKind.notFound);
      }
      if (offset < 0 || offset > node.size) {
        throw SmbFailure.of(
          SmbFailureKind.unknown,
          technicalDetail: 'offset $offset outside 0..${node.size}',
        );
      }
      final end = length == null
          ? node.size
          : (offset + length).clamp(offset, node.size);
      var position = offset;
      var deliveredSinceStart = 0;

      while (position < end) {
        if (cancel?.isCancelled ?? false) {
          record.wasCancelled = true;
          throw const CancelledException();
        }
        if (chunkDelay > Duration.zero) {
          await Future<void>.delayed(chunkDelay);
        }

        final activeFault = fault;
        if (activeFault != null &&
            _faultsFired < activeFault.occurrences &&
            deliveredSinceStart >= activeFault.afterBytes) {
          _faultsFired++;
          throw SmbFailure.of(
            activeFault.kind,
            technicalDetail: 'injected after $deliveredSinceStart bytes',
          );
        }

        final take = (end - position).clamp(0, chunkSize);
        final chunk = Uint8List.sublistView(
          node.bytes,
          position,
          position + take,
        );
        // Counted before the `yield`, not after: `yield` hands the chunk to
        // the listener and only then suspends, so a listener that cancels at
        // that point has still received these bytes. Counting afterwards
        // would silently lose the last chunk of every cancelled read.
        position += take;
        deliveredSinceStart += take;
        record.bytesDelivered += take;
        yield chunk;
      }
      record.completed = true;
    } finally {
      _concurrentReads--;
      // An `async*` body resumes at the `finally` when the subscription is
      // cancelled mid-`yield`, which is exactly the "client went away" case.
      if (!record.completed) record.wasCancelled = true;
    }
  }

  @override
  Future<Result<Uint8List>> readAll(SmbPath path, {CancelToken? cancel}) async {
    final node = nodeAt(path);
    if (node == null || node.type != SmbEntryType.file) {
      return Err(SmbFailure.of(SmbFailureKind.notFound));
    }
    return Ok(node.bytes);
  }

  @override
  Future<Result<int>> download(
    SmbPath remote,
    String localPath, {
    ProgressCallback? onProgress,
    CancelToken? cancel,
  }) async {
    final node = nodeAt(remote);
    if (node == null) return Err(SmbFailure.of(SmbFailureKind.notFound));
    if (node.type == SmbEntryType.directory) {
      // There is no "not a file" kind; a directory opened for reading is a
      // sharing violation on a real server too.
      return Err(SmbFailure.of(SmbFailureKind.sharingViolation));
    }
    if (cancel?.isCancelled ?? false) {
      return Err(SmbFailure.of(SmbFailureKind.cancelled));
    }

    // The bytes are really written. A stub that reported a size and wrote
    // nothing made every test over this method meaningless -- the caller
    // renames the file it was promised and gets PathNotFound -- and that is
    // exactly how it was first written.
    final file = File(localPath);
    file.parent.createSync(recursive: true);
    final sink = file.openSync(mode: FileMode.write);
    try {
      const chunk = 64 * 1024;
      var written = 0;
      while (written < node.size) {
        if (cancel?.isCancelled ?? false) {
          return Err(SmbFailure.of(SmbFailureKind.cancelled));
        }
        final end = (written + chunk).clamp(0, node.size);
        sink.writeFromSync(node.bytes, written, end);
        written = end;
        onProgress?.call(written, node.size);
        // Yield, so a cancellation from a progress callback is seen on the
        // next turn rather than after the whole file.
        await Future<void>.delayed(Duration.zero);
      }
      // A zero-byte file gets one report, so a caller's bar completes.
      if (node.size == 0) onProgress?.call(0, 0);
      return Ok(node.size);
    } finally {
      sink.closeSync();
    }
  }

  @override
  Future<Result<UploadReceipt>> upload(
    String localPath,
    SmbPath remote, {
    ConflictPolicy conflict = ConflictPolicy.fail,
    ProgressCallback? onProgress,
    CancelToken? cancel,
  }) async {
    // The real local file, not a placeholder. `UploadWorker` compares what
    // the server reports back against the size it sent, so a fake that
    // invented the bytes would make that check pass by construction and
    // prove nothing.
    final source = File(localPath);
    if (!source.existsSync()) {
      return Err(
        SmbFailure.of(
          SmbFailureKind.notFound,
          technicalDetail: 'the local file is gone',
        ),
      );
    }
    final bytes = await source.readAsBytes();

    var destination = remote;
    final existed = nodeAt(remote) != null;
    if (existed) {
      switch (conflict) {
        case ConflictPolicy.fail:
          return Err(SmbFailure.of(SmbFailureKind.alreadyExists));
        case ConflictPolicy.skip:
          return Ok(UploadReceipt.skipped(remote));
        case ConflictPolicy.overwrite:
          break;
        case ConflictPolicy.keepBoth:
          final free = _firstFreeName(remote);
          if (free == null) {
            return Err(SmbFailure.of(SmbFailureKind.alreadyExists));
          }
          destination = free;
      }
    }

    if (cancel?.isCancelled ?? false) {
      return Err(SmbFailure.of(SmbFailureKind.cancelled));
    }

    // Reported in two halves, so a test can see progress arrive rather than
    // only a final total.
    onProgress?.call(bytes.length ~/ 2, bytes.length);
    onProgress?.call(bytes.length, bytes.length);
    addNode(destination.libraryPath, FakeNode.file(bytes: bytes));
    return Ok(
      existed && destination.libraryPath == remote.libraryPath
          ? UploadReceipt.replacedFile(destination)
          : UploadReceipt.written(destination),
    );
  }

  /// The first of `name (1).ext`, `name (2).ext`, ... that is free.
  SmbPath? _firstFreeName(SmbPath remote) {
    final parent = remote.parent ?? SmbPath.root;
    for (final candidate in ConflictNaming.candidates(remote.name)) {
      final child = parent.child(candidate);
      if (child case Ok<SmbPath>(:final value)) {
        if (nodeAt(value) == null) return value;
      }
    }
    return null;
  }

  @override
  Future<Result<void>> mkdir(
    SmbPath path, {
    bool recursive = false,
    CancelToken? cancel,
  }) async {
    if (nodeAt(path) != null) {
      return Err(SmbFailure.of(SmbFailureKind.alreadyExists));
    }
    addNode(path.libraryPath, FakeNode.directory());
    return const Ok(null);
  }

  @override
  Future<Result<void>> rename(
    SmbPath from,
    SmbPath to, {
    bool overwrite = false,
    CancelToken? cancel,
  }) async {
    final node = nodeAt(from);
    if (node == null) return Err(SmbFailure.of(SmbFailureKind.notFound));
    if (nodeAt(to) != null && !overwrite) {
      return Err(SmbFailure.of(SmbFailureKind.alreadyExists));
    }
    _nodes
      ..remove(_key(from))
      ..[_key(to)] = node;
    return const Ok(null);
  }

  @override
  Future<Result<void>> delete(
    SmbPath path, {
    bool recursive = false,
    CancelToken? cancel,
  }) async {
    if (nodeAt(path) == null) {
      return Err(SmbFailure.of(SmbFailureKind.notFound));
    }
    final prefix = '${_key(path)}/';
    final children = _nodes.keys.where((k) => k.startsWith(prefix)).toList();
    if (children.isNotEmpty && !recursive) {
      return Err(SmbFailure.of(SmbFailureKind.directoryNotEmpty));
    }
    _nodes.remove(_key(path));
    children.forEach(_nodes.remove);
    return const Ok(null);
  }

  @override
  Future<Result<bool>> exists(SmbPath path, {CancelToken? cancel}) async =>
      Ok(nodeAt(path) != null);

  @override
  Future<void> disconnect() async {
    disconnectCount++;
  }
}

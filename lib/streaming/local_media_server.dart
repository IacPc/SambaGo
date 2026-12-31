/// The loopback HTTP server that lets a media player read a file over SMB.
///
/// This is the component the product lives or dies by (section 4.4), so the
/// behaviours it must get right are worth stating plainly:
///
/// * **Loopback only.** Bound to `InternetAddress.loopbackIPv4`, never
///   `anyIPv4`, on port 0. Nothing outside the device can reach it, and the
///   token in the path is what keeps other apps on the device out.
/// * **AVPlayer's opening probe.** `Range: bytes=0-1` must come back as a
///   `206` with exactly two bytes. A `200` makes AVPlayer abandon the asset.
/// * **Prompt cancellation.** Players open many overlapping ranges and
///   abandon most of them. When a client goes away the SMB read behind its
///   response is cancelled at once; otherwise a seek-heavy session piles up
///   reads until playback stalls.
/// * **Bounded memory.** Each response flushes between chunks, so a slow
///   consumer propagates backpressure to the SMB read instead of filling a
///   buffer. Memory is a function of chunk size and connection count, never
///   of file size or seek count.
/// * **Transparent recovery.** A dropped SMB connection mid-response is
///   retried from the exact byte offset reached so far, within the retry
///   deadline, before the response is allowed to fail.
///
/// ## Why the response body is written to a detached socket
///
/// `HttpResponse` cannot detect a client that goes away mid-response. Measured
/// against this server (see `docs/decisions/0004-streaming-server.md`), a
/// client that closed its socket, destroyed it, or simply stopped reading left
/// `flush()` waiting forever and never completed `response.done` with an
/// error. The SMB read behind it stayed open indefinitely -- exactly the
/// "rapid seeking piles up reads and playback stalls" failure section 4.4.1
/// warns about.
///
/// A socket detached with [HttpResponse.detachSocket] does report it: the
/// client's FIN arrives as `onDone` on the readable half, within milliseconds.
/// So the body path writes the status line and headers itself and streams onto
/// the raw socket. The cost is HTTP keep-alive, which this server therefore
/// does not offer; on loopback a fresh connection per range costs microseconds
/// and no TLS handshake.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';
import 'package:samba_go/streaming/chunk_cache.dart';
import 'package:samba_go/streaming/range_parser.dart';
import 'package:samba_go/streaming/token_registry.dart';

/// Serves registered SMB files over loopback HTTP with range support.
class LocalMediaServer {
  /// Creates a server. Nothing is bound until [start] is called.
  new({
    TokenRegistry? registry,
    ChunkCache? cache,
    this.chunkSize = defaultChunkSize,
    this.idleTimeout = const Duration(minutes: 5),
    this.retryDeadline = const Duration(seconds: 10),
    this.retryBackoff = const Duration(milliseconds: 250),
    this.stallTimeout = const Duration(minutes: 2),
  }) : registry = registry ?? TokenRegistry(),
       cache = cache ?? ChunkCache();

  /// How many bytes each SMB read asks for while streaming.
  ///
  /// Section 4.4.1 asks for 512 KiB-2 MiB. 1 MiB keeps the number of round
  /// trips low without making a cancelled read waste much work.
  static const int defaultChunkSize = 1024 * 1024;

  static final Logger _log = Logger('streaming.server');

  /// The token and the id-to-file map.
  final TokenRegistry registry;

  /// The read-ahead and probe cache.
  final ChunkCache cache;

  /// How many bytes each SMB read asks for.
  final int chunkSize;

  /// How long the server may sit with no connections before stopping.
  final Duration idleTimeout;

  /// How long to keep retrying a dropped SMB read before failing a response.
  final Duration retryDeadline;

  /// How long to wait between retries of a dropped read.
  final Duration retryBackoff;

  /// How long one flush may stall before the client is presumed gone.
  ///
  /// A client that closes its socket is detected at once. A client that keeps
  /// the socket open but stops reading -- a paused player -- is *not* an
  /// error: backpressure suspends the SMB read, which is the wanted
  /// behaviour. But a client that never returns would otherwise hold the read
  /// and its SMB handle for good, so a single flush that stalls this long is
  /// treated as a disconnect. The default is generous enough that a paused
  /// player resumes well inside it, and a player that is dropped reconnects
  /// with a fresh range request anyway.
  final Duration stallTimeout;

  HttpServer? _server;
  Timer? _idleTimer;
  var _activeConnections = 0;
  var _requestCounter = 0;
  final Set<Object> _holds = {};

  /// Called after the server has stopped itself for being idle, so that
  /// whatever keeps the process warm for it can be let go too.
  void Function()? onIdleStop;

  /// The port the server is listening on, or `null` when stopped.
  int? get port => _server?.port;

  /// Whether the server is listening.
  bool get isRunning => _server != null;

  /// How many requests are being served right now.
  int get activeConnections => _activeConnections;

  /// A range request at or below this size is fetched aligned and cached.
  ///
  /// Larger ranges stream straight through without touching the cache, which
  /// is what keeps memory flat during bulk playback: caching a 4 GiB
  /// sequential read would evict the very probes the cache exists for.
  int get cacheableRangeLimit => 2 * cache.chunkSize;

  /// Starts listening on a random loopback port and returns that port.
  ///
  /// The access token is rotated on every start, so URLs from a previous
  /// session stop working (section 4.4.1).
  Future<int> start() async {
    final existing = _server;
    if (existing != null) return existing.port;
    registry.rotateToken();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..autoCompress = false;
    _server = server;
    _log.info('listening on 127.0.0.1:${server.port}');
    server.listen(
      _dispatch,
      onError: (Object e, StackTrace st) =>
          _log.warning('listener error', e, st),
      cancelOnError: false,
    );
    _scheduleIdleStop();
    return server.port;
  }

  /// Keeps the server from stopping as idle until the returned function is
  /// called, or until [stop].
  ///
  /// Silence on the wire is not the same as nobody listening. A paused player
  /// stops reading, its stalled response is dropped after [stallTimeout], and
  /// it then holds no connection at all while still holding a URL that has to
  /// work when it resumes (ADR 0031). Whoever opened the player knows it is
  /// open; the server cannot.
  void Function() hold() {
    final token = Object();
    _holds.add(token);
    return () {
      // Nothing to re-arm for a hold that [stop] already dropped, or one
      // released twice.
      if (!_holds.remove(token) || _holds.isNotEmpty) return;
      // The full idle time from now, not what was left of an old timer.
      if (_activeConnections == 0 && _server != null) _scheduleIdleStop();
    };
  }

  /// Stops listening and drops every cached chunk.
  Future<void> stop() async {
    _holds.clear();
    _idleTimer?.cancel();
    _idleTimer = null;
    final server = _server;
    _server = null;
    cache.clear();
    if (server == null) return;
    _log.info('stopping');
    await server.close(force: true);
  }

  /// Registers [path] and returns the URL a player should open.
  ///
  /// [size] and [modified] come from a listing or a `stat`, and together with
  /// the path they form the `ETag`, so a file that changed on the server gets
  /// a different URL identity rather than a stale cached range.
  Uri publish({
    required SmbPath path,
    required int size,
    required DateTime modified,
    required SmbRepository repository,
    String poolKey = '',
  }) {
    final listening = _server;
    if (listening == null) {
      throw StateError('LocalMediaServer.publish before start()');
    }
    final resource = registry.register(
      path: path,
      size: size,
      modified: modified,
      repository: repository,
      poolKey: poolKey,
    );
    return registry.urlFor(resource, listening.port);
  }

  void _scheduleIdleStop() {
    _idleTimer?.cancel();
    if (idleTimeout <= Duration.zero) return;
    _idleTimer = Timer(idleTimeout, () {
      if (_activeConnections > 0 || _holds.isNotEmpty) {
        _scheduleIdleStop();
        return;
      }
      _log.info('idle for ${idleTimeout.inMinutes} min, stopping');
      unawaited(stop().then((_) => onIdleStop?.call()));
    });
  }

  Future<void> _dispatch(HttpRequest request) async {
    _activeConnections++;
    _idleTimer?.cancel();
    final requestId = ++_requestCounter;
    try {
      await _handle(request, requestId);
    } on Object catch (e, st) {
      _log.warning('request #$requestId failed', e, st);
    } finally {
      _activeConnections--;
      if (_activeConnections == 0) _scheduleIdleStop();
    }
  }

  Future<void> _handle(HttpRequest request, int requestId) async {
    // --- routing: /<token>/<id>/<filename> ------------------------------
    final segments = request.uri.pathSegments;
    if (segments.length < 2) {
      await _failEmpty(request, HttpStatus.notFound);
      return;
    }
    // An unknown token and an unknown id are the same 404, with nothing in
    // the body, so a probing app learns neither which it got wrong nor
    // whether an id exists.
    if (!registry.isValidToken(segments[0])) {
      _log.warning('request #$requestId rejected: bad token');
      await _failEmpty(request, HttpStatus.notFound);
      return;
    }
    final resource = registry.resolve(segments[1]);
    if (resource == null) {
      _log.warning('request #$requestId rejected: unknown id');
      await _failEmpty(request, HttpStatus.notFound);
      return;
    }

    final method = request.method.toUpperCase();
    if (method != 'GET' && method != 'HEAD') {
      await _failEmpty(
        request,
        HttpStatus.methodNotAllowed,
        extraHeaders: {'allow': 'GET, HEAD'},
      );
      return;
    }

    // --- validators -----------------------------------------------------
    final total = resource.size;
    final etag = resource.etag;
    final lastModified = resource.modified.toUtc();

    // If-Range: when the validator does not match, the range is ignored and
    // the whole representation is sent (RFC 9110 section 13.1.5).
    final ifRange = request.headers.value(HttpHeaders.ifRangeHeader);
    final rangeIsUsable =
        ifRange == null ||
        _validatorMatches(ifRange, etag: etag, lastModified: lastModified);

    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    final range = rangeIsUsable
        ? RangeParser.parse(rangeHeader, total)
        : ParsedRange.absent;

    _log.fine(
      'request #$requestId $method id=${resource.id} '
      'range=${rangeHeader ?? '-'} -> ${range.outcome.name}',
    );

    final headers = <String, String>{
      'accept-ranges': 'bytes',
      'etag': etag,
      'content-type': resource.contentType,
      'content-disposition': _contentDisposition(resource.filename),
      'last-modified': HttpDate.format(lastModified),
      'date': HttpDate.format(DateTime.now().toUtc()),
    };

    // --- 416 ------------------------------------------------------------
    if (range.outcome == RangeOutcome.unsatisfiable) {
      await _failEmpty(
        request,
        HttpStatus.requestedRangeNotSatisfiable,
        extraHeaders: {...headers, 'content-range': 'bytes */$total'},
      );
      return;
    }

    // --- choose what to send -------------------------------------------
    final int status;
    final ByteRange span;
    if (range.isPartial) {
      // Section 4.4.1 permits serving only the first range of a multi-range
      // request as a 206; that is the documented choice here.
      span = range.first;
      status = HttpStatus.partialContent;
      headers['content-range'] = span.contentRange(total);
    } else {
      span = total == 0 ? const ByteRange(0, -1) : ByteRange(0, total - 1);
      status = HttpStatus.ok;
    }
    final bodyLength = total == 0 ? 0 : span.length;
    headers['content-length'] = '$bodyLength';

    // --- write ----------------------------------------------------------
    // Detached so that the client going away is detectable; see the library
    // comment for the measurements behind that decision.
    final socket = await request.response.detachSocket(writeHeaders: false);
    final cancel = CancelToken(debugLabel: 'http#$requestId');
    socket.listen(
      (_) {
        // A client that pipelines another request on this connection is
        // ignored: the response says `Connection: close`.
      },
      onDone: () {
        _log.fine('request #$requestId client closed the connection');
        cancel.cancel();
      },
      onError: (Object e) {
        _log.fine('request #$requestId socket error: ${e.runtimeType}');
        cancel.cancel();
      },
      cancelOnError: false,
    );

    try {
      socket.write(_statusLineAndHeaders(status, headers));
      await _flush(socket, cancel);
      if (method != 'HEAD' && bodyLength > 0) {
        await _writeBody(resource, span, socket, cancel, requestId);
      }
      await socket.flush().catchError((Object _) {});
    } on _ClientGone {
      _log.fine('request #$requestId aborted by the client');
    } on Object catch (e, st) {
      _log.warning('request #$requestId body failed', e, st);
    } finally {
      cancel.cancel();
      socket.destroy();
    }
  }

  /// Streams [span] of [resource] onto [socket].
  Future<void> _writeBody(
    MediaResource resource,
    ByteRange span,
    Socket socket,
    CancelToken cancel,
    int requestId,
  ) async {
    // Small ranges -- the AVPlayer `0-1` probe, the MP4 `moov` tail read --
    // are fetched on cache-chunk boundaries so the surrounding bytes are
    // cached too, and a repeat of the same probe costs no SMB round trip.
    if (span.length <= cacheableRangeLimit) {
      final cached = cache.readRange(resource.id, span.start, span.length);
      if (cached != null) {
        socket.add(cached);
        await _flush(socket, cancel);
        return;
      }
      final fetched = await _withRetry(
        () => _fetchAligned(resource, span, cancel),
        cancel: cancel,
        requestId: requestId,
      );
      if (fetched != null) {
        socket.add(fetched);
        await _flush(socket, cancel);
        return;
      }
      // Fall through to the streaming path when the aligned read came up
      // short, for instance against a file that shrank under us.
    }
    await _streamRange(resource, span, socket, cancel, requestId);
  }

  /// Runs [operation], retrying a transient SMB failure until the deadline.
  ///
  /// Section 4.4.1 requires that a dropped SMB connection be reconnected and
  /// the read retried transparently before the HTTP response is allowed to
  /// fail. The streaming path does its own retry, because it must resume from
  /// the exact offset it reached; this helper covers the reads that are
  /// re-issuable whole, such as the aligned probe fetch.
  Future<T?> _withRetry<T>(
    Future<T?> Function() operation, {
    required CancelToken cancel,
    required int requestId,
  }) async {
    final deadline = DateTime.now().add(retryDeadline);
    var attempt = 0;
    while (true) {
      if (cancel.isCancelled) return null;
      try {
        return await operation();
      } on _ClientGone {
        rethrow;
      } on Object catch (e) {
        if (cancel.isCancelled) return null;
        if (DateTime.now().isAfter(deadline)) {
          _log.warning(
            'request #$requestId giving up after $attempt retries',
            e,
          );
          rethrow;
        }
        attempt++;
        _log.info(
          'request #$requestId retrying a probe read (attempt $attempt)',
        );
        await Future<void>.delayed(retryBackoff);
      }
    }
  }

  /// Reads the cache-aligned window around [span] and caches every full chunk.
  ///
  /// Returns exactly the bytes of [span], or `null` when the read did not
  /// cover it.
  Future<Uint8List?> _fetchAligned(
    MediaResource resource,
    ByteRange span,
    CancelToken cancel,
  ) async {
    final firstIndex = cache.chunkIndexOf(span.start);
    final lastIndex = cache.chunkIndexOf(span.endInclusive);
    final alignedStart = cache.chunkStartOf(firstIndex);
    final alignedEnd = (cache.chunkStartOf(lastIndex + 1) - 1).clamp(
      0,
      resource.size - 1,
    );
    final wanted = alignedEnd - alignedStart + 1;

    final buffer = BytesBuilder(copy: false);
    await for (final chunk in resource.repository.openRead(
      resource.path,
      offset: alignedStart,
      length: wanted,
      cancel: cancel,
    )) {
      buffer.add(chunk);
      if (buffer.length >= wanted) break;
    }
    final bytes = buffer.takeBytes();
    if (bytes.isEmpty) return null;

    // Cache each chunk that came back whole; a short final chunk at the end
    // of the file is cached too, because that is genuinely all there is.
    for (var index = firstIndex; index <= lastIndex; index++) {
      final offsetInBuffer = cache.chunkStartOf(index) - alignedStart;
      if (offsetInBuffer >= bytes.length) break;
      final end = (offsetInBuffer + cache.chunkSize).clamp(0, bytes.length);
      final isWholeChunk = end - offsetInBuffer == cache.chunkSize;
      final reachesEndOfFile =
          cache.chunkStartOf(index) + (end - offsetInBuffer) == resource.size;
      if (isWholeChunk || reachesEndOfFile) {
        cache.put(
          resource.id,
          index,
          Uint8List.sublistView(bytes, offsetInBuffer, end),
        );
      }
    }

    final from = span.start - alignedStart;
    final to = from + span.length;
    if (to > bytes.length) return null;
    return Uint8List.sublistView(bytes, from, to);
  }

  /// Streams [span] chunk by chunk, retrying a dropped SMB read.
  Future<void> _streamRange(
    MediaResource resource,
    ByteRange span,
    Socket socket,
    CancelToken cancel,
    int requestId,
  ) async {
    var position = span.start;
    final deadline = DateTime.now().add(retryDeadline);
    var attempt = 0;

    while (position <= span.endInclusive) {
      if (cancel.isCancelled) return;
      final remaining = span.endInclusive - position + 1;
      try {
        await for (final chunk in resource.repository.openRead(
          resource.path,
          offset: position,
          length: remaining,
          cancel: cancel,
        )) {
          if (cancel.isCancelled) return;
          socket.add(chunk);
          // Flushing between chunks is what makes a slow player slow down the
          // SMB read rather than fill a buffer.
          await _flush(socket, cancel);
          position += chunk.length;
          if (position > span.endInclusive) break;
        }
        if (position > span.endInclusive) return;
        // The stream ended early without an error: the file is shorter than
        // its recorded size. Nothing more will arrive, so stop.
        _log.warning(
          'request #$requestId: stream ended at $position of '
          '${span.endInclusive}',
        );
        return;
      } on _ClientGone {
        rethrow;
      } on Object catch (e) {
        if (cancel.isCancelled) return;
        if (DateTime.now().isAfter(deadline)) {
          _log.warning(
            'request #$requestId giving up after ${++attempt} attempts',
            e,
          );
          rethrow;
        }
        attempt++;
        _log.info(
          'request #$requestId retrying from $position (attempt $attempt)',
        );
        await Future<void>.delayed(retryBackoff);
      }
    }
  }

  /// Flushes [socket], returning as soon as either the flush completes or the
  /// client goes away.
  ///
  /// A flush onto a socket whose peer has stopped reading never completes, so
  /// it is raced against cancellation; otherwise a vanished client would
  /// wedge this response, and its SMB read, for good.
  Future<void> _flush(Socket socket, CancelToken cancel) async {
    final flushed = socket.flush().then<bool>(
      (_) => true,
      onError: (Object _) => false,
    );
    final won = await Future.any<bool?>([
      flushed,
      cancel.whenCancelled.then<bool?>((_) => null),
      if (stallTimeout > Duration.zero)
        Future<bool?>.delayed(stallTimeout, () => false),
    ]);
    if (won == null || !won) throw const _ClientGone();
  }

  /// Serialises a status line and [headers] into a response head.
  static String _statusLineAndHeaders(int status, Map<String, String> headers) {
    final buffer = StringBuffer()
      ..write('HTTP/1.1 $status ${_reasonPhrase(status)}\r\n');
    headers.forEach((name, value) => buffer.write('$name: $value\r\n'));
    // Keep-alive is not offered: see the library comment.
    buffer.write('connection: close\r\n\r\n');
    return buffer.toString();
  }

  static String _reasonPhrase(int status) => switch (status) {
    HttpStatus.ok => 'OK',
    HttpStatus.partialContent => 'Partial Content',
    HttpStatus.notFound => 'Not Found',
    HttpStatus.methodNotAllowed => 'Method Not Allowed',
    HttpStatus.requestedRangeNotSatisfiable => 'Range Not Satisfiable',
    _ => 'Error',
  };

  /// Whether an `If-Range` value still matches the resource.
  ///
  /// The value is either an entity tag or an HTTP date. A date is compared for
  /// exact equality rather than ordering, because any change to the file at
  /// all invalidates a range the client started earlier.
  static bool _validatorMatches(
    String ifRange, {
    required String etag,
    required DateTime lastModified,
  }) {
    final value = ifRange.trim();
    if (value.isEmpty) return false;
    if (value.startsWith('"') || value.startsWith('W/')) {
      // A weak tag may never be used for a range request.
      if (value.startsWith('W/')) return false;
      return value == etag;
    }
    try {
      final parsed = HttpDate.parse(value);
      // HTTP dates have one-second resolution, so compare at that precision.
      return parsed.millisecondsSinceEpoch ~/ 1000 ==
          lastModified.millisecondsSinceEpoch ~/ 1000;
    } on Exception {
      return false;
    }
  }

  /// `Content-Disposition: inline` with an RFC 5987 encoded filename.
  ///
  /// The name is percent-encoded as UTF-8 so that accents and emoji survive,
  /// and the `filename*` form is used because the plain `filename` form
  /// cannot carry them.
  static String _contentDisposition(String filename) =>
      "inline; filename*=UTF-8''${Uri.encodeComponent(filename)}";

  /// Answers [request] with [status], no body, and no detached socket.
  ///
  /// The bodyless responses cannot stall, so they go through the ordinary
  /// [HttpResponse] and keep its framing.
  Future<void> _failEmpty(
    HttpRequest request,
    int status, {
    Map<String, String> extraHeaders = const {},
  }) async {
    final response = request.response..statusCode = status;
    extraHeaders.forEach(response.headers.set);
    response.contentLength = 0;
    try {
      await response.close();
    } on Object {
      // The client may already be gone; there is nothing to report.
    }
  }
}

/// Thrown internally when the HTTP client disconnects mid-response.
class _ClientGone implements Exception {
  const new();

  @override
  String toString() => 'client disconnected';
}

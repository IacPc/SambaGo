import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/streaming/chunk_cache.dart';
import 'package:samba_go/streaming/local_media_server.dart';

/// The size of the file every test serves: 3 MiB, comfortably past the
/// server's 1 MiB cacheable-range limit so that both the cached probe path and
/// the streaming path get exercised.
const int fileSize = 3 * 1024 * 1024;
const videoPath = 'Movies/clip.mkv';

void main() {
  late FakeSmbRepository fake;
  late LocalMediaServer server;
  late Uri url;
  late HttpClient client;

  /// The byte the pattern file holds at [offset].
  int expectedByte(int offset) => offset % 251;

  Future<void> startWith({
    Duration chunkDelay = Duration.zero,
    int smbChunkSize = 64 * 1024,
    Duration retryDeadline = const Duration(seconds: 10),
    Duration retryBackoff = const Duration(milliseconds: 10),
    int size = fileSize,
  }) async {
    fake = FakeSmbRepository(
      nodes: {videoPath: FakeNode.pattern(size)},
      chunkSize: smbChunkSize,
      chunkDelay: chunkDelay,
    );
    server = LocalMediaServer(
      cache: ChunkCache(maxBytes: 4 * 1024 * 1024),
      idleTimeout: Duration.zero,
      retryDeadline: retryDeadline,
      retryBackoff: retryBackoff,
    );
    await server.start();
    url = server.publish(
      path: SmbPath.parseOrThrow(videoPath),
      size: size,
      modified: DateTime.utc(2026, 3, 4, 5, 6, 7),
      repository: fake,
      poolKey: 'nas:445/media',
    );
    client = HttpClient();
  }

  setUp(() async {
    await startWith();
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
  });

  Future<HttpClientResponse> request(
    Uri target, {
    String method = 'GET',
    Map<String, String> headers = const {},
  }) async {
    final req = await client.openUrl(method, target);
    headers.forEach(req.headers.set);
    return await req.close();
  }

  group('binding', () {
    test('listens on loopback only, on a random port', () {
      // Section 4.4.1: never anyIPv4, because any host on the LAN could
      // then read the user's share without the token.
      expect(server.isRunning, isTrue);
      expect(server.port, greaterThan(0));
      expect(url.host, '127.0.0.1');
      expect(url.port, server.port);
    });

    test('the URL keeps the filename, with its extension, last', () {
      // Some players decide how to demux from the URL extension.
      expect(url.pathSegments.last, 'clip.mkv');
      expect(url.pathSegments, hasLength(3));
    });

    test('the token is 128 bits of randomness and is not the id', () {
      final token = url.pathSegments.first;
      expect(token.length, greaterThanOrEqualTo(21));
      expect(token, isNot(url.pathSegments[1]));
    });
  });

  group('full GET', () {
    test('returns 200 with the whole body and the right bytes', () async {
      final response = await request(url);
      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers.value(HttpHeaders.acceptRangesHeader), 'bytes');
      expect(response.contentLength, fileSize);

      final bytes = await collect(response);
      expect(bytes, hasLength(fileSize));
      expect(bytes.first, expectedByte(0));
      expect(bytes[1000], expectedByte(1000));
      expect(bytes.last, expectedByte(fileSize - 1));
    });

    test('sends the MIME type from the map, not a guess', () async {
      final response = await request(url);
      expect(response.headers.contentType?.mimeType, 'video/x-matroska');
      await response.drain<void>();
    });

    test('sends a strong ETag and a Last-Modified', () async {
      final response = await request(url);
      final etag = response.headers.value(HttpHeaders.etagHeader);
      expect(etag, isNotNull);
      expect(etag, startsWith('"'));
      expect(etag, isNot(startsWith('W/')));
      expect(response.headers.value(HttpHeaders.lastModifiedHeader), isNotNull);
      await response.drain<void>();
    });

    test('sends an inline Content-Disposition with a UTF-8 filename', () async {
      final unicodeFake = FakeSmbRepository(
        nodes: {'Filmi/cittá 🎬.mkv': FakeNode.pattern(64)},
      );
      final unicodeUrl = server.publish(
        path: SmbPath.parseOrThrow('Filmi/cittá 🎬.mkv'),
        size: 64,
        modified: DateTime.utc(2026),
        repository: unicodeFake,
      );
      final response = await request(unicodeUrl);
      final disposition = response.headers.value('content-disposition');
      expect(disposition, startsWith('inline;'));
      expect(disposition, contains("filename*=UTF-8''"));
      // The name must survive as percent-encoded UTF-8, not be mangled.
      expect(disposition, contains('%F0%9F%8E%AC'));
      await response.drain<void>();
    });
  });

  group('HEAD', () {
    test('returns the headers and no body', () async {
      final response = await request(url, method: 'HEAD');
      expect(response.statusCode, HttpStatus.ok);
      expect(response.contentLength, fileSize);
      expect(response.headers.value(HttpHeaders.acceptRangesHeader), 'bytes');
      final bytes = await collect(response);
      expect(bytes, isEmpty, reason: 'a HEAD response carries no body');
    });

    test('issues no SMB read at all', () async {
      final response = await request(url, method: 'HEAD');
      await response.drain<void>();
      expect(fake.reads, isEmpty);
    });
  });

  group('ranges', () {
    test(
      "AVPlayer's bytes=0-1 probe returns 206 with exactly 2 bytes",
      () async {
        // The single most important compatibility requirement in section
        // 4.4.1: a 200 here makes AVPlayer abandon the asset.
        final response = await request(
          url,
          headers: {HttpHeaders.rangeHeader: 'bytes=0-1'},
        );
        expect(response.statusCode, HttpStatus.partialContent);
        expect(response.contentLength, 2);
        expect(
          response.headers.value(HttpHeaders.contentRangeHeader),
          'bytes 0-1/$fileSize',
        );
        final bytes = await collect(response);
        expect(bytes, [expectedByte(0), expectedByte(1)]);
      },
    );

    test('a mid-file range returns exactly those bytes', () async {
      const start = 1_000_000;
      const end = 1_000_099;
      final response = await request(
        url,
        headers: {HttpHeaders.rangeHeader: 'bytes=$start-$end'},
      );
      expect(response.statusCode, HttpStatus.partialContent);
      expect(response.contentLength, 100);
      final bytes = await collect(response);
      expect(bytes, hasLength(100));
      // Proves the offset was honoured, not just the length.
      expect(bytes.first, expectedByte(start));
      expect(bytes.last, expectedByte(end));
    });

    test('a tail range serves the end of the file', () async {
      // What a player does to find an MP4 moov atom at the end.
      final response = await request(
        url,
        headers: {HttpHeaders.rangeHeader: 'bytes=-1024'},
      );
      expect(response.statusCode, HttpStatus.partialContent);
      expect(response.contentLength, 1024);
      expect(
        response.headers.value(HttpHeaders.contentRangeHeader),
        'bytes ${fileSize - 1024}-${fileSize - 1}/$fileSize',
      );
      final bytes = await collect(response);
      expect(bytes.last, expectedByte(fileSize - 1));
    });

    test('an open-ended range streams to the end', () async {
      final response = await request(
        url,
        headers: {HttpHeaders.rangeHeader: 'bytes=0-'},
      );
      expect(response.statusCode, HttpStatus.partialContent);
      expect(response.contentLength, fileSize);
      final bytes = await collect(response);
      expect(bytes, hasLength(fileSize));
      expect(bytes.last, expectedByte(fileSize - 1));
    });

    test('a malformed range is ignored and yields a full 200', () async {
      final response = await request(
        url,
        headers: {HttpHeaders.rangeHeader: 'bytes=500-100'},
      );
      expect(response.statusCode, HttpStatus.ok);
      expect(response.contentLength, fileSize);
      await response.drain<void>();
    });

    test('an unsatisfiable range yields 416 with Content-Range', () async {
      final response = await request(
        url,
        headers: {HttpHeaders.rangeHeader: 'bytes=$fileSize-'},
      );
      expect(response.statusCode, HttpStatus.requestedRangeNotSatisfiable);
      expect(
        response.headers.value(HttpHeaders.contentRangeHeader),
        'bytes */$fileSize',
      );
      await response.drain<void>();
    });

    test('a multi-range request is served as the first range', () async {
      final response = await request(
        url,
        headers: {HttpHeaders.rangeHeader: 'bytes=0-9,2000-2009'},
      );
      expect(response.statusCode, HttpStatus.partialContent);
      expect(response.contentLength, 10);
      expect(
        response.headers.value(HttpHeaders.contentRangeHeader),
        'bytes 0-9/$fileSize',
      );
      await response.drain<void>();
    });
  });

  group('If-Range', () {
    test('a matching ETag keeps the range', () async {
      final probe = await request(url);
      final etag = probe.headers.value(HttpHeaders.etagHeader)!;
      await probe.drain<void>();

      final response = await request(
        url,
        headers: {
          HttpHeaders.rangeHeader: 'bytes=0-9',
          HttpHeaders.ifRangeHeader: etag,
        },
      );
      expect(response.statusCode, HttpStatus.partialContent);
      expect(response.contentLength, 10);
      await response.drain<void>();
    });

    test('a stale ETag drops the range and sends the whole body', () async {
      final response = await request(
        url,
        headers: {
          HttpHeaders.rangeHeader: 'bytes=0-9',
          HttpHeaders.ifRangeHeader: '"not-the-current-etag"',
        },
      );
      expect(response.statusCode, HttpStatus.ok);
      expect(response.contentLength, fileSize);
      await response.drain<void>();
    });

    test('a weak validator may never be used for a range', () async {
      final response = await request(
        url,
        headers: {
          HttpHeaders.rangeHeader: 'bytes=0-9',
          HttpHeaders.ifRangeHeader: 'W/"weak"',
        },
      );
      expect(response.statusCode, HttpStatus.ok);
      await response.drain<void>();
    });

    test('a matching Last-Modified date keeps the range', () async {
      final probe = await request(url);
      final date = probe.headers.value(HttpHeaders.lastModifiedHeader)!;
      await probe.drain<void>();

      final response = await request(
        url,
        headers: {
          HttpHeaders.rangeHeader: 'bytes=0-9',
          HttpHeaders.ifRangeHeader: date,
        },
      );
      expect(response.statusCode, HttpStatus.partialContent);
      await response.drain<void>();
    });
  });

  group('access control', () {
    test('a wrong token is a flat 404', () async {
      final bad = url.replace(
        pathSegments: ['deadbeefdeadbeefdeadbe', ...url.pathSegments.skip(1)],
      );
      final response = await request(bad);
      expect(response.statusCode, HttpStatus.notFound);
      expect(response.contentLength, 0);
      await response.drain<void>();
      expect(fake.reads, isEmpty, reason: 'no SMB read on a bad token');
    });

    test('an unknown id is the same 404, revealing nothing', () async {
      final bad = url.replace(
        pathSegments: [url.pathSegments.first, '9999', 'clip.mkv'],
      );
      final response = await request(bad);
      expect(response.statusCode, HttpStatus.notFound);
      await response.drain<void>();
    });

    test('a short path is a 404', () async {
      final response = await request(
        url.replace(pathSegments: [url.pathSegments.first]),
      );
      expect(response.statusCode, HttpStatus.notFound);
      await response.drain<void>();
    });

    test('restarting the server invalidates the old token', () async {
      final oldToken = url.pathSegments.first;
      await server.stop();
      await server.start();
      expect(server.registry.isValidToken(oldToken), isFalse);
    });

    test('a method other than GET or HEAD is refused', () async {
      final response = await request(url, method: 'PUT');
      expect(response.statusCode, HttpStatus.methodNotAllowed);
      expect(response.headers.value(HttpHeaders.allowHeader), 'GET, HEAD');
      await response.drain<void>();
    });
  });

  group('concurrency and cancellation', () {
    test('serves 10 concurrent range requests correctly', () async {
      await server.stop();
      await startWith(chunkDelay: const Duration(milliseconds: 1));

      final futures = <Future<void>>[];
      for (var i = 0; i < 10; i++) {
        final start = i * 100000;
        final end = start + 999;
        futures.add(
          request(
            url,
            headers: {HttpHeaders.rangeHeader: 'bytes=$start-$end'},
          ).then((response) async {
            expect(response.statusCode, HttpStatus.partialContent);
            final bytes = await collect(response);
            expect(bytes, hasLength(1000));
            expect(bytes.first, expectedByte(start));
            expect(bytes.last, expectedByte(end));
          }),
        );
      }
      await Future.wait(futures);
      expect(fake.peakConcurrentReads, greaterThan(1));
    });

    test('a client that goes away cancels the SMB read behind it', () async {
      // Section 10.2 names this one explicitly: "assert that the fake saw
      // the cancel". It is the behaviour that stops seek-heavy playback
      // piling up abandoned reads until it stalls.
      //
      // A raw socket is used rather than HttpClient because this must
      // reproduce what a player actually does -- close the connection on a
      // seek -- and because HttpClient.close(force: true) does not in fact
      // close an in-flight connection.
      await server.stop();
      await startWith(
        chunkDelay: const Duration(milliseconds: 20),
        smbChunkSize: 32 * 1024,
      );

      final socket = await Socket.connect('127.0.0.1', server.port!);
      socket.write(
        'GET ${url.path} HTTP/1.1\r\n'
        'Host: 127.0.0.1\r\n'
        'Range: bytes=0-${fileSize - 1}\r\n\r\n',
      );
      await socket.flush();

      final gotSome = Completer<void>();
      var received = 0;
      final subscription = socket.listen((data) {
        received += data.length;
        if (received > 20000 && !gotSome.isCompleted) gotSome.complete();
      }, onError: (Object _) {});
      await gotSome.future;
      await subscription.cancel();
      await socket.close();
      socket.destroy();

      await pumpUntil(() => fake.cancelledReadCount > 0);

      expect(
        fake.cancelledReadCount,
        greaterThan(0),
        reason: 'the SMB read must be cancelled when the client disconnects',
      );
      expect(
        fake.totalBytesDelivered,
        lessThan(fileSize),
        reason: 'the read must stop early, not run to completion',
      );
      expect(
        fake.concurrentReads,
        0,
        reason: 'no SMB read may be left in flight',
      );
      await pumpUntil(() => server.activeConnections == 0);
      expect(
        server.activeConnections,
        0,
        reason: 'the request handler must not leak',
      );
    });

    test('a slow consumer keeps memory bounded', () async {
      // The fake is an async* generator, so it only produces a chunk when
      // the consumer takes one. If the server buffered instead of
      // propagating backpressure, the fake would race ahead to EOF.
      //
      // The file is far larger than the kernel's socket buffer, so a
      // consumer that reads nothing cannot account for the whole file.
      const bigSize = 48 * 1024 * 1024;
      await server.stop();
      await startWith(size: bigSize, smbChunkSize: 256 * 1024);

      final socket = await Socket.connect('127.0.0.1', server.port!);
      socket.write('GET ${url.path} HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n');
      await socket.flush();

      // Read nothing for a while: the socket buffer fills and the SMB read
      // must suspend rather than run on.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final deliveredWhileIdle = fake.totalBytesDelivered;

      expect(
        deliveredWhileIdle,
        lessThan(bigSize ~/ 2),
        reason:
            'backpressure must stop the SMB read running to EOF; '
            'delivered $deliveredWhileIdle of $bigSize',
      );

      // Now drain it and confirm the whole body still arrives.
      var received = 0;
      final done = Completer<void>();
      socket.listen(
        (data) => received += data.length,
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        onError: (Object _) {
          if (!done.isCompleted) done.complete();
        },
      );
      await done.future;
      socket.destroy();

      expect(fake.totalBytesDelivered, bigSize);
      // The body follows the response head, so what arrived is at least it.
      expect(received, greaterThanOrEqualTo(bigSize));
    });
  });

  group('resilience', () {
    test(
      'an SMB failure mid-stream is retried and the body is intact',
      () async {
        await server.stop();
        await startWith();
        // Drop the connection once, a little way in. The server must resume
        // from the exact offset it reached -- no missing and no duplicated
        // bytes -- before the response is allowed to fail.
        fake.fault = const FakeFault(afterBytes: 256 * 1024);

        final response = await request(url);
        expect(response.statusCode, HttpStatus.ok);
        final bytes = await collect(response);

        expect(bytes, hasLength(fileSize));
        for (final offset in [
          0,
          100,
          256 * 1024 - 1,
          256 * 1024,
          fileSize - 1,
        ]) {
          expect(
            bytes[offset],
            expectedByte(offset),
            reason: 'byte $offset must survive the reconnect',
          );
        }
        expect(
          fake.reads.length,
          greaterThan(1),
          reason: 'the read must have been re-issued',
        );
      },
    );

    test(
      'a failure that never clears truncates the body, after retrying',
      () async {
        await server.stop();
        await startWith(retryDeadline: const Duration(milliseconds: 200));
        fake.fault = const FakeFault(afterBytes: 0, occurrences: 1 << 30);

        // The status line is already on the wire by the time the body fails,
        // so the client sees a body shorter than Content-Length rather than a
        // 5xx. That is the correct HTTP outcome, and the player retries.
        final socket = await Socket.connect('127.0.0.1', server.port!);
        socket.write('GET ${url.path} HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n');
        await socket.flush();
        final head = BytesBuilder();
        final done = Completer<void>();
        socket.listen(
          head.add,
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          onError: (Object _) {
            if (!done.isCompleted) done.complete();
          },
        );
        await done.future;
        socket.destroy();

        final text = String.fromCharCodes(head.takeBytes());
        expect(text, startsWith('HTTP/1.1 200 OK'));
        expect(text, contains('content-length: $fileSize'));
        final bodyStart = text.indexOf('\r\n\r\n') + 4;
        expect(
          text.length - bodyStart,
          lessThan(fileSize),
          reason: 'the body must be truncated once retries are exhausted',
        );
        expect(
          fake.reads.length,
          greaterThan(1),
          reason: 'it must have retried before giving up',
        );
      },
    );
  });

  group('cache', () {
    test('a repeated probe is served without a second SMB read', () async {
      const headers = {HttpHeaders.rangeHeader: 'bytes=0-1'};
      final first = await request(url, headers: headers);
      await collect(first);
      final readsAfterFirst = fake.reads.length;

      final second = await request(url, headers: headers);
      final bytes = await collect(second);

      expect(bytes, [expectedByte(0), expectedByte(1)]);
      expect(
        fake.reads.length,
        readsAfterFirst,
        reason: 'the second probe must come from the cache',
      );
      expect(server.cache.stats.hits, greaterThan(0));
    });

    test('a probe reads an aligned window, giving read-ahead', () async {
      await request(
        url,
        headers: {HttpHeaders.rangeHeader: 'bytes=0-1'},
      ).then(collect);
      // A 2-byte probe pulls a whole cache chunk, so the bytes right after
      // it are already in memory for the sequential read that follows.
      expect(fake.reads.single.offset, 0);
      expect(fake.reads, hasLength(1));
      expect(
        fake.totalBytesDelivered,
        greaterThanOrEqualTo(server.cache.chunkSize),
      );
    });

    test('stopping the server empties the cache', () async {
      await request(
        url,
        headers: {HttpHeaders.rangeHeader: 'bytes=0-1'},
      ).then(collect);
      expect(server.cache.length, greaterThan(0));
      await server.stop();
      expect(server.cache.length, 0);
    });
  });

  group('edge cases', () {
    test('an empty file is served as an empty 200', () async {
      final emptyFake = FakeSmbRepository(
        nodes: {'empty.bin': FakeNode.file(bytes: Uint8List(0))},
      );
      final emptyUrl = server.publish(
        path: SmbPath.parseOrThrow('empty.bin'),
        size: 0,
        modified: DateTime.utc(2026),
        repository: emptyFake,
      );
      final response = await request(emptyUrl);
      expect(response.statusCode, HttpStatus.ok);
      expect(response.contentLength, 0);
      expect(await collect(response), isEmpty);
    });

    test('a range on an empty file is a 416', () async {
      final emptyFake = FakeSmbRepository(
        nodes: {'empty.bin': FakeNode.file(bytes: Uint8List(0))},
      );
      final emptyUrl = server.publish(
        path: SmbPath.parseOrThrow('empty.bin'),
        size: 0,
        modified: DateTime.utc(2026),
        repository: emptyFake,
      );
      final response = await request(
        emptyUrl,
        headers: {HttpHeaders.rangeHeader: 'bytes=0-'},
      );
      expect(response.statusCode, HttpStatus.requestedRangeNotSatisfiable);
      await response.drain<void>();
    });

    test('publishing the same file twice reuses one id', () {
      final again = server.publish(
        path: SmbPath.parseOrThrow(videoPath),
        size: fileSize,
        modified: DateTime.utc(2026, 3, 4, 5, 6, 7),
        repository: fake,
        poolKey: 'nas:445/media',
      );
      expect(again, url);
    });

    test('publish before start is refused', () async {
      final stopped = LocalMediaServer();
      expect(
        () => stopped.publish(
          path: SmbPath.parseOrThrow('a.mkv'),
          size: 1,
          modified: DateTime.utc(2026),
          repository: fake,
        ),
        throwsStateError,
      );
    });
  });
}

/// Reads an HTTP response body into one list.
Future<List<int>> collect(HttpClientResponse response) async {
  final out = <int>[];
  await response.forEach(out.addAll);
  return out;
}

/// Waits until [condition] holds, or fails the test after a second.
Future<void> pumpUntil(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

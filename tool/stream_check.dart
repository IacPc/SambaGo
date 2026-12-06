// A command-line harness whose printed report is its result.
// ignore_for_file: avoid_print
/// Serves a local media file through the real [LocalMediaServer] and drives it
/// with a real player, to close the M0 criterion that the loopback range
/// server works with players rather than only with tests.
///
/// The 37 unit tests exercise the server through raw sockets, which is what a
/// player looks like on the wire -- but a player is still the thing that has
/// to work, and only a player exercises the sequence it actually uses: probe
/// the head, seek to the `moov` atom at the tail, then read forward.
///
/// `ffprobe` is the default client because it is scriptable and its exit code
/// means something: it has to parse a container to report a duration, so a
/// successful probe proves range handling end to end. `--vlc` additionally
/// launches VLC, which is one of the two Android players section 11 names.
///
///     dart run tool/stream_check.dart                     # the seeded media
///     dart run tool/stream_check.dart --file path/to.mkv
///     dart run tool/stream_check.dart --vlc
///
/// The file is served from memory through [FakeSmbRepository], not from a real
/// share: this checks the HTTP and range layer, which is what has no server
/// dependency. `tool/m0_spike.dart` is what checks SMB.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:samba_go/core/logging.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/streaming/local_media_server.dart';

/// The files the seeder generates, in the order they are most interesting.
const List<String> _seeded = <String>[
  'test_server/data/public/media/moov-at-end.mp4',
  'test_server/data/public/media/faststart.mp4',
  'test_server/data/public/media/with-subs.mkv',
  'test_server/data/public/media/4k-hevc.mp4',
];

int _passed = 0;
int _failed = 0;

Future<void> main(List<String> args) async {
  AppLog().install(verbosity: LogVerbosity.quiet);

  final explicit = _option(args, '--file');
  final files = explicit != null
      ? <String>[explicit]
      : _seeded.where((p) => File(p).existsSync()).toList();

  if (files.isEmpty) {
    print('No media to serve.');
    print(
      'Seed it with:  python3 -I test_server/seed_dataset.py '
      '--root test_server/data --skip-big',
    );
    print('or name one:   dart run tool/stream_check.dart --file path/to.mkv');
    exit(2);
  }

  if (!await _hasFfprobe()) {
    print('ffprobe is not installed, so a player cannot be driven here.');
    exit(2);
  }

  print('SambaGo streaming check');
  print('Serving ${files.length} file(s) through the real LocalMediaServer.');
  print('');

  for (final path in files) {
    await _checkFile(path, launchVlc: args.contains('--vlc'));
    print('');
  }

  print('=' * 68);
  print('STREAM CHECK: $_passed passed, $_failed failed');
  print('=' * 68);
  exitCode = _failed == 0 ? 0 : 1;
}

Future<void> _checkFile(String localPath, {required bool launchVlc}) async {
  final file = File(localPath);
  final bytes = await file.readAsBytes();
  final name = localPath.split('/').last;
  print('-- $name (${_kib(bytes.length)}) --');

  // Served from memory, so this measures the HTTP and range layer only.
  final repository = FakeSmbRepository(
    nodes: {name: FakeNode.file(bytes: bytes)},
  );
  final server = LocalMediaServer();
  await server.start();
  try {
    final url = server.publish(
      path: SmbPath.parseOrThrow(name),
      size: bytes.length,
      modified: file.lastModifiedSync(),
      repository: repository,
    );
    // The token is in this URL, so it must not be printed in full.
    print('   url: ${Redact.proxyUrl(url)}');

    await _expectFullBody(url, bytes);
    await _expectRange(url, bytes);
    await _expectTailRange(url, bytes);
    await _expectProbeRange(url);
    await _expectHead(url, bytes.length);
    await _expectUnauthorised(url);
    await _ffprobe(url, name);
    _reportReads(repository, bytes.length);

    if (launchVlc) {
      await _vlcOnFreshServer(bytes, name, file);
    }
  } finally {
    await server.stop();
  }
}

// ----------------------------------------------------------------- checks

Future<void> _expectFullBody(Uri url, Uint8List expected) async {
  final result = await _curl(url, range: null);
  if (result.status != 200) {
    return _fail('a plain GET returns 200', 'got ${result.status}');
  }
  if (result.body.length != expected.length) {
    return _fail(
      'a plain GET returns the whole file',
      'got ${result.body.length} of ${expected.length} bytes',
    );
  }
  for (var i = 0; i < expected.length; i++) {
    if (result.body[i] != expected[i]) {
      return _fail('a plain GET returns the file unchanged', 'byte $i differs');
    }
  }
  _pass('a plain GET returns all ${_kib(expected.length)} unchanged');
}

Future<void> _expectRange(Uri url, Uint8List expected) async {
  const start = 1024;
  const end = 5119;
  final result = await _curl(url, range: 'bytes=$start-$end');
  if (result.status != 206) {
    return _fail('a mid-file range returns 206', 'got ${result.status}');
  }
  if (result.body.length != end - start + 1) {
    return _fail(
      'a mid-file range returns exactly the bytes asked for',
      'got ${result.body.length}, wanted ${end - start + 1}',
    );
  }
  for (var i = 0; i < result.body.length; i++) {
    if (result.body[i] != expected[start + i]) {
      return _fail(
        'a mid-file range returns the right bytes',
        'byte ${start + i} differs, so the offset was not honoured',
      );
    }
  }
  final cr = result.headers['content-range'];
  if (cr != 'bytes $start-$end/${expected.length}') {
    return _fail('content-range names the span and the total', 'got "$cr"');
  }
  _pass('a mid-file range returns the right 4 KiB, with "$cr"');
}

Future<void> _expectTailRange(Uri url, Uint8List expected) async {
  // The read a player makes to find a `moov` atom at the end of an MP4.
  final result = await _curl(url, range: 'bytes=-65536');
  final wanted = expected.length < 65536 ? expected.length : 65536;
  if (result.status != 206 || result.body.length != wanted) {
    return _fail(
      'a suffix range reads the tail',
      'status ${result.status}, ${result.body.length} bytes, '
          'wanted $wanted',
    );
  }
  final offset = expected.length - wanted;
  for (var i = 0; i < wanted; i++) {
    if (result.body[i] != expected[offset + i]) {
      return _fail('a suffix range reads the real tail', 'byte $i differs');
    }
  }
  _pass('a suffix range reads the last ${_kib(wanted)} correctly');
}

Future<void> _expectProbeRange(Uri url) async {
  // AVPlayer opens with this exact probe and wants a 206 of two bytes.
  final result = await _curl(url, range: 'bytes=0-1');
  (result.status == 206 && result.body.length == 2)
      ? _pass("AVPlayer's \"bytes=0-1\" probe returns a 206 of 2 bytes")
      : _fail(
          "AVPlayer's \"bytes=0-1\" probe",
          'status ${result.status}, ${result.body.length} bytes',
        );
}

Future<void> _expectHead(Uri url, int size) async {
  final result = await _curl(url, range: null, head: true);
  final length = result.headers['content-length'];
  final ranges = result.headers['accept-ranges'];
  if (result.status != 200) {
    return _fail('HEAD returns 200', 'got ${result.status}');
  }
  if (length != '$size') {
    return _fail('HEAD reports the size', 'content-length is "$length"');
  }
  if (ranges != 'bytes') {
    return _fail('HEAD advertises range support', 'accept-ranges is "$ranges"');
  }
  _pass('HEAD reports $size bytes and accept-ranges: bytes');
}

Future<void> _expectUnauthorised(Uri url) async {
  // A wrong token must be a 404, not a 403: a 403 would confirm the id.
  final segments = List<String>.from(url.pathSegments);
  segments[0] = 'x' * segments[0].length;
  final result = await _curl(url.replace(pathSegments: segments), range: null);
  result.status == 404
      ? _pass('a wrong token gets 404, which does not confirm the id exists')
      : _fail('a wrong token gets 404', 'got ${result.status}');
}

Future<void> _ffprobe(Uri url, String name) async {
  final result = await Process.run('ffprobe', <String>[
    '-v',
    'error',
    '-show_entries',
    'format=duration,format_name',
    '-of',
    'default=noprint_wrappers=1',
    url.toString(),
  ]);
  if (result.exitCode != 0) {
    return _fail(
      'ffprobe parses the stream over HTTP',
      '${result.stderr}'.trim().split('\n').take(3).join(' / '),
    );
  }
  final fields = '${result.stdout}'
      .trim()
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .join(', ');
  // ffprobe has to seek to parse a container, so this is the real check.
  _pass('ffprobe parsed it over HTTP: $fields');
}

/// Launches VLC against a server of its own, and judges it by the bytes the
/// repository actually served rather than by what VLC printed.
///
/// Scraping VLC's log turned out to be the wrong criterion twice over: run
/// headless it reports video-output failures because there is no display
/// ("Failed to create video converter"), and on this machine it also reports
/// a missing NVIDIA VDPAU backend. VLC exits 0 in both cases and the proxy
/// was never involved. A check that fails for the wrong reason teaches you to
/// ignore it.
///
/// Bytes served cannot be argued with. The server is fresh so its chunk cache
/// is empty, which means every byte VLC consumed had to come through
/// [FakeSmbRepository] and be counted.
Future<void> _vlcOnFreshServer(Uint8List bytes, String name, File file) async {
  final repository = FakeSmbRepository(
    nodes: {name: FakeNode.file(bytes: bytes)},
  );
  final server = LocalMediaServer();
  await server.start();
  try {
    final url = server.publish(
      path: SmbPath.parseOrThrow(name),
      size: bytes.length,
      modified: file.lastModifiedSync(),
      repository: repository,
    );
    print('   launching VLC (headless, dummy output) for 6 seconds...');
    final process = await Process.start('vlc', <String>[
      '--intf', 'dummy',
      // Demux and decode but do not render: there is no display here, and
      // rendering is not what this check is about.
      '--vout', 'dummy',
      '--aout', 'dummy',
      '--play-and-exit',
      '--run-time', '6',
      url.toString(),
    ]);
    // Drained so VLC never blocks on a full pipe; kept only for diagnostics.
    final log = <String>[];
    process.stderr.transform(const SystemEncoding().decoder).listen(log.add);
    process.stdout.transform(const SystemEncoding().decoder).listen(log.add);
    final code = await process.exitCode.timeout(
      const Duration(seconds: 25),
      onTimeout: () {
        process.kill();
        return -1;
      },
    );

    final served = repository.totalBytesDelivered;
    final requests = repository.reads.length;
    print('   VLC pulled ${_kib(served)} in $requests read(s), exit $code');

    // A player that merely connects and gives up reads a few KiB of header.
    // Demanding a real fraction of the file distinguishes playing from
    // probing; a 6-second run of a 10-second clip should fetch most of it.
    final enough = bytes.length < 65536 ? bytes.length : 65536;
    if (code != 0) {
      _fail('VLC played it over the proxy', 'exit $code');
    } else if (served < enough) {
      _fail(
        'VLC played it over the proxy',
        'only ${_kib(served)} reached VLC, expected at least '
            '${_kib(enough)}',
      );
    } else {
      _pass('VLC played ${_kib(served)} over the proxy and exited 0');
    }
  } finally {
    await server.stop();
  }
}

void _reportReads(FakeSmbRepository repository, int size) {
  // Section 4.4.1: reads must not pile up, and memory must stay bounded.
  final reads = repository.reads.length;
  final delivered = repository.totalBytesDelivered;
  final peak = repository.peakConcurrentReads;
  print(
    '   reads: $reads, ${_kib(delivered)} delivered '
    '(file is ${_kib(size)}), peak concurrency $peak, '
    'cancelled ${repository.cancelledReadCount}',
  );
  peak <= 2
      ? _pass('no read pile-up: peak concurrency was $peak')
      : _fail('no read pile-up', 'peak concurrency reached $peak');
}

// ---------------------------------------------------------------- helpers

/// A minimal HTTP response, read with curl rather than `HttpClient`.
///
/// `HttpClient` is the one client the server is not written for: the body path
/// detaches the socket and sends `connection: close`, and `HttpClient`'s
/// connection reuse interacts badly with that. curl is also closer to what a
/// player does.
class _Response {
  new(this.status, this.headers, this.body);

  final int status;
  final Map<String, String> headers;
  final Uint8List body;
}

Future<_Response> _curl(
  Uri url, {
  required String? range,
  bool head = false,
}) async {
  final dir = await Directory.systemTemp.createTemp('stream-check');
  final bodyFile = File('${dir.path}/body');
  final headerFile = File('${dir.path}/headers');
  try {
    final result = await Process.run('curl', <String>[
      '-s',
      '-o',
      bodyFile.path,
      '-D',
      headerFile.path,
      if (head) '-I',
      if (range != null) ...['-H', 'Range: $range'],
      url.toString(),
    ]);
    if (result.exitCode != 0) {
      throw StateError('curl failed: ${result.stderr}');
    }
    final headerText = await headerFile.readAsString();
    final lines = headerText.split('\n').map((l) => l.trim()).toList();
    final statusLine = lines.firstWhere(
      (l) => l.startsWith('HTTP/'),
      orElse: () => 'HTTP/1.1 000',
    );
    final status = int.tryParse(statusLine.split(' ')[1]) ?? 0;
    final headers = <String, String>{};
    for (final line in lines.skip(1)) {
      final colon = line.indexOf(':');
      if (colon > 0) {
        headers[line.substring(0, colon).toLowerCase()] = line
            .substring(colon + 1)
            .trim();
      }
    }
    final body = bodyFile.existsSync()
        ? await bodyFile.readAsBytes()
        : Uint8List(0);
    return _Response(status, headers, body);
  } finally {
    await dir.delete(recursive: true);
  }
}

Future<bool> _hasFfprobe() async {
  try {
    final result = await Process.run('ffprobe', <String>['-version']);
    return result.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

String? _option(List<String> args, String name) {
  final i = args.indexOf(name);
  return (i >= 0 && i + 1 < args.length) ? args[i + 1] : null;
}

String _kib(int bytes) =>
    bytes < 1024 ? '$bytes B' : '${(bytes / 1024).toStringAsFixed(1)} KiB';

void _pass(String what) {
  _passed++;
  print('   [PASS] $what');
}

void _fail(String what, String detail) {
  _failed++;
  print('   [FAIL] $what');
  print('          $detail');
}

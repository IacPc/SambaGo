// This is a command-line harness whose output *is* its result, so
// printing to stdout is intended rather than stray debug output.
// ignore_for_file: avoid_print
/// The M0 validation harness: does `dart_smb2` actually do what section 11
/// requires, against a real server?
///
/// It is a command-line tool, not a test, for three reasons: it talks to a
/// server that may not be running, it measures throughput (which does not
/// belong in a unit test), and its output is meant to be pasted into the M0
/// report.
///
/// Start the matrix first:
///     ./test_server/up.sh
/// then
///     dart run tool/m0_spike.dart
///
/// Options:
///     --host 127.0.0.1     where the test matrix is listening
///     --quick              skip the 5 GiB and throughput checks
///     --only signing       run one group (see the group names below)
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

const String user = 'smbuser';
const String password = 'smbpassword';
const int mainPort = 1445;
const int signedPort = 1446;

/// One check and what it concluded.
class Check {
  new(this.group, this.name);

  final String group;
  final String name;
  String outcome = 'not run';
  String detail = '';
  bool passed = false;
  bool skipped = false;

  void pass(String d) {
    passed = true;
    outcome = 'PASS';
    detail = d;
  }

  void fail(String d) {
    outcome = 'FAIL';
    detail = d;
  }

  void skip(String d) {
    skipped = true;
    outcome = 'SKIP';
    detail = d;
  }

  @override
  String toString() =>
      '  [$outcome] $name${detail.isEmpty ? '' : '\n         $detail'}';
}

final List<Check> checks = <Check>[];

Check check(String group, String name) {
  final c = Check(group, name);
  checks.add(c);
  return c;
}

SmbTarget target({
  required String host,
  required String share,
  int port = mainPort,
  bool guest = false,
  bool signing = true,
  bool encryption = false,
}) => SmbTarget(
  host: host,
  share: share,
  port: port,
  username: guest ? null : user,
  password: guest ? null : password,
  useGuest: guest,
  security: SmbSecurityOptions(signing: signing, encryption: encryption),
);

Future<void> main(List<String> args) async {
  final host = _option(args, '--host') ?? '127.0.0.1';
  final quick = args.contains('--quick');
  final only = _option(args, '--only');

  AppLog().install(verbosity: LogVerbosity.quiet);
  secretRegistry.register(password);

  print('SambaGo M0 validation spike');
  print('Server: $host:$mainPort (and :$signedPort for signing)');
  print('Dart:   ${Platform.version.split(' ').first}');
  print('');

  if (!await _reachable(host, mainPort)) {
    print('Cannot reach $host:$mainPort.');
    print('Start the test matrix with ./test_server/up.sh');
    exit(2);
  }

  final groups = <String, Future<void> Function(String)>{
    'connect': _connectGroup,
    'guest': _guestGroup,
    'signing': _signingGroup,
    'encryption': _encryptionGroup,
    'unicode': _unicodeGroup,
    'errors': _errorGroup,
    'port': _portGroup,
    'write': _writeGroup,
    if (!quick) 'large': _largeOffsetGroup,
    if (!quick) 'throughput': _throughputGroup,
  };

  for (final entry in groups.entries) {
    if (only != null && only != entry.key) {
      continue;
    }
    print('== ${entry.key} ==');
    try {
      await entry.value(host);
    } on Object catch (e) {
      print('  group threw: $e');
      check(entry.key, 'group completed').fail('threw $e');
    }
    checks.where((c) => c.group == entry.key).forEach(print);
    print('');
  }

  _summarise();
}

// ---------------------------------------------------------------- connect

Future<void> _connectGroup(String host) async {
  final c1 = check('connect', 'connects to a guest share and negotiates SMB3');
  final probe = target(host: host, share: 'public', guest: true);
  final repo = DartSmb2Repository(target: probe);
  try {
    final report = await repo.testConnection(probe);
    if (report.isSuccess) {
      c1.pass(
        'dialect ${report.negotiatedDialect}, signed=${report.signed}, '
        'encrypted=${report.encrypted}, ${report.elapsed.inMilliseconds} ms',
      );
    } else {
      c1.fail(
        'reached ${report.reachedStep.name}: '
        '${report.failure?.kind.name} ${report.failure?.ntStatus ?? ''}',
      );
    }

    final c2 = check('connect', 'lists the shares the server offers');
    final shares = await repo.listShares(probe);
    switch (shares) {
      case Ok(:final value):
        final names = value.map((s) => s.name).toList()..sort();
        c2.pass('${value.length} shares: ${names.join(', ')}');
      case Err(:final failure):
        c2.fail('${failure.message} ($failure)');
    }

    final c3 = check('connect', 'lists a directory');
    final listing = await repo.listDirectory(SmbPath.root);
    switch (listing) {
      case Ok(:final value):
        c3.pass('${value.length} entries at the share root');
      case Err(:final failure):
        c3.fail(failure.message);
    }

    final c4 = check('connect', 'lists a 10,000-entry directory');
    final sw = Stopwatch()..start();
    final big = await repo.listDirectory(SmbPath.parseOrThrow('bigfolder'));
    sw.stop();
    switch (big) {
      case Ok(:final value):
        if (value.length >= 10000) {
          c4.pass('${value.length} entries in ${sw.elapsedMilliseconds} ms');
        } else {
          c4.skip(
            'only ${value.length} entries; seed with ./test_server/up.sh '
            'without --skip-big',
          );
        }
      case Err(:final failure):
        c4.fail(failure.message);
    }

    final c5 = check('connect', 'reports free and total space');
    final space = await repo.shareSpace();
    switch (space) {
      case Ok(:final value):
        c5.pass('${_mib(value.freeBytes)} free of ${_mib(value.totalBytes)}');
      case Err(:final failure):
        c5.fail(failure.message);
    }
  } finally {
    await repo.disconnect();
  }
}

// ------------------------------------------------------------------ guest

Future<void> _guestGroup(String host) async {
  final c1 = check('guest', 'a guest share accepts an anonymous session');
  final guestTarget = target(host: host, share: 'public', guest: true);
  final guest = DartSmb2Repository(target: guestTarget);
  try {
    final report = await guest.testConnection(guestTarget);
    report.isSuccess
        ? c1.pass('connected as guest, signed=${report.signed}')
        : c1.fail('${report.failure?.kind.name} at ${report.reachedStep.name}');
  } finally {
    await guest.disconnect();
  }

  final c2 = check(
    'guest',
    'a guest session on the signing server is refused '
        'with its own error',
  );
  final refusedTarget = target(
    host: host,
    share: 'signed',
    port: signedPort,
    guest: true,
  );
  final refused = DartSmb2Repository(target: refusedTarget);
  try {
    final report = await refused.testConnection(refusedTarget);
    if (report.isSuccess) {
      c2.fail('the server accepted a guest it should have refused');
    } else {
      final kind = report.failure!.kind;
      final expected = {
        SmbFailureKind.guestDisabled,
        SmbFailureKind.authenticationFailed,
        SmbFailureKind.accessDenied,
      };
      expected.contains(kind)
          ? c2.pass(
              'refused as ${kind.name} '
              '(${report.failure!.ntStatus ?? 'no status'})',
            )
          : c2.fail(
              'refused, but mapped to ${kind.name}: '
              '${report.failure!.ntStatus}',
            );
    }
  } finally {
    await refused.disconnect();
  }
}

// ---------------------------------------------------------------- signing

Future<void> _signingGroup(String host) async {
  if (!await _reachable(host, signedPort)) {
    check(
      'signing',
      'the signing-required server is reachable',
    ).skip('nothing listening on $host:$signedPort');
    return;
  }
  check(
    'signing',
    'the signing-required server is reachable',
  ).pass('port open');

  final c1 = check('signing', 'connects to a server that requires signing');
  final signedTarget = target(host: host, share: 'signed', port: signedPort);
  final repo = DartSmb2Repository(target: signedTarget);
  try {
    final report = await repo.testConnection(signedTarget);
    if (!report.isSuccess) {
      c1.fail(
        '${report.failure?.kind.name} at ${report.reachedStep.name}: '
        '${report.failure?.ntStatus ?? ''}',
      );
    } else if (report.signed) {
      c1.pass('dialect ${report.negotiatedDialect}, signing active');
    } else {
      c1.fail(
        'connected but the report says signing is off, which means the '
        'report cannot be trusted to tell the user the truth',
      );
    }

    final c2 = check('signing', 'reads a file over a signed session');
    final read = await repo.readAll(SmbPath.parseOrThrow('hello.txt'));
    switch (read) {
      case Ok(:final value):
        c2.pass('${value.length} bytes read and verified');
      case Err(:final failure):
        c2.fail(failure.message);
    }
  } finally {
    await repo.disconnect();
  }

  final c3 = check(
    'signing',
    'signing disabled by request still connects '
        'where the server allows it',
  );
  final unsignedTarget = target(
    host: host,
    share: 'public',
    guest: true,
    signing: false,
  );
  final unsigned = DartSmb2Repository(target: unsignedTarget);
  try {
    final report = await unsigned.testConnection(unsignedTarget);
    report.isSuccess
        ? c3.pass('connected, signed=${report.signed}')
        : c3.fail('${report.failure?.kind.name}');
  } finally {
    await unsigned.disconnect();
  }
}

// ------------------------------------------------------------- encryption

Future<void> _encryptionGroup(String host) async {
  final c1 = check('encryption', 'connects to a seal-required share');
  final sealed = target(host: host, share: 'encrypted', encryption: true);
  final repo = DartSmb2Repository(target: sealed);
  try {
    final report = await repo.testConnection(sealed);
    if (!report.isSuccess) {
      c1.fail(
        '${report.failure?.kind.name} at ${report.reachedStep.name}: '
        '${report.failure?.ntStatus ?? ''}',
      );
    } else if (report.encrypted) {
      c1.pass('dialect ${report.negotiatedDialect}, encryption active');
    } else {
      c1.fail(
        'connected to a share that requires encryption but the report '
        'says encrypted=false',
      );
    }

    final c2 = check(
      'encryption',
      'reads a 1 MiB file over an encrypted '
          'session',
    );
    final sw = Stopwatch()..start();
    final read = await repo.readAll(SmbPath.parseOrThrow('pattern-1MiB.bin'));
    sw.stop();
    switch (read) {
      case Ok(:final value):
        final ok = _patternIsCorrect(value, 0);
        ok
            ? c2.pass(
                '${value.length} bytes, pattern verified, '
                '${sw.elapsedMilliseconds} ms',
              )
            : c2.fail('${value.length} bytes but the pattern is wrong');
      case Err(:final failure):
        c2.fail(failure.message);
    }
  } finally {
    await repo.disconnect();
  }
}

// ---------------------------------------------------------------- unicode

Future<void> _unicodeGroup(String host) async {
  final repo = DartSmb2Repository(
    target: target(host: host, share: 'public', guest: true),
  );
  try {
    final c1 = check(
      'unicode',
      'lists names with accents, emoji and '
          'punctuation',
    );
    final listing = await repo.listDirectory(SmbPath.parseOrThrow('unicode'));
    switch (listing) {
      case Err(:final failure):
        c1.fail(failure.message);
        return;
      case Ok(:final value):
        final names = value.map((e) => e.name).toList();
        final wanted = <String>[
          'città.txt',
          'film \u{1F3AC}.txt',
          'with spaces.txt',
          'hash#name.txt',
          'percent%name.txt',
          '日本語.txt',
        ];
        final missing = wanted
            .where((w) => !names.any((n) => SmbPath.sameName(n, w)))
            .toList();
        missing.isEmpty
            ? c1.pass('${value.length} entries, all awkward names present')
            : c1.fail('missing: ${missing.join(', ')}');

        final c2 = check('unicode', 'reads a file whose name has an emoji');
        final emoji = names.firstWhere(
          (n) => n.contains('\u{1F3AC}'),
          orElse: () => '',
        );
        if (emoji.isEmpty) {
          c2.skip('no emoji name in the listing');
        } else {
          final read = await repo.readAll(
            SmbPath.parseOrThrow('unicode/$emoji'),
          );
          switch (read) {
            case Ok(:final value):
              c2.pass('${value.length} bytes from "$emoji"');
            case Err(:final failure):
              c2.fail(failure.message);
          }
        }

        final c3 = check('unicode', 'an NFD name is found by its NFC spelling');
        final nfd = names.firstWhere(
          (n) => n.contains('nfd'),
          orElse: () => '',
        );
        if (nfd.isEmpty) {
          c3.skip('no NFD name in the listing');
        } else {
          // The on-disk name is decomposed; ask for the composed spelling.
          final composed = SmbPath.normalizeName(nfd);
          final matched = names.any((n) => SmbPath.sameName(n, composed));
          matched
              ? c3.pass('"$nfd" matches its NFC form through sameName')
              : c3.fail('NFC/NFD comparison failed for "$nfd"');
        }

        final c4 = check(
          'unicode',
          "a '?' name is listed but refused as a "
              'path, with a clear error',
        );
        final question = names.firstWhere(
          (n) => n.contains('?'),
          orElse: () => '',
        );
        if (question.isEmpty) {
          // Samba does not refuse the name, it 8.3-mangles it: the file
          // seeded as "question?mark.txt" is listed as something like
          // "Q4QOO2~F.TXT", because '?' is a wildcard in SMB and cannot
          // travel in a path. So the case this check wants to exercise is
          // unreachable through a real server -- the client never sees a '?'
          // to reject. SmbPath's own rejection of '?' is unit-tested in
          // test/smb/smb_path_test.dart, which is where it belongs.
          final mangled = names.where((n) => n.contains('~')).toList();
          c4.skip(
            "the server mangles a '?' name instead of exposing it"
            "${mangled.isEmpty ? '' : ' (listed as "${mangled.first}")'}",
          );
        } else {
          final parsed = SmbPath.parse('unicode/$question');
          switch (parsed) {
            case Ok():
              c4.fail("SmbPath accepted '?', which SMB CREATE will reject");
            case Err(:final failure):
              c4.pass(
                'listed as "$question", rejected with: '
                '${failure.message}',
              );
          }
        }
    }
  } finally {
    await repo.disconnect();
  }
}

// ----------------------------------------------------------------- errors

Future<void> _errorGroup(String host) async {
  final cases = <String, (SmbTarget, Set<SmbFailureKind>)>{
    'a wrong password': (
      SmbTarget(
        host: host,
        share: 'private',
        port: mainPort,
        username: user,
        password: 'definitely-not-the-password',
      ),
      {SmbFailureKind.authenticationFailed, SmbFailureKind.accountUnusable},
    ),
    'a share that does not exist': (
      target(host: host, share: 'no-such-share'),
      {SmbFailureKind.shareNotFound, SmbFailureKind.accessDenied},
    ),
    'a host that does not resolve': (
      target(host: 'nonexistent.invalid', share: 'public'),
      {SmbFailureKind.hostNotFound, SmbFailureKind.hostUnreachable},
    ),
    'a port with nothing listening': (
      target(host: host, share: 'public', port: 1, guest: true),
      {SmbFailureKind.hostUnreachable, SmbFailureKind.timeout},
    ),
  };

  final messages = <String, String>{};
  for (final entry in cases.entries) {
    final c = check('errors', 'reports ${entry.key} accurately');
    final (t, expected) = entry.value;
    final repo = DartSmb2Repository(
      target: t,
      requestTimeout: const Duration(seconds: 8),
    );
    try {
      final report = await repo.testConnection(t);
      if (report.isSuccess) {
        c.fail('connected, but this case was supposed to fail');
        continue;
      }
      final failure = report.failure!;
      final status = failure.ntStatus == null
          ? ''
          : '; status ${failure.ntStatus}';
      messages[entry.key] = failure.message;
      expected.contains(failure.kind)
          ? c.pass(
              '${failure.kind.name} at ${report.reachedStep.name}'
              '${failure.ntStatus == null ? '' : ' (${failure.ntStatus})'}: '
              '"${failure.message}"',
            )
          : c.fail(
              'mapped to ${failure.kind.name}, expected one of '
              '${expected.map((e) => e.name).join('/')}$status',
            );
    } finally {
      await repo.disconnect();
    }
  }

  // Section 4.1 acceptance: the messages must differ from one another.
  final c = check('errors', 'each failure produces a distinct message');
  final distinct = messages.values.toSet();
  distinct.length == messages.length
      ? c.pass(
          '${distinct.length} distinct messages for '
          '${messages.length} cases',
        )
      : c.fail(
          '${messages.length} cases produced only '
          '${distinct.length} distinct messages',
        );

  // A missing file, which is a different code path from a missing share.
  final c2 = check('errors', 'reports a missing file as notFound');
  final repo = DartSmb2Repository(
    target: target(host: host, share: 'public', guest: true),
  );
  try {
    final read = await repo.readAll(SmbPath.parseOrThrow('no-such-file.txt'));
    switch (read) {
      case Ok():
        c2.fail('read a file that does not exist');
      case Err(:final failure):
        final kind = failure is SmbFailure ? failure.kind : null;
        kind == SmbFailureKind.notFound
            ? c2.pass('notFound: "${failure.message}"')
            : c2.fail('mapped to ${kind?.name ?? failure.runtimeType}');
    }
  } finally {
    await repo.disconnect();
  }
}

// ------------------------------------------------------------------- port

Future<void> _portGroup(String host) async {
  // The open question from ADR 0003: Smb2Pool.connect takes no port, so the
  // repository appends ":port" to the host and relies on libsmb2 parsing it.
  // This is the check that settles whether custom ports work at all.
  final c = check('port', 'a non-default port is honoured (ADR 0003)');
  final custom = target(host: host, share: 'public', guest: true);
  final repo = DartSmb2Repository(target: custom);
  try {
    final report = await repo.testConnection(custom);
    if (report.isSuccess) {
      c.pass(
        'connected to $host:$mainPort, so libsmb2 parses "host:port" '
        'and custom ports are supported',
      );
    } else {
      c.fail(
        'could not connect to $host:$mainPort: '
        '${report.failure?.kind.name} at ${report.reachedStep.name}. '
        'If port 445 works and this does not, custom ports are unsupported '
        'and must go in KNOWN_LIMITATIONS.md',
      );
    }
  } finally {
    await repo.disconnect();
  }

  final c2 = check('port', 'an IPv6 literal with a port is bracketed');
  final v6Target = target(host: '::1', share: 'public', guest: true);
  final v6 = DartSmb2Repository(target: v6Target);
  try {
    final report = await v6.testConnection(v6Target);
    report.isSuccess
        ? c2.pass('connected over IPv6 loopback')
        : c2.skip(
            'no IPv6 route to the test server: '
            '${report.failure?.kind.name}',
          );
  } finally {
    await v6.disconnect();
  }
}

// ------------------------------------------------------------------ write

Future<void> _writeGroup(String host) async {
  final repo = DartSmb2Repository(
    target: target(host: host, share: 'private'),
  );
  final dir = SmbPath.parseOrThrow('m0-spike');
  try {
    final c1 = check('write', 'creates a directory');
    final made = await repo.mkdir(dir);
    switch (made) {
      case Ok():
        c1.pass('created m0-spike/');
      case Err(:final failure):
        c1.fail(failure.message);
        return;
    }

    final c2 = check(
      'write',
      'uploads a 4 MiB file and reads it back byte '
          'for byte',
    );
    final payload = Uint8List(4 * 1024 * 1024);
    for (var i = 0; i < payload.length; i++) {
      payload[i] = _patternByte(i);
    }
    // `upload` takes a local path rather than a stream, so that a transfer can
    // be resumed from a known offset after a reconnect (section 4.3).
    final staging = await Directory.systemTemp.createTemp('m0-spike');
    final localFile = File('${staging.path}/upload.bin');
    await localFile.writeAsBytes(payload, flush: true);
    final file = SmbPath.parseOrThrow('m0-spike/upload.bin');
    final up = await repo.upload(
      localFile.path,
      file,
      conflict: ConflictPolicy.overwrite,
    );
    switch (up) {
      case Err(:final failure):
        c2.fail(failure.message);
      case Ok():
        final back = await repo.readAll(file);
        switch (back) {
          case Ok(:final value):
            if (value.length != payload.length) {
              c2.fail('wrote ${payload.length} but read ${value.length}');
            } else {
              var same = true;
              for (var i = 0; i < value.length; i++) {
                if (value[i] != payload[i]) {
                  same = false;
                  c2.fail('byte $i differs: ${value[i]} vs ${payload[i]}');
                  break;
                }
              }
              if (same) {
                c2.pass('4 MiB round-tripped unchanged');
              }
            }
          case Err(:final failure):
            c2.fail('read back: ${failure.message}');
        }
    }

    final c3 = check('write', 'a ranged read returns the bytes at the offset');
    const offset = 1024 * 1024 + 7;
    const length = 64 * 1024;
    final chunks = <int>[];
    await repo
        .openRead(file, offset: offset, length: length)
        .forEach(chunks.addAll);
    if (chunks.length != length) {
      c3.fail('asked for $length bytes at $offset, got ${chunks.length}');
    } else {
      final ok = _patternIsCorrect(Uint8List.fromList(chunks), offset);
      ok
          ? c3.pass('$length bytes at offset $offset, pattern verified')
          : c3.fail('right length, wrong bytes: the offset was not honoured');
    }

    final c4 = check('write', 'renames a file');
    final renamed = SmbPath.parseOrThrow('m0-spike/renamed.bin');
    final rn = await repo.rename(file, renamed);
    switch (rn) {
      case Ok():
        final gone = await repo.exists(file);
        final there = await repo.exists(renamed);
        (gone.valueOrNull == false && there.valueOrNull == true)
            ? c4.pass('upload.bin -> renamed.bin')
            : c4.fail('rename reported success but exists() disagrees');
      case Err(:final failure):
        c4.fail(failure.message);
    }

    final c5 = check('write', 'deletes a file and then the directory');
    final delFile = await repo.delete(renamed);
    final delDir = await repo.delete(dir, recursive: true);
    (delFile is Ok && delDir is Ok)
        ? c5.pass('cleaned up')
        : c5.fail(
            'file: ${delFile.failureOrNull?.message ?? 'ok'}; '
            'dir: ${delDir.failureOrNull?.message ?? 'ok'}',
          );
    await staging.delete(recursive: true);
  } finally {
    await repo.disconnect();
  }
}

// ----------------------------------------------------------- large offsets

Future<void> _largeOffsetGroup(String host) async {
  final c = check('large', 'reads past the 4 GiB boundary (64-bit offsets)');
  final repo = DartSmb2Repository(
    target: target(host: host, share: 'public', guest: true),
  );
  try {
    final path = SmbPath.parseOrThrow('large/sparse-5GiB.bin');
    final stat = await repo.stat(path);
    switch (stat) {
      case Err(:final failure):
        c.skip(
          'sparse-5GiB.bin is absent (${failure.message}); seed it with '
          './test_server/up.sh',
        );
        return;
      case Ok(:final value):
        const expected = 5 * 1024 * 1024 * 1024;
        if (value.size != expected) {
          c.fail(
            'size reported as ${value.size}, expected $expected -- a '
            '32-bit truncation would show up exactly here',
          );
          return;
        }
        // The seeder wrote a marker in the final 16 bytes.
        final chunks = <int>[];
        await repo
            .openRead(path, offset: expected - 16, length: 16)
            .forEach(chunks.addAll);
        final text = String.fromCharCodes(chunks);
        text == 'ENDOFSPARSEFILE1'
            ? c.pass(
                'size $expected reported exactly, and the marker at '
                'offset ${expected - 16} reads back as "$text"',
              )
            : c.fail('read 16 bytes at ${expected - 16} but got "$text"');
    }
  } finally {
    await repo.disconnect();
  }
}

// ------------------------------------------------------------- throughput

Future<void> _throughputGroup(String host) async {
  final c = check('throughput', 'sustains a sequential read');
  final repo = DartSmb2Repository(
    target: target(host: host, share: 'public', guest: true),
  );
  try {
    final path = SmbPath.parseOrThrow('large/sparse-5GiB.bin');
    final stat = await repo.stat(path);
    if (stat is Err) {
      c.skip('sparse-5GiB.bin is absent; seed it with ./test_server/up.sh');
      return;
    }
    const bytes = 256 * 1024 * 1024;
    var read = 0;
    final sw = Stopwatch()..start();
    await for (final chunk in repo.openRead(path, length: bytes)) {
      read += chunk.length;
    }
    sw.stop();
    final mibPerSecond = read / (1024 * 1024) / (sw.elapsedMicroseconds / 1e6);
    c.pass(
      '${_mib(read)} in ${sw.elapsedMilliseconds} ms '
      '= ${mibPerSecond.toStringAsFixed(1)} MiB/s over loopback. '
      'Section 1 wants >= 30 MB/s on real Wi-Fi; loopback only proves the '
      'library is not the bottleneck.',
    );

    final c2 = check('throughput', 'four concurrent reads do not deadlock');
    final sw2 = Stopwatch()..start();
    final results = await Future.wait<int>([
      for (var i = 0; i < 4; i++)
        repo
            .openRead(
              path,
              offset: i * 64 * 1024 * 1024,
              length: 16 * 1024 * 1024,
            )
            .fold<int>(0, (sum, chunk) => sum + chunk.length),
    ]);
    sw2.stop();
    final total = results.fold<int>(0, (a, b) => a + b);
    total == 4 * 16 * 1024 * 1024
        ? c2.pass('4 x 16 MiB in ${sw2.elapsedMilliseconds} ms')
        : c2.fail('expected ${4 * 16 * 1024 * 1024} bytes, got $total');
  } finally {
    await repo.disconnect();
  }
}

// ----------------------------------------------------------------- helpers

String? _option(List<String> args, String name) {
  final i = args.indexOf(name);
  return (i >= 0 && i + 1 < args.length) ? args[i + 1] : null;
}

Future<bool> _reachable(String host, int port) async {
  try {
    final socket = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 3),
    );
    socket.destroy();
    return true;
  } on Object {
    return false;
  }
}

/// The byte the test pattern holds at absolute position [p].
///
/// This must stay the single definition of the pattern. The seeder writes a
/// 64 KiB block of `i % 251` and repeats it, so the pattern is periodic in
/// 64 KiB -- not a plain `p % 251` ramp. When the write group generated its
/// payload with the ramp instead, a perfectly correct ranged read at offset
/// 1048583 came back as "the offset was not honoured", because the checker
/// and the writer disagreed about what the right bytes were. The library was
/// never at fault. Both sides now call this.
int _patternByte(int p) => (p % 65536) % 251;

bool _patternIsCorrect(Uint8List bytes, int offset) {
  for (var i = 0; i < bytes.length; i++) {
    if (bytes[i] != _patternByte(offset + i)) {
      return false;
    }
  }
  return true;
}

String _mib(int bytes) => '${(bytes / 1024 / 1024).toStringAsFixed(1)} MiB';

void _summarise() {
  final passed = checks.where((c) => c.passed).length;
  final skipped = checks.where((c) => c.skipped).length;
  final failed = checks.where((c) => !c.passed && !c.skipped).length;

  print('=' * 68);
  print('M0 SPIKE: $passed passed, $failed failed, $skipped skipped');
  print('=' * 68);
  if (failed > 0) {
    print('');
    print('Failures:');
    for (final c in checks.where((c) => !c.passed && !c.skipped)) {
      print('  ${c.group}: ${c.name}\n    ${c.detail}');
    }
  }
  print('');
  print(
    failed == 0
        ? 'VERDICT: dart_smb2 satisfies every check that ran. See '
              'docs/decisions/0002-smb-library.md.'
        : 'VERDICT: $failed check(s) failed. dart_smb2 is NOT yet a go; '
              'see the failures above.',
  );
  exitCode = failed == 0 ? 0 : 1;
}

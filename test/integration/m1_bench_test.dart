// Measures the numbers section 10.6 asks for, against the real Samba server.
//
// Section 10.6 sets one hard target -- a 1,000-item folder listed in under a
// second on a LAN -- and asks for the sort and filter costs besides. Loopback
// is faster than any LAN, so a pass here is necessary but not sufficient;
// what it does prove is that the client is not itself the bottleneck.
//
// This is a `flutter test` rather than a `dart run` script because
// `EntryView` offloads large sorts with `compute()`, which needs the
// `dart:ui` that only the Flutter test host provides.
//
// Run with:
//   flutter test test/integration/m1_bench_test.dart --tags integration
@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/data/listing_cache.dart';
import 'package:samba_go/features/browser/domain/entry_view.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';
import 'package:samba_go/smb/smb_repository.dart';

const _host = '127.0.0.1';
const _port = 1445;
const _share = 'public';
const _bigFolder = 'bigfolder';

/// How many times each measurement is repeated.
const _runs = 5;

void main() {
  late DartSmb2Repository repository;
  const target = SmbTarget(
    host: _host,
    port: _port,
    share: _share,
    useGuest: true,
    // A guest session has no key to sign with -- see ADR 0007.
    security: SmbSecurityOptions(signing: false),
  );

  // Skipped rather than failed when the server is absent, because section
  // 10.2 requires that a plain `flutter test` stay usable without Docker and
  // this file is reached by one. The skip reason still says how to start it,
  // so running the benchmark deliberately and getting nothing is not silent.
  var available = false;
  var unavailable = 'the Samba test matrix is not running';

  setUpAll(() async {
    repository = DartSmb2Repository(target: target);
    final report = await repository.testConnection(target);
    available = report.isSuccess;
    if (!available) {
      unavailable =
          'cannot reach the test server at $_host:$_port -- '
          'start it with ./test_server/up.sh: '
          '${report.failure?.message}';
    }
  });

  tearDownAll(() async {
    if (available) await repository.disconnect();
  });

  test(
    'measures listing, sorting and filtering',
    () async {
      stdout
        ..writeln('\nSambaGo M1 benchmark')
        ..writeln('server: $_host:$_port/$_share (loopback Samba)\n');

      final entries = await _listingBenchmark(repository);
      _equivalenceCheck(entries);
      _sortBenchmark(entries);
      _filterBenchmark(entries);
      await _offloadBenchmark(entries);
      _cacheBenchmark(entries);
    },
    timeout: const Timeout(Duration(minutes: 5)),
    skip: available ? null : unavailable,
  );
}

/// Lists the big folder [_runs] times and reports the spread.
Future<List<SmbEntry>> _listingBenchmark(SmbRepository repository) async {
  final path = SmbPath.parseOrThrow(_bigFolder);
  final samples = <int>[];
  List<SmbEntry>? last;

  for (var i = 0; i < _runs; i++) {
    final watch = Stopwatch()..start();
    final result = await repository.listDirectory(path);
    watch.stop();
    switch (result) {
      case Ok(:final value):
        last = value;
        samples.add(watch.elapsedMicroseconds);
      case Err(:final failure):
        fail('listing $_bigFolder failed: ${failure.message}');
    }
  }

  final count = last!.length;
  stdout.writeln('-- listing $_bigFolder ($count entries) --');
  _report('cold+warm listing', samples);
  // The target is per 1,000 entries, so a larger folder is held to a
  // proportionally larger budget rather than given a free pass.
  final budgetMs = (count / 1000 * 1000).clamp(1000, double.infinity);
  final medianMs = _median(samples) / 1000;
  _check(
    'a $count-entry folder lists in under ${budgetMs.toStringAsFixed(0)} ms',
    medianMs < budgetMs,
    '${medianMs.toStringAsFixed(1)} ms',
  );
  return last;
}

/// Times the sort that section 10.6 wants kept off the frame budget.
void _sortBenchmark(List<SmbEntry> entries) {
  stdout.writeln('\n-- sorting ${entries.length} entries --');
  for (final field in EntrySortField.values) {
    final samples = <int>[];
    for (var i = 0; i < _runs; i++) {
      final watch = Stopwatch()..start();
      EntryView.apply(entries, EntryViewOptions(sortField: field));
      watch.stop();
      samples.add(watch.elapsedMicroseconds);
    }
    _report('sort by ${field.wireName}', samples);
  }

  // The frame budget applies to what actually runs on the UI thread, which
  // is a listing below `offloadThreshold`; anything larger goes to another
  // isolate via `applyAsync`. Holding the 10,000-entry sort to 16.7 ms would
  // be measuring a cost no frame ever pays.
  final onUiThread = entries.take(EntryView.offloadThreshold - 1).toList();
  final samples = <int>[];
  for (var i = 0; i < _runs; i++) {
    final watch = Stopwatch()..start();
    EntryView.apply(onUiThread, const EntryViewOptions());
    watch.stop();
    samples.add(watch.elapsedMicroseconds);
  }
  final medianMs = _median(samples) / 1000;
  _report('sort ${onUiThread.length} (the most done inline)', samples);
  _check(
    'an inline sort stays under one 60 Hz frame (16.7 ms)',
    medianMs < 16.7,
    '${medianMs.toStringAsFixed(2)} ms',
  );
}

/// Checks the fast comparator orders entries exactly as the naive one does.
///
/// [EntryView] precomputes its sort keys for speed. That is only safe if the
/// resulting order is identical to recomputing them per comparison, so this
/// compares the two over a real 10,000-entry folder rather than over the
/// handful of names a unit test can hold.
void _equivalenceCheck(List<SmbEntry> entries) {
  stdout.writeln('\n-- comparator equivalence (${entries.length} entries) --');
  for (final field in EntrySortField.values) {
    for (final direction in SortDirection.values) {
      final options = EntryViewOptions(sortField: field, direction: direction);
      final fast = EntryView.apply(
        entries,
        options,
      ).map((e) => e.name).toList();
      final reference = _referenceSort(
        entries,
        options,
      ).map((e) => e.name).toList();
      _check(
        '${field.wireName}/${direction.name} matches the naive comparator',
        _listsEqual(fast, reference),
        '${fast.length} entries',
      );
    }
  }
}

/// Sorts the naive way: every key recomputed inside the comparator.
List<SmbEntry> _referenceSort(
  List<SmbEntry> entries,
  EntryViewOptions options,
) {
  String fold(String v) => SmbPath.normalizeName(v.trim()).toLowerCase();
  int byName(SmbEntry a, SmbEntry b) {
    final folded = fold(a.name).compareTo(fold(b.name));
    return folded != 0 ? folded : a.name.compareTo(b.name);
  }

  int byType(SmbEntry a, SmbEntry b) {
    final kind = a.mediaKind.index.compareTo(b.mediaKind.index);
    return kind != 0
        ? kind
        : MimeMap.extensionOf(a.name).compareTo(MimeMap.extensionOf(b.name));
  }

  final kept = entries.where((e) => options.showHidden || !e.isHidden).toList()
    ..sort((a, b) {
      if (options.foldersFirst && a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      final sign = options.direction == SortDirection.ascending ? 1 : -1;
      final primary = switch (options.sortField) {
        EntrySortField.name => byName(a, b),
        EntrySortField.modified => a.modified.compareTo(b.modified),
        EntrySortField.size =>
          a.isDirectory && b.isDirectory
              ? byName(a, b)
              : a.size.compareTo(b.size),
        EntrySortField.type => byType(a, b) != 0 ? byType(a, b) : byName(a, b),
      };
      if (primary != 0) return primary * sign;
      return a.name.compareTo(b.name);
    });
  return kept;
}

bool _listsEqual(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Times the filter, which runs on every keystroke.
void _filterBenchmark(List<SmbEntry> entries) {
  stdout.writeln('\n-- filtering ${entries.length} entries --');
  for (final query in ['a', 'file-1', 'file-100', 'nomatch']) {
    final samples = <int>[];
    for (var i = 0; i < _runs; i++) {
      final watch = Stopwatch()..start();
      EntryView.apply(entries, EntryViewOptions(filter: query));
      watch.stop();
      samples.add(watch.elapsedMicroseconds);
    }
    _report("filter '$query'", samples);
  }

  // As with sorting, only a listing below the offload threshold is filtered
  // on the UI thread; a keystroke in a larger folder goes to an isolate.
  final onUiThread = entries.take(EntryView.offloadThreshold - 1).toList();
  final samples = <int>[];
  for (var i = 0; i < _runs; i++) {
    final watch = Stopwatch()..start();
    EntryView.apply(onUiThread, const EntryViewOptions(filter: 'file-1'));
    watch.stop();
    samples.add(watch.elapsedMicroseconds);
  }
  final medianMs = _median(samples) / 1000;
  _report('filter ${onUiThread.length} (the most done inline)', samples);
  _check(
    'an inline filter keeps up with typing (under 16.7 ms a keystroke)',
    medianMs < 16.7,
    '${medianMs.toStringAsFixed(2)} ms',
  );
}

/// Compares the inline path against the isolate path.
///
/// `applyAsync` offloads above `EntryView.offloadThreshold`. That is only
/// worth doing if the isolate hop costs less than the work it moves, and the
/// hop has to copy every entry across. Now that the sort itself is fast, this
/// measures whether the threshold still earns its keep.
Future<void> _offloadBenchmark(List<SmbEntry> entries) async {
  stdout.writeln('\n-- offload cost (${entries.length} entries) --');
  const options = EntryViewOptions();

  final inline = <int>[];
  for (var i = 0; i < _runs; i++) {
    final watch = Stopwatch()..start();
    EntryView.apply(entries, options);
    watch.stop();
    inline.add(watch.elapsedMicroseconds);
  }
  _report('apply (inline)', inline);

  final offloaded = <int>[];
  for (var i = 0; i < _runs; i++) {
    final watch = Stopwatch()..start();
    await EntryView.applyAsync(entries, options);
    watch.stop();
    offloaded.add(watch.elapsedMicroseconds);
  }
  _report('applyAsync (isolate)', offloaded);

  final inlineMs = _median(inline) / 1000;
  final offloadedMs = _median(offloaded) / 1000;
  stdout.writeln(
    '   the isolate hop costs '
    '${(offloadedMs - inlineMs).toStringAsFixed(2)} ms '
    '(${(offloadedMs / inlineMs).toStringAsFixed(1)}x the work it moves)',
  );
}

/// Shows what the cache saves on a revisit, which is why it exists.
void _cacheBenchmark(List<SmbEntry> entries) {
  stdout.writeln('\n-- listing cache --');
  final cache = ListingCache();
  const key = ListingKey(poolKey: 'bench', path: '$_share/$_bigFolder');
  cache.put(key, entries);

  final samples = <int>[];
  for (var i = 0; i < _runs * 20; i++) {
    final watch = Stopwatch()..start();
    cache.get(key);
    watch.stop();
    samples.add(watch.elapsedMicroseconds);
  }
  _report('cache hit', samples);
}

/// Prints the median and range of [samples], in milliseconds.
void _report(String label, List<int> samples) {
  final sorted = [...samples]..sort();
  stdout.writeln(
    '   ${label.padRight(44)} '
    'median ${(_median(samples) / 1000).toStringAsFixed(2)} ms  '
    '(min ${(sorted.first / 1000).toStringAsFixed(2)}, '
    'max ${(sorted.last / 1000).toStringAsFixed(2)})',
  );
}

double _median(List<int> samples) {
  final sorted = [...samples]..sort();
  final middle = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[middle].toDouble()
      : (sorted[middle - 1] + sorted[middle]) / 2;
}

/// Prints a pass/fail line and fails the test if the target was missed.
void _check(String claim, bool ok, String measured) {
  stdout.writeln('   [${ok ? 'PASS' : 'FAIL'}] $claim -- $measured');
  expect(ok, isTrue, reason: '$claim -- measured $measured');
}

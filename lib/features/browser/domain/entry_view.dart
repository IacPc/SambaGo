/// Sorting and filtering for a directory listing.
library;

import 'package:flutter/foundation.dart' show compute;
import 'package:meta/meta.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';

/// What a listing is ordered by.
enum EntrySortField {
  /// Alphabetical by name.
  name,

  /// By last-modified time.
  modified,

  /// By size in bytes.
  size,

  /// By kind, then by name within a kind.
  type;

  /// A stable string for persistence.
  ///
  /// Written out rather than deferring to the built-in `.name`, which this
  /// enum cannot use: one of its own values is called `name` and shadows it.
  String get wireName => switch (this) {
    EntrySortField.name => 'name',
    EntrySortField.modified => 'modified',
    EntrySortField.size => 'size',
    EntrySortField.type => 'type',
  };

  /// The field stored as [wireName], or [name] when unrecognised.
  static EntrySortField fromWire(String value) => values.firstWhere(
    (f) => f.wireName == value,
    orElse: () => EntrySortField.name,
  );
}

/// Which way a sort runs.
enum SortDirection {
  /// A to Z, oldest first, smallest first.
  ascending,

  /// Z to A, newest first, largest first.
  descending;

  /// The opposite direction.
  SortDirection get flipped => this == ascending ? descending : ascending;
}

/// How the browser is displaying a listing.
enum BrowserViewMode {
  /// One row per entry.
  list,

  /// A grid of tiles.
  grid;

  /// The other mode.
  BrowserViewMode get flipped => this == list ? grid : list;
}

/// Everything about how a listing should be presented, with none of the data.
///
/// Separate from the entries so that changing a sort does not invalidate the
/// cached listing, and so the whole view configuration can be persisted or
/// compared as one value.
@immutable
final class EntryViewOptions {
  /// Creates view options.
  const new({
    this.sortField = EntrySortField.name,
    this.direction = SortDirection.ascending,
    this.foldersFirst = true,
    this.showHidden = false,
    this.filter = '',
    this.viewMode = BrowserViewMode.list,
  });

  /// What to order by.
  final EntrySortField sortField;

  /// Which way to order.
  final SortDirection direction;

  /// Whether directories are grouped above files regardless of the sort.
  final bool foldersFirst;

  /// Whether hidden entries are included.
  final bool showHidden;

  /// A name substring the user is filtering by; empty means no filter.
  final String filter;

  /// List or grid.
  final BrowserViewMode viewMode;

  /// A copy with the given fields replaced.
  EntryViewOptions copyWith({
    EntrySortField? sortField,
    SortDirection? direction,
    bool? foldersFirst,
    bool? showHidden,
    String? filter,
    BrowserViewMode? viewMode,
  }) => EntryViewOptions(
    sortField: sortField ?? this.sortField,
    direction: direction ?? this.direction,
    foldersFirst: foldersFirst ?? this.foldersFirst,
    showHidden: showHidden ?? this.showHidden,
    filter: filter ?? this.filter,
    viewMode: viewMode ?? this.viewMode,
  );

  /// Whether this configuration changes what a listing *contains*.
  ///
  /// Reordering is cheap and can be done on any rebuild; filtering out
  /// thousands of entries is not. Call sites use this to decide whether a
  /// recomputation is needed at all.
  bool hasSameContentAs(EntryViewOptions other) =>
      other.showHidden == showHidden && other.filter == filter;

  @override
  bool operator ==(Object other) =>
      other is EntryViewOptions &&
      other.sortField == sortField &&
      other.direction == direction &&
      other.foldersFirst == foldersFirst &&
      other.showHidden == showHidden &&
      other.filter == filter &&
      other.viewMode == viewMode;

  @override
  int get hashCode => Object.hash(
    sortField,
    direction,
    foldersFirst,
    showHidden,
    filter,
    viewMode,
  );
}

/// Applies [EntryViewOptions] to a listing.
abstract final class EntryView {
  /// Above this many entries, the work moves off the UI isolate.
  ///
  /// Section 4.2 requires a 10,000-entry folder to stay smooth and says
  /// parsing and sorting go off the UI isolate "above a threshold". The
  /// threshold exists because moving work to another isolate is not free:
  /// every entry is copied there and the result copied back.
  ///
  /// The figure is derived from measurement, not taste. On the loopback
  /// Samba server (see test/integration/m1_bench_test.dart):
  ///
  ///   * the slowest sort is by type, at roughly 2 microseconds an entry;
  ///   * one 60 Hz frame is 16.7 ms, so about 8,000 entries is the most that
  ///     can be sorted inline without risking a dropped frame;
  ///   * the isolate hop itself costs about 2.5 ms for 10,000 entries --
  ///     more than the 1.8 ms name sort it would move.
  ///
  /// So below this, offloading makes the user wait longer for no smoothness
  /// gained. This was 2,000 while the comparator recomputed its sort keys
  /// per comparison and a name sort of 10,000 entries took 420 ms; once that
  /// was fixed the old threshold offloaded work cheaper than the hop.
  static const offloadThreshold = 8000;

  /// Filters and sorts [entries] synchronously.
  ///
  /// Pure and self-contained so that it can run on either isolate, and so the
  /// tests can check the ordering without any isolate machinery.
  static List<SmbEntry> apply(
    List<SmbEntry> entries,
    EntryViewOptions options,
  ) {
    final filter = _foldForSearch(options.filter);
    // Entries are wrapped so that each derived sort key is computed at most
    // once, instead of once per comparison for both operands. A comparison
    // sort of 10,000 entries makes about 133,000 comparisons, and every one
    // of these keys is expensive: folding a name is a Unicode normalisation
    // plus a case fold, and `mediaKind` re-parses the extension on each
    // read. Measured against the loopback Samba server, this took a name
    // sort from 420 ms to 25 ms and a type sort from 790 ms to 30 ms, beside
    // a 70 ms listing -- the sort, not the network, was the wait.
    //
    // The keys are `late` rather than eager so a sort that does not consult
    // one never pays for it: sorting 10,000 entries by date touches no name
    // at all, and eagerly folding them all cost 21 ms for nothing.
    final kept = <_Keyed>[];
    for (final entry in entries) {
      if (!options.showHidden && entry.isHidden) continue;
      final keyed = _Keyed(entry);
      if (filter.isNotEmpty && !keyed.folded.contains(filter)) continue;
      kept.add(keyed);
    }
    kept.sort((a, b) => _compare(a, b, options));
    return [for (final keyed in kept) keyed.entry];
  }

  /// Filters and sorts [entries], moving to another isolate when it is large.
  static Future<List<SmbEntry>> applyAsync(
    List<SmbEntry> entries,
    EntryViewOptions options,
  ) {
    if (entries.length < offloadThreshold) {
      return Future.syncValue(apply(entries, options));
    }
    return compute(
      _applyOnIsolate,
      _ViewRequest(entries: entries, options: options),
    );
  }

  static int _compare(_Keyed a, _Keyed b, EntryViewOptions options) {
    if (options.foldersFirst && a.entry.isDirectory != b.entry.isDirectory) {
      // Folders-first is deliberately outside the direction flip. Reversing a
      // name sort should not also move every folder to the bottom: the
      // grouping is a layout choice, not part of the ordering the user asked
      // to reverse.
      return a.entry.isDirectory ? -1 : 1;
    }
    final sign = options.direction == SortDirection.ascending ? 1 : -1;
    final primary = switch (options.sortField) {
      EntrySortField.name => _compareNames(a, b),
      EntrySortField.modified => a.entry.modified.compareTo(b.entry.modified),
      // A directory reports size 0, so a size sort would otherwise order
      // folders arbitrarily among themselves.
      EntrySortField.size =>
        a.entry.isDirectory && b.entry.isDirectory
            ? _compareNames(a, b)
            : a.entry.size.compareTo(b.entry.size),
      EntrySortField.type => switch (_compareTypes(a, b)) {
        0 => _compareNames(a, b),
        final byType => byType,
      },
    };
    if (primary != 0) return primary * sign;
    // A total order, so that two entries differing only in case or in Unicode
    // composition keep a stable relative position between rebuilds.
    return a.entry.name.compareTo(b.entry.name);
  }

  static int _compareTypes(_Keyed a, _Keyed b) {
    final byKind = a.kind.index.compareTo(b.kind.index);
    return byKind != 0 ? byKind : a.extension.compareTo(b.extension);
  }

  /// Compares names the way a file manager should.
  ///
  /// Case-insensitively, and tolerant of NFC/NFD, because a macOS server
  /// spells `citta`-with-an-accent in decomposed form and the user does not
  /// think of that as a different letter, let alone one that sorts elsewhere.
  /// The fold itself is precomputed in [apply]; this only compares.
  static int _compareNames(_Keyed a, _Keyed b) {
    final byFolded = a.folded.compareTo(b.folded);
    return byFolded != 0 ? byFolded : a.entry.name.compareTo(b.entry.name);
  }

  /// Normalises a string for comparison and substring search.
  static String _foldForSearch(String value) =>
      SmbPath.normalizeName(value.trim()).toLowerCase();
}

/// An entry beside the keys derived from its name, each computed at most
/// once.
///
/// Every field here is `late final`: the first comparison that needs a key
/// computes it and the rest reuse it, and a sort that never asks for one
/// never computes it. See the note in [EntryView.apply] for the measurements
/// that motivated this.
final class _Keyed {
  new(this.entry);

  /// The entry itself, returned to the caller once sorting is done.
  final SmbEntry entry;

  /// The entry's name, normalised and case-folded for comparison.
  late final String folded = EntryView._foldForSearch(entry.name);

  /// The entry's lower-case extension.
  late final String extension = MimeMap.extensionOf(entry.name);

  /// What kind of content the entry holds.
  ///
  /// `SmbEntry.mediaKind` is a getter that parses the extension on every
  /// read, so a type sort would otherwise pay for it twice a comparison.
  late final MediaKind kind = entry.mediaKind;
}

/// The payload sent to the worker isolate.
///
/// A record would do, but a named class keeps the isolate entry point's
/// signature readable and gives the fields somewhere to be documented.
@immutable
final class _ViewRequest {
  const new({required this.entries, required this.options});

  final List<SmbEntry> entries;
  final EntryViewOptions options;
}

/// Top-level so that it can be sent to an isolate.
List<SmbEntry> _applyOnIsolate(_ViewRequest request) =>
    EntryView.apply(request.entries, request.options);

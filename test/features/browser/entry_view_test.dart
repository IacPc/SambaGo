// Sorting and filtering a listing. Section 4.2 specifies folders-first,
// four sort fields in both directions, a name filter and a hidden-file
// toggle; this is where each of those is pinned down.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/browser/domain/entry_view.dart';
import 'package:samba_go/smb/smb_entry.dart';

SmbEntry file(
  String name, {
  int size = 100,
  String modified = '2026-01-01',
  bool hidden = false,
}) => SmbEntry(
  name: name,
  type: SmbEntryType.file,
  size: size,
  modified: DateTime.parse(modified),
  isHidden: hidden,
);

SmbEntry dir(
  String name, {
  String modified = '2026-01-01',
  bool hidden = false,
}) => SmbEntry(
  name: name,
  type: SmbEntryType.directory,
  size: 0,
  modified: DateTime.parse(modified),
  isHidden: hidden,
);

List<String> names(List<SmbEntry> entries) =>
    entries.map((e) => e.name).toList();

void main() {
  group('folders first', () {
    test('groups directories above files regardless of name', () {
      final sorted = EntryView.apply([
        file('aaa.txt'),
        dir('zzz'),
        file('bbb.txt'),
        dir('mmm'),
      ], const EntryViewOptions());
      expect(names(sorted), ['mmm', 'zzz', 'aaa.txt', 'bbb.txt']);
    });

    test('keeps folders on top when the sort is reversed', () {
      // The grouping is a layout choice, not part of the ordering being
      // reversed: flipping a name sort should not also send every folder to
      // the bottom.
      final sorted = EntryView.apply([
        file('aaa.txt'),
        dir('zzz'),
        file('bbb.txt'),
        dir('mmm'),
      ], const EntryViewOptions(direction: SortDirection.descending));
      expect(names(sorted), ['zzz', 'mmm', 'bbb.txt', 'aaa.txt']);
    });

    test('can be switched off', () {
      final sorted = EntryView.apply([
        file('aaa.txt'),
        dir('zzz'),
        file('bbb.txt'),
        dir('mmm'),
      ], const EntryViewOptions(foldersFirst: false));
      expect(names(sorted), ['aaa.txt', 'bbb.txt', 'mmm', 'zzz']);
    });
  });

  group('sort fields', () {
    test('by name, case-insensitively', () {
      final sorted = EntryView.apply([
        file('Zebra'),
        file('apple'),
        file('Banana'),
      ], const EntryViewOptions());
      expect(names(sorted), ['apple', 'Banana', 'Zebra']);
    });

    test('by name, treating NFD as equal to NFC', () {
      // A macOS server spells this decomposed. The user does not think of
      // that as a different letter, let alone one that sorts after `z`.
      final sorted = EntryView.apply([
        file('zz.txt'),
        file('città.txt'),
        file('aa.txt'),
      ], const EntryViewOptions());
      expect(names(sorted).first, 'aa.txt');
      expect(names(sorted).last, 'zz.txt');
    });

    test('by size, ascending and descending', () {
      final entries = [
        file('big', size: 3000),
        file('small', size: 10),
        file('mid', size: 500),
      ];
      expect(
        names(
          EntryView.apply(
            entries,
            const EntryViewOptions(sortField: EntrySortField.size),
          ),
        ),
        ['small', 'mid', 'big'],
      );
      expect(
        names(
          EntryView.apply(
            entries,
            const EntryViewOptions(
              sortField: EntrySortField.size,
              direction: SortDirection.descending,
            ),
          ),
        ),
        ['big', 'mid', 'small'],
      );
    });

    test('by size, ordering folders among themselves by name', () {
      // Every directory reports size 0, so without a tiebreaker their order
      // would be whatever the server happened to return.
      final sorted = EntryView.apply([
        dir('zed'),
        dir('alpha'),
        file('f', size: 5),
      ], const EntryViewOptions(sortField: EntrySortField.size));
      expect(names(sorted), ['alpha', 'zed', 'f']);
    });

    test('by date modified', () {
      final sorted = EntryView.apply([
        file('older', modified: '2025-06-01'),
        file('newest', modified: '2026-12-01'),
        file('oldest', modified: '2024-01-01'),
      ], const EntryViewOptions(sortField: EntrySortField.modified));
      expect(names(sorted), ['oldest', 'older', 'newest']);
    });

    test('by type, grouping media kinds and then by extension', () {
      final sorted = EntryView.apply([
        file('notes.txt'),
        file('clip.mp4'),
        file('song.mp3'),
        file('photo.jpg'),
        file('subs.srt'),
      ], const EntryViewOptions(sortField: EntrySortField.type));
      // MediaKind declaration order: video, audio, image, subtitle, other.
      expect(names(sorted), [
        'clip.mp4',
        'song.mp3',
        'photo.jpg',
        'subs.srt',
        'notes.txt',
      ]);
    });

    test('is a total order, so equal keys keep a stable position', () {
      // Two files of the same size differing only in case must not swap
      // places between rebuilds; `List.sort` is not stable, so the
      // comparator has to be total.
      final entries = [
        file('B', size: 1),
        file('a', size: 1),
        file('A', size: 1),
      ];
      final first = names(
        EntryView.apply(
          entries,
          const EntryViewOptions(sortField: EntrySortField.size),
        ),
      );
      final second = names(
        EntryView.apply(
          entries.reversed.toList(),
          const EntryViewOptions(sortField: EntrySortField.size),
        ),
      );
      expect(first, second);
    });
  });

  group('hidden entries', () {
    test('are excluded by default', () {
      final sorted = EntryView.apply([
        file('visible.txt'),
        file('.secret', hidden: true),
        dir('.config', hidden: true),
      ], const EntryViewOptions());
      expect(names(sorted), ['visible.txt']);
    });

    test('are included when asked for', () {
      final sorted = EntryView.apply([
        file('visible.txt'),
        file('.secret', hidden: true),
      ], const EntryViewOptions(showHidden: true));
      expect(names(sorted), hasLength(2));
    });
  });

  group('name filter', () {
    final entries = [
      file('Holiday.mp4'),
      file('holiday notes.txt'),
      dir('Holidays'),
      file('work.txt'),
    ];

    test('matches a substring, ignoring case', () {
      final sorted = EntryView.apply(
        entries,
        const EntryViewOptions(filter: 'holiday'),
      );
      expect(names(sorted), hasLength(3));
      expect(names(sorted), isNot(contains('work.txt')));
    });

    test('ignores surrounding whitespace in the query', () {
      final sorted = EntryView.apply(
        entries,
        const EntryViewOptions(filter: '  work '),
      );
      expect(names(sorted), ['work.txt']);
    });

    test('matches across NFC and NFD spellings', () {
      final sorted = EntryView.apply([
        file('città.txt'),
      ], const EntryViewOptions(filter: 'città'));
      expect(sorted, hasLength(1));
    });

    test('an empty filter keeps everything', () {
      final sorted = EntryView.apply(
        entries,
        const EntryViewOptions(filter: '   '),
      );
      expect(sorted, hasLength(entries.length));
    });
  });

  group('applyAsync', () {
    test('matches apply for a small listing', () async {
      final entries = [file('b.txt'), dir('a'), file('c.txt')];
      const options = EntryViewOptions();
      expect(
        names(await EntryView.applyAsync(entries, options)),
        names(EntryView.apply(entries, options)),
      );
    });

    test('matches apply for a listing past the offload threshold', () async {
      // The whole point of the threshold is that the same function runs on
      // the other isolate, so crossing it must not change the result.
      final entries = [
        for (var i = 0; i < EntryView.offloadThreshold + 10; i++)
          file('file-${(i * 7919) % 9973}.txt', size: i),
      ];
      const options = EntryViewOptions(sortField: EntrySortField.size);
      final sync = names(EntryView.apply(entries, options));
      final async = names(await EntryView.applyAsync(entries, options));
      expect(async, sync);
    });
  });

  group('EntryViewOptions', () {
    test('hasSameContentAs ignores ordering but not filtering', () {
      const base = EntryViewOptions();
      expect(
        base.hasSameContentAs(
          base.copyWith(direction: SortDirection.descending),
        ),
        isTrue,
      );
      expect(base.hasSameContentAs(base.copyWith(filter: 'x')), isFalse);
      expect(base.hasSameContentAs(base.copyWith(showHidden: true)), isFalse);
    });

    test('round-trips a sort field through its wire name', () {
      for (final field in EntrySortField.values) {
        expect(EntrySortField.fromWire(field.wireName), field);
      }
      expect(EntrySortField.fromWire('nonsense'), EntrySortField.name);
    });
  });
}

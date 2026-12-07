// Multi-select state. Small, but the edges are where a file manager does
// damage: a selection that outlives the names it refers to can delete the
// wrong thing after a refresh.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/selection_controller.dart';

void main() {
  const here = BrowseLocation(profileId: 's1', share: 'media');
  const elsewhere = BrowseLocation(profileId: 's1', share: 'backup');

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  SelectionController notifier([BrowseLocation at = here]) =>
      container.read(selectionControllerProvider(at).notifier);

  EntrySelection state([BrowseLocation at = here]) =>
      container.read(selectionControllerProvider(at));

  group('entering and leaving', () {
    test('starts inactive and empty', () {
      expect(state().active, isFalse);
      expect(state().isEmpty, isTrue);
    });

    test('begin selects one entry and turns selection on', () {
      notifier().begin('a.txt');

      expect(state().active, isTrue);
      expect(state().names, {'a.txt'});
    });

    test('end leaves selection mode entirely', () {
      notifier()
        ..begin('a.txt')
        ..end();

      expect(state().active, isFalse);
      expect(state().isEmpty, isTrue);
    });

    test('clear empties the selection but stays in it', () {
      // The distinction the `active` flag exists for: unticking the last row
      // must not make the app bar flicker back to the browsing one.
      notifier()
        ..begin('a.txt')
        ..clear();

      expect(state().active, isTrue);
      expect(state().isEmpty, isTrue);
    });
  });

  group('toggling', () {
    test('adds and removes', () {
      notifier()
        ..toggle('a.txt')
        ..toggle('b.txt');
      expect(state().names, {'a.txt', 'b.txt'});

      notifier().toggle('a.txt');
      expect(state().names, {'b.txt'});
    });

    test('enters selection mode on its own', () {
      notifier().toggle('a.txt');

      expect(state().active, isTrue);
    });

    test('counts what is selected', () {
      notifier()
        ..toggle('a.txt')
        ..toggle('b.txt')
        ..toggle('c.txt');

      expect(state().count, 3);
      expect(state().contains('b.txt'), isTrue);
      expect(state().contains('z.txt'), isFalse);
    });
  });

  group('select all', () {
    test('takes every name it is given', () {
      notifier().selectAll(['a', 'b', 'c']);

      expect(state().names, {'a', 'b', 'c'});
      expect(state().active, isTrue);
    });

    test('replaces rather than adds', () {
      notifier()
        ..begin('old')
        ..selectAll(['a', 'b']);

      expect(state().names, {'a', 'b'});
    });
  });

  group('retaining after a mutation', () {
    test('drops names that are gone', () {
      // Deleting three of five selected files: without this the app bar
      // still says "5 selected" and a second delete acts on names that are
      // no longer there.
      notifier()
        ..selectAll(['a', 'b', 'c', 'd', 'e'])
        ..retain(['a', 'b']);

      expect(state().names, {'a', 'b'});
      expect(state().count, 2);
    });

    test('keeps selection mode even when nothing survives', () {
      notifier()
        ..selectAll(['a'])
        ..retain(<String>[]);

      expect(state().isEmpty, isTrue);
      expect(state().active, isTrue);
    });

    test('does nothing when every name survives', () {
      notifier()
        ..selectAll(['a', 'b'])
        ..retain(['a', 'b', 'c']);

      expect(state().names, {'a', 'b'});
    });

    test('is a no-op on an empty selection', () {
      notifier().retain(['a']);

      // Not entering selection mode as a side effect of a refresh.
      expect(state().active, isFalse);
    });
  });

  group('per location', () {
    test('two directories keep separate selections', () {
      // "a.txt" means a different file in each, so carrying a selection
      // between them would be carrying the wrong thing.
      notifier().begin('a.txt');

      expect(state(elsewhere).isEmpty, isTrue);
      expect(state(elsewhere).active, isFalse);
      expect(state().names, {'a.txt'});
    });
  });
}

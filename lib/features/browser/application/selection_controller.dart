/// Multi-select in the browser (section 4.2).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';

part 'selection_controller.g.dart';

/// Which entries are selected, and whether selection is active at all.
///
/// Active is separate from non-empty because the two differ at the edges: a
/// user who has entered selection mode and then unticked everything is still
/// in it, and the app bar must stay the selection app bar rather than
/// flickering back. Leaving is an action, not a side effect of a count.
final class EntrySelection {
  /// Creates a selection.
  const new({required this.active, required this.names});

  /// Nothing selected, and not in selection mode.
  static const empty = EntrySelection(active: false, names: <String>{});

  /// Whether the browser is in selection mode.
  final bool active;

  /// The selected entries' names, within the current directory.
  ///
  /// Names rather than entries: a listing is refetched on refresh and after
  /// every mutation, so holding the objects would mean holding ones that are
  /// no longer in the list. A name survives that, and is unique within a
  /// directory by definition.
  final Set<String> names;

  /// How many are selected.
  int get count => names.length;

  /// Whether [name] is selected.
  bool contains(String name) => names.contains(name);

  /// Whether nothing is selected.
  bool get isEmpty => names.isEmpty;
}

/// Holds the browser's selection for one location.
///
/// Per location, so walking into a folder and back does not carry a
/// selection of names that mean something different there.
@riverpod
class SelectionController extends _$SelectionController {
  @override
  EntrySelection build(BrowseLocation location) => EntrySelection.empty;

  /// Enters selection mode with [name] selected.
  void begin(String name) =>
      state = EntrySelection(active: true, names: {name});

  /// Selects or deselects [name], entering selection mode if needed.
  void toggle(String name) {
    final names = Set<String>.of(state.names);
    if (!names.remove(name)) names.add(name);
    state = EntrySelection(active: true, names: names);
  }

  /// Selects every name in [all].
  void selectAll(Iterable<String> all) =>
      state = EntrySelection(active: true, names: all.toSet());

  /// Deselects everything, staying in selection mode.
  void clear() => state = const EntrySelection(active: true, names: {});

  /// Leaves selection mode.
  void end() => state = EntrySelection.empty;

  /// Drops names that are no longer in [present].
  ///
  /// Called after a mutation. Without it, deleting three of five selected
  /// files leaves the app bar saying "5 selected" and a second delete acting
  /// on names that are gone.
  void retain(Iterable<String> present) {
    if (state.isEmpty) return;
    final kept = state.names.intersection(present.toSet());
    if (kept.length == state.names.length) return;
    state = EntrySelection(active: state.active, names: kept);
  }
}

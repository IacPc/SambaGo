/// The browser's filter, sort and view controls, and its breadcrumb bar.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/browser_providers.dart';
import 'package:samba_go/features/browser/domain/entry_view.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// The filter field and the sort / view menus.
class BrowserToolbar extends ConsumerStatefulWidget {
  /// Creates the toolbar for [location].
  const new({required this.location, super.key});

  /// The directory being browsed, for the refresh action.
  final BrowseLocation location;

  @override
  ConsumerState<BrowserToolbar> createState() => _BrowserToolbarState();
}

class _BrowserToolbarState extends ConsumerState<BrowserToolbar> {
  final _filter = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filter.text = ref.read(entryViewOptionsControllerProvider).filter;
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final options = ref.watch(entryViewOptionsControllerProvider);
    final controller = ref.read(entryViewOptionsControllerProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _filter,
              decoration: InputDecoration(
                hintText: l10n.browserFilterHint,
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: options.filter.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l10n.browserClearFilter,
                        onPressed: () {
                          _filter.clear();
                          controller.setFilter('');
                        },
                        icon: const Icon(Icons.clear),
                      ),
              ),
              autocorrect: false,
              textInputAction: TextInputAction.search,
              onChanged: controller.setFilter,
            ),
          ),
          IconButton(
            tooltip: options.viewMode == BrowserViewMode.list
                ? l10n.browserViewGrid
                : l10n.browserViewList,
            onPressed: controller.toggleViewMode,
            icon: Icon(
              options.viewMode == BrowserViewMode.list
                  ? Icons.grid_view_outlined
                  : Icons.view_list_outlined,
            ),
          ),
          _SortMenu(options: options, controller: controller),
        ],
      ),
    );
  }
}

class _SortMenu extends StatelessWidget {
  const new({required this.options, required this.controller});

  final EntryViewOptions options;
  final EntryViewOptionsController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return PopupMenuButton<void>(
      tooltip: l10n.browserSortBy,
      icon: const Icon(Icons.sort),
      itemBuilder: (context) => [
        for (final field in EntrySortField.values)
          PopupMenuItem<void>(
            onTap: () => controller.sortBy(field),
            child: Row(
              children: [
                // The arrow marks both which field is active and which way it
                // runs, so one glance answers both questions.
                SizedBox(
                  width: 28,
                  child: options.sortField == field
                      ? Icon(
                          options.direction == SortDirection.ascending
                              ? Icons.arrow_upward
                              : Icons.arrow_downward,
                          size: 18,
                        )
                      : null,
                ),
                // The menu is width-constrained and these labels are long --
                // "Date modified" already overflowed a 400dp phone by 12px
                // once the indicator was allowed for, and the Italian
                // strings are longer still.
                Expanded(
                  child: Text(
                    _label(l10n, field),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<void>(
          onTap: () => controller.setFoldersFirst(!options.foldersFirst),
          child: _Check(
            checked: options.foldersFirst,
            label: l10n.browserFoldersFirst,
          ),
        ),
        PopupMenuItem<void>(
          onTap: () => controller.setShowHidden(!options.showHidden),
          child: _Check(
            checked: options.showHidden,
            label: l10n.browserShowHidden,
          ),
        ),
      ],
    );
  }

  static String _label(AppL10n l10n, EntrySortField field) => switch (field) {
    EntrySortField.name => l10n.browserSortName,
    EntrySortField.modified => l10n.browserSortModified,
    EntrySortField.size => l10n.browserSortSize,
    EntrySortField.type => l10n.browserSortType,
  };
}

class _Check extends StatelessWidget {
  const new({required this.checked, required this.label});

  final bool checked;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 28,
        child: checked ? const Icon(Icons.check, size: 18) : null,
      ),
      Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );
}

/// The breadcrumb bar under the app bar.
///
/// Implements [PreferredSizeWidget] so it can be an [AppBar.bottom], which
/// keeps it pinned while the list scrolls under it -- a breadcrumb that
/// scrolls away is of no use halfway down a long folder.
class BrowserBreadcrumbs extends StatelessWidget
    implements PreferredSizeWidget {
  /// Creates the breadcrumb bar for [location].
  const new({required this.location, super.key});

  /// The directory being browsed.
  final BrowseLocation location;

  @override
  Size get preferredSize => const Size.fromHeight(40);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final crumbs = location.ancestry;
    return SizedBox(
      height: 40,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        // Deep paths are wider than the screen, and the interesting end is
        // the current folder, so the bar starts scrolled to it.
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: crumbs.length,
        itemBuilder: (context, index) {
          // Reversed list: index 0 is the last crumb.
          final crumbIndex = crumbs.length - 1 - index;
          final crumb = crumbs[crumbIndex];
          final isLast = crumbIndex == crumbs.length - 1;
          final label = crumb.path.isRoot ? location.share : crumb.path.name;
          return Row(
            children: [
              if (crumbIndex > 0)
                Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: theme.colorScheme.outline,
                ),
              TextButton(
                onPressed: isLast
                    ? null
                    : () => context.go(
                        Routes.browse(
                          crumb.profileId,
                          crumb.share,
                          path: crumb.path,
                        ),
                      ),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: isLast
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.primary,
                  disabledForegroundColor: theme.colorScheme.onSurface,
                ),
                child: Text(label),
              ),
            ],
          );
        },
      ),
    );
  }
}

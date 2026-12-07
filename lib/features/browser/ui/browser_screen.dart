/// The directory browser.
library;

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/browser_providers.dart';
import 'package:samba_go/features/browser/domain/entry_view.dart';
import 'package:samba_go/features/browser/ui/browser_toolbar.dart';
import 'package:samba_go/features/shared/ui/state_views.dart';
import 'package:samba_go/features/transfers_ui/ui/download_entry_action.dart';
import 'package:samba_go/features/transfers_ui/ui/transfer_indicator.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_entry.dart';

/// Browses one directory of one share.
class BrowserScreen extends ConsumerWidget {
  /// Creates the browser for [location].
  const new({required this.location, super.key});

  /// Where the browser is.
  final BrowseLocation location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final listing = ref.watch(visibleListingProvider(location));
    final options = ref.watch(entryViewOptionsControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(location.path.isRoot ? location.share : location.path.name),
        actions: const [TransferIndicator()],
        bottom: BrowserBreadcrumbs(location: location),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            BrowserToolbar(location: location),
            Expanded(
              child: RefreshIndicator(
                // Pull-to-refresh (section 4.2). The cache is bypassed, or
                // the gesture would appear to do nothing while a fresh entry
                // was still inside its TTL.
                onRefresh: () =>
                    ref.read(refreshListingProvider(location).future),
                child: switch (listing) {
                  AsyncLoading() => const ListSkeleton(),
                  AsyncError(:final error) => StatusView(
                    icon: Icons.error_outline,
                    title: l10n.errUnknownTitle,
                    detail: l10n.errUnknownFix,
                    expandable: error.toString(),
                  ),
                  AsyncValue(value: final result?) => switch (result) {
                    Err(:final failure) => FailureView(
                      failure: failure,
                      onRetry: () =>
                          ref.invalidate(directoryListingProvider(location)),
                    ),
                    Ok(:final value) when value.isEmpty => _EmptyListing(
                      filter: options.filter,
                      onClearFilter: () => ref
                          .read(entryViewOptionsControllerProvider.notifier)
                          .setFilter(''),
                    ),
                    Ok(:final value) => _EntryListing(
                      location: location,
                      entries: value,
                      options: options,
                    ),
                  },
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyListing extends StatelessWidget {
  const new({required this.filter, required this.onClearFilter});

  final String filter;
  final VoidCallback onClearFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    // An empty folder and a filter matching nothing look identical in a list
    // and need opposite responses, so they are told apart here.
    if (filter.trim().isNotEmpty) {
      return StatusView(
        icon: Icons.filter_alt_off_outlined,
        title: l10n.browserFilterNoMatch(filter),
        actions: [
          FilledButton.tonalIcon(
            onPressed: onClearFilter,
            icon: const Icon(Icons.clear),
            label: Text(l10n.browserClearFilter),
          ),
        ],
      );
    }
    return StatusView(
      icon: Icons.folder_open_outlined,
      title: l10n.browserEmpty,
    );
  }
}

class _EntryListing extends ConsumerWidget {
  const new({
    required this.location,
    required this.entries,
    required this.options,
  });

  final BrowseLocation location;
  final List<SmbEntry> entries;
  final EntryViewOptions options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom + 24;
    // A key per directory, so that Flutter keeps a scroll offset for each and
    // restores it when the user comes back up -- section 4.2's "keep scroll
    // position when going back". Without it every return lands at the top.
    final key = PageStorageKey<String>(
      '${location.share}/${location.path.libraryPath}',
    );

    if (options.viewMode == BrowserViewMode.grid) {
      return GridView.builder(
        key: key,
        padding: EdgeInsets.fromLTRB(12, 12, 12, bottomInset),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 160,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.85,
        ),
        itemCount: entries.length,
        itemBuilder: (context, index) =>
            _EntryTile(location: location, entry: entries[index], asGrid: true),
      );
    }

    return ListView.builder(
      key: key,
      // `itemExtent` lets the viewport compute scroll offsets arithmetically
      // instead of measuring children, which is what keeps a 10,000-entry
      // folder smooth and makes the scrollbar's position honest.
      itemExtent: 64,
      padding: EdgeInsets.only(bottom: bottomInset),
      itemCount: entries.length,
      itemBuilder: (context, index) =>
          _EntryTile(location: location, entry: entries[index]),
    );
  }
}

class _EntryTile extends ConsumerWidget {
  const new({required this.location, required this.entry, this.asGrid = false});

  final BrowseLocation location;
  final SmbEntry entry;
  final bool asGrid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final theme = Theme.of(context);
    final icon = _iconFor(entry);

    if (asGrid) {
      return InkWell(
        onTap: () => _open(context, l10n),
        onLongPress: entry.isDirectory
            ? null
            : () => unawaited(_download(context, ref, l10n)),
        borderRadius: BorderRadius.circular(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: _colourFor(entry, theme)),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                entry.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      );
    }

    return ListTile(
      leading: Icon(icon, color: _colourFor(entry, theme)),
      title: Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        _subtitle(l10n, locale),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: entry.isDirectory
          ? const Icon(Icons.chevron_right)
          : IconButton(
              onPressed: () => unawaited(_download(context, ref, l10n)),
              icon: const Icon(Icons.download_outlined),
              // Section 8 asks for semantic labels and 48 dp targets; a
              // tooltip supplies the first and IconButton's own minimum size
              // the second.
              tooltip: l10n.browserDownload,
            ),
      onTap: () => _open(context, l10n),
    );
  }

  /// Kind or size, then when it last changed.
  String _subtitle(AppL10n l10n, String locale) {
    final when = Formatters.friendlyDateTime(entry.modified, locale: locale);
    final lead = entry.isDirectory
        ? l10n.browserFolderLabel
        : Formatters.fileSize(entry.size, locale: locale);
    return '$lead · $when';
  }

  Future<void> _download(BuildContext context, WidgetRef ref, AppL10n l10n) =>
      downloadEntry(
        ref: ref,
        // Taken before the first await: the row can be rebuilt out of existence
        // while the notification permission dialog is up.
        messenger: ScaffoldMessenger.of(context),
        l10n: l10n,
        location: location,
        entry: entry,
      );

  void _open(BuildContext context, AppL10n l10n) {
    if (!entry.isDirectory) {
      // Opening a file is M4's job (external player, in-app player, image
      // viewer). Until then a tap on a file does nothing rather than
      // pretending: a dead dialog would be worse than an inert row.
      return;
    }
    switch (location.child(entry.name)) {
      case Ok(:final value):
        unawaited(
          context.push(
            Routes.browse(value.profileId, value.share, path: value.path),
          ),
        );
      case Err():
        // A name the server can list but SMB cannot carry in a path -- M0
        // found Samba 8.3-mangling exactly such a file. Saying so beats a
        // tap that silently fails.
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.browserNameNotOpenable)));
    }
  }

  static IconData _iconFor(SmbEntry entry) {
    if (entry.isDirectory) return Icons.folder;
    return switch (entry.mediaKind) {
      MediaKind.video => Icons.movie_outlined,
      MediaKind.audio => Icons.audiotrack_outlined,
      MediaKind.image => Icons.image_outlined,
      MediaKind.subtitle => Icons.subtitles_outlined,
      MediaKind.other => Icons.insert_drive_file_outlined,
    };
  }

  static Color _colourFor(SmbEntry entry, ThemeData theme) => entry.isDirectory
      ? theme.colorScheme.primary
      : theme.colorScheme.onSurfaceVariant;
}

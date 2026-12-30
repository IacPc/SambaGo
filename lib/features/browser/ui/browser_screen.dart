/// The directory browser.
library;

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/core/mime_map.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/browser_providers.dart';
import 'package:samba_go/features/browser/application/selection_controller.dart';
import 'package:samba_go/features/browser/domain/entry_view.dart';
import 'package:samba_go/features/browser/ui/browser_toolbar.dart';
import 'package:samba_go/features/browser/ui/file_operation_actions.dart';
import 'package:samba_go/features/browser/ui/properties_sheet.dart';
import 'package:samba_go/features/playback/ui/open_entry_action.dart';
import 'package:samba_go/features/servers/application/keyring.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/servers/ui/password_prompt.dart';
import 'package:samba_go/features/shared/ui/state_views.dart';
import 'package:samba_go/features/thumbnails/domain/thumbnail_request.dart';
import 'package:samba_go/features/thumbnails/ui/thumbnail_image.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/features/transfers_ui/application/pending_shared_files.dart';
import 'package:samba_go/features/transfers_ui/application/start_upload.dart';
import 'package:samba_go/features/transfers_ui/ui/download_entry_action.dart';
import 'package:samba_go/features/transfers_ui/ui/transfer_indicator.dart';
import 'package:samba_go/features/transfers_ui/ui/upload_action.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';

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
    final selection = ref.watch(selectionControllerProvider(location));
    final shown = switch (listing) {
      AsyncValue(value: Ok(:final value)) => value,
      _ => const <SmbEntry>[],
    };

    // Back leaves selection mode before it leaves the folder, which is what
    // a user expects and what Android's predictive back needs told
    // explicitly: `PopScope`, never `WillPopScope` (section 4.2).
    return PopScope(
      canPop: !selection.active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selection.active) {
          ref.read(selectionControllerProvider(location).notifier).end();
        }
      },
      child: Scaffold(
        appBar: selection.active
            ? _SelectionAppBar(
                location: location,
                selection: selection,
                shown: shown,
              )
            : AppBar(
                title: Text(
                  location.path.isRoot ? location.share : location.path.name,
                ),
                actions: [
                  const TransferIndicator(),
                  _FolderActions(location: location, entries: shown),
                ],
                bottom: BrowserBreadcrumbs(location: location),
              ),
        floatingActionButton: selection.active
            ? null
            : FloatingActionButton(
                onPressed: () => unawaited(
                  uploadToFolder(
                    ref: ref,
                    messenger: ScaffoldMessenger.of(context),
                    l10n: l10n,
                    location: location,
                  ),
                ),
                tooltip: l10n.uploadHere,
                child: const Icon(Icons.upload_file_outlined),
              ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _SharedFilesBanner(location: location),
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
                        extraActions: [
                          // No keyring and the server wants a password: ask
                          // for it rather than only saying "access denied".
                          if (isCredentialFailure(failure) &&
                              (ref
                                      .watch(
                                        needsPasswordProvider(
                                          location.profileId,
                                        ),
                                      )
                                      .value ??
                                  false))
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.key_outlined),
                              label: Text(l10n.passwordPromptAction),
                              onPressed: () async {
                                final profile = ref
                                    .read(
                                      serverProfileProvider(location.profileId),
                                    )
                                    .value;
                                final entered = await askForPassword(
                                  context,
                                  ref,
                                  profileId: location.profileId,
                                  serverName: profile?.effectiveName ?? '',
                                );
                                if (entered) {
                                  ref
                                    ..invalidate(
                                      needsPasswordProvider(location.profileId),
                                    )
                                    ..invalidate(
                                      directoryListingProvider(location),
                                    );
                                }
                              },
                            ),
                        ],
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
      ),
    );
  }
}

/// The app bar while entries are selected.
///
/// A different bar rather than extra buttons on the usual one: the actions
/// apply to the selection, and leaving the breadcrumbs and the sort menu in
/// place would invite a navigation that silently discards it.
class _SelectionAppBar extends ConsumerWidget implements PreferredSizeWidget {
  const new({
    required this.location,
    required this.selection,
    required this.shown,
  });

  final BrowseLocation location;
  final EntrySelection selection;
  final List<SmbEntry> shown;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final controller = ref.read(selectionControllerProvider(location).notifier);
    final chosen = shown.where((e) => selection.contains(e.name)).toList();

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: l10n.browserCancelSelection,
        onPressed: controller.end,
      ),
      title: Text(l10n.browserSelectionTitle(selection.count)),
      actions: [
        IconButton(
          icon: const Icon(Icons.select_all),
          tooltip: l10n.browserSelectAll,
          onPressed: () => controller.selectAll(shown.map((e) => e.name)),
        ),
        IconButton(
          icon: const Icon(Icons.download_outlined),
          tooltip: l10n.browserDownload,
          // Disabled rather than hidden, so the bar does not reflow as the
          // selection changes.
          onPressed: chosen.any((e) => !e.isDirectory)
              ? () => unawaited(_downloadSelected(context, ref, l10n, chosen))
              : null,
        ),
        IconButton.filledTonal(
          icon: const Icon(Icons.delete_outline),
          tooltip: l10n.browserDelete,
          onPressed: chosen.isEmpty
              ? null
              : () => unawaited(
                  deleteAction(
                    context: context,
                    ref: ref,
                    location: location,
                    entries: chosen,
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _downloadSelected(
    BuildContext context,
    WidgetRef ref,
    AppL10n l10n,
    List<SmbEntry> chosen,
  ) async {
    // Everything this needs from the widget is taken now. Ending the selection
    // unmounts this bar, after which `ref` and `context` must not be touched.
    final messenger = ScaffoldMessenger.of(context);
    final coordinator = await ref.read(transfersCoordinatorProvider.future);
    if (!context.mounted) return;
    ref.read(selectionControllerProvider(location).notifier).end();
    for (final entry in chosen.where((e) => !e.isDirectory)) {
      await downloadEntry(
        coordinator: coordinator,
        messenger: messenger,
        l10n: l10n,
        location: location,
        entry: entry,
      );
    }
  }
}

/// The overflow menu for the folder itself: new folder, select, upload.
class _FolderActions extends ConsumerWidget {
  const new({required this.location, required this.entries});

  final BrowseLocation location;
  final List<SmbEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    return PopupMenuButton<_FolderAction>(
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => unawaited(_run(context, ref, l10n, action)),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _FolderAction.newFolder,
          child: Text(l10n.browserNewFolder),
        ),
        PopupMenuItem(
          value: _FolderAction.select,
          enabled: entries.isNotEmpty,
          child: Text(l10n.browserSelect),
        ),
        PopupMenuItem(
          value: _FolderAction.upload,
          child: Text(l10n.uploadPick),
        ),
      ],
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    AppL10n l10n,
    _FolderAction action,
  ) async {
    switch (action) {
      case _FolderAction.newFolder:
        await createFolderAction(
          context: context,
          ref: ref,
          location: location,
        );
      case _FolderAction.select:
        // Entering with nothing selected, so the user picks from the list
        // rather than having the first row chosen for them.
        ref.read(selectionControllerProvider(location).notifier).clear();
      case _FolderAction.upload:
        await uploadToFolder(
          ref: ref,
          messenger: ScaffoldMessenger.of(context),
          l10n: l10n,
          location: location,
        );
    }
  }
}

enum _FolderAction { newFolder, select, upload }

/// Offers to put files shared from another app into this folder.
///
/// A banner rather than a dialog on arrival: when the share launched the app,
/// the user has not chosen a server yet, so a dialog would have nothing to
/// offer. This follows them until they reach a folder they want.
class _SharedFilesBanner extends ConsumerWidget {
  const new({required this.location});

  final BrowseLocation location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingSharedFilesProvider);
    if (pending.isEmpty) return const SizedBox.shrink();

    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return MaterialBanner(
      backgroundColor: theme.colorScheme.secondaryContainer,
      content: Text(l10n.uploadSharedQueued(pending.length)),
      leading: const Icon(Icons.ios_share),
      actions: [
        TextButton(
          onPressed: () =>
              ref.read(pendingSharedFilesProvider.notifier).clear(),
          child: Text(l10n.actionCancel),
        ),
        TextButton(
          onPressed: () => unawaited(_upload(context, ref, l10n, pending)),
          child: Text(l10n.uploadHere),
        ),
      ],
    );
  }

  Future<void> _upload(
    BuildContext context,
    WidgetRef ref,
    AppL10n l10n,
    List<PickedFile> files,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    // Cleared first: queueing is what consumes them, and leaving the banner
    // up during a slow start invites a second tap that queues them twice.
    ref.read(pendingSharedFilesProvider.notifier).clear();
    await uploadShared(
      ref: ref,
      messenger: messenger,
      l10n: l10n,
      location: location,
      files: files,
    );
  }
}

/// The per-row menu: download, rename, delete, properties.
///
/// A menu rather than a row of buttons. Section 4.2 asks for four actions per
/// entry and a 64 dp row at a large text scale has space for one, so the rest
/// would either shrink below the 48 dp target section 8 requires or push the
/// name out of the row.
class _EntryMenu extends ConsumerWidget {
  const new({required this.location, required this.entry});

  final BrowseLocation location;
  final SmbEntry entry;

  /// Whether this is something a player streams rather than something an app
  /// opens from a file.
  bool get _isPlayable => switch (MimeMap.kindOf(entry.name)) {
    MediaKind.video || MediaKind.audio => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    return PopupMenuButton<_EntryAction>(
      icon: const Icon(Icons.more_vert),
      tooltip: l10n.browserProperties,
      onSelected: (action) => unawaited(_run(context, ref, l10n, action)),
      itemBuilder: (context) => [
        if (!entry.isDirectory) ...[
          PopupMenuItem(
            value: _EntryAction.open,
            child: Text(_isPlayable ? l10n.playbackOpen : l10n.playbackView),
          ),
          // Section 4.4.2: the chooser is a *separate* action. Wrapping the
          // default one in it would bypass the user's own default player.
          if (_isPlayable)
            PopupMenuItem(
              value: _EntryAction.openWith,
              child: Text(l10n.playbackOpenWith),
            ),
        ],
        PopupMenuItem(
          value: _EntryAction.download,
          // A folder download needs a recursive walk, which is not built.
          // Disabled and present beats absent: the row then has the same
          // menu wherever the user opens it.
          enabled: !entry.isDirectory,
          child: Text(l10n.browserDownload),
        ),
        PopupMenuItem(
          value: _EntryAction.rename,
          child: Text(l10n.browserRename),
        ),
        PopupMenuItem(
          value: _EntryAction.delete,
          child: Text(l10n.browserDelete),
        ),
        PopupMenuItem(
          value: _EntryAction.properties,
          child: Text(l10n.browserProperties),
        ),
      ],
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    AppL10n l10n,
    _EntryAction action,
  ) async {
    switch (action) {
      case _EntryAction.open:
      case _EntryAction.openWith:
        await openEntry(
          context: context,
          ref: ref,
          location: location,
          entry: entry,
          withChooser: action == _EntryAction.openWith,
        );
      case _EntryAction.download:
        final messenger = ScaffoldMessenger.of(context);
        await downloadEntry(
          coordinator: await ref.read(transfersCoordinatorProvider.future),
          messenger: messenger,
          l10n: l10n,
          location: location,
          entry: entry,
        );
      case _EntryAction.rename:
        await renameAction(
          context: context,
          ref: ref,
          location: location,
          entry: entry,
        );
      case _EntryAction.delete:
        await deleteAction(
          context: context,
          ref: ref,
          location: location,
          entries: [entry],
        );
      case _EntryAction.properties:
        final profile = await ref.read(
          serverProfileProvider(location.profileId).future,
        );
        if (!context.mounted) return;
        await showPropertiesSheet(
          context,
          location: location,
          entry: entry,
          // The saved name, not the host: a user who called it "NAS" should
          // see that rather than an address they no longer recognise.
          serverName: profile?.displayName ?? location.share,
        );
    }
  }
}

enum _EntryAction { open, openWith, download, rename, delete, properties }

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

    final selection = ref.watch(selectionControllerProvider(location));
    final selected = selection.contains(entry.name);
    final controller = ref.read(selectionControllerProvider(location).notifier);

    if (asGrid) {
      return InkWell(
        onTap: selection.active
            ? () => controller.toggle(entry.name)
            : () => _open(context, ref, l10n),
        // Long-press enters selection, as it does in every file manager and
        // in the system gallery. It used to start a download, which is now
        // the trailing button's job and the selection bar's.
        onLongPress: () => controller.begin(entry.name),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: selected
              ? BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                )
              : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected)
                Icon(
                  Icons.check_circle,
                  size: 40,
                  color: theme.colorScheme.primary,
                )
              else
                _leading(ref, icon, theme, size: 40),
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
        ),
      );
    }

    return ListTile(
      selected: selected,
      leading: selection.active
          ? Checkbox(
              value: selected,
              onChanged: (_) => controller.toggle(entry.name),
            )
          : _leading(ref, icon, theme, size: 24),
      title: Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        _subtitle(l10n, locale),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: selection.active
          ? null
          : _EntryMenu(location: location, entry: entry),
      onTap: selection.active
          ? () => controller.toggle(entry.name)
          : () => _open(context, ref, l10n),
      onLongPress: () => controller.begin(entry.name),
    );
  }

  /// The leading visual: a thumbnail when there can be one, else the icon.
  ///
  /// Section 4.2 asks for thumbnails on images. Everything else -- folders,
  /// videos, documents -- keeps its icon, and so does an image until its
  /// thumbnail arrives, which is why the icon is passed in as the
  /// placeholder rather than a spinner. Sixty spinners in a grid is noise.
  Widget _leading(
    WidgetRef ref,
    IconData icon,
    ThemeData theme, {
    required double size,
  }) {
    final glyph = Icon(icon, size: size, color: _colourFor(entry, theme));
    if (entry.isDirectory || MimeMap.kindOf(entry.name) != MediaKind.image) {
      return glyph;
    }
    // `valueOrNull`: the session resolves a frame or two after the listing,
    // and showing the icon until then is exactly the placeholder behaviour
    // wanted anyway.
    final access = ref.watch(folderAccessProvider(location)).value;
    if (access == null) return glyph;

    final child = location.path.child(entry.name);
    if (child case Err()) return glyph;

    return ThumbnailImage(
      request: ThumbnailRequest(
        poolKey: access.poolKey,
        path: (child as Ok<SmbPath>).value,
        size: entry.size,
        modified: entry.modified,
      ),
      session: access.session,
      placeholder: glyph,
      size: size,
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

  void _open(BuildContext context, WidgetRef ref, AppL10n l10n) {
    if (!entry.isDirectory) {
      // Section 4.4: a video or audio file streams to the user's player, an
      // image opens the built-in viewer, and anything else is fetched to the
      // cache and handed to whichever app opens its type.
      unawaited(
        openEntry(context: context, ref: ref, location: location, entry: entry),
      );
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

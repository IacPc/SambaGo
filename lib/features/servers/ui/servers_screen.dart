/// The saved-server list: the app's home screen.
library;

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/features/permissions/ui/local_network_prompt.dart';
import 'package:samba_go/features/playback/ui/clear_cache_action.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/shared/ui/state_views.dart';
import 'package:samba_go/features/transfers_ui/ui/transfer_indicator.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Lists the user's saved servers, and lets them be added, edited, reordered
/// and deleted.
class ServersScreen extends ConsumerWidget {
  /// Creates the servers screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final servers = ref.watch(serverListProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.serversTitle),
        // Section 4.3's compact indicator. On the home screen too, because
        // this is where a user comes back to and the queue may be running in
        // the foreground service with nothing else on screen to say so.
        actions: const [TransferIndicator(), ClearCacheMenuItem()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.newServer),
        icon: const Icon(Icons.add),
        label: Text(l10n.actionAdd),
      ),
      body: SafeArea(
        // Only the sides and the top: the list runs under the navigation bar
        // and the FAB sits above it, which is what edge-to-edge is for. The
        // bottom inset is added to the list's own padding instead, so the
        // last row can be scrolled clear of the bar.
        bottom: false,
        child: switch (servers) {
          AsyncLoading() => const ListSkeleton(),
          AsyncError(:final error) => StatusView(
            icon: Icons.error_outline,
            title: l10n.serversLoadFailed,
            detail: error.toString(),
            actions: [
              FilledButton.tonalIcon(
                onPressed: () => ref.invalidate(serverListProvider),
                icon: const Icon(Icons.refresh),
                label: Text(l10n.actionRetry),
              ),
            ],
          ),
          AsyncValue(:final value?) when value.isEmpty => StatusView(
            icon: Icons.dns_outlined,
            title: l10n.serversEmpty,
            detail: l10n.serversEmptyAction,
            actions: [
              FilledButton.icon(
                onPressed: () => context.push(Routes.newServer),
                icon: const Icon(Icons.add),
                label: Text(l10n.serversAdd),
              ),
            ],
          ),
          AsyncValue(:final value?) => _ServerList(servers: value),
        },
      ),
    );
  }
}

class _ServerList extends ConsumerWidget {
  const new({required this.servers});

  final List<ServerProfile> servers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ReorderableListView.builder(
      // Section 4.2's edge-to-edge requirement: the list scrolls under the
      // navigation bar, so its own padding has to carry the inset or the last
      // row is permanently half-hidden behind it. 88 clears the FAB too.
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 88,
      ),
      itemCount: servers.length,
      // `onReorderItem` rather than the deprecated `onReorder`: it reports
      // the destination index with the dragged row already accounted for, so
      // the off-by-one that `onReorder` requires every caller to correct by
      // hand when dragging downwards simply does not arise.
      onReorderItem: (oldIndex, newIndex) {
        final ids = servers.map((s) => s.id).toList();
        final moved = ids.removeAt(oldIndex);
        ids.insert(newIndex, moved);
        unawaited(ref.read(serverRepositoryProvider).reorder(ids));
      },
      itemBuilder: (context, index) {
        final server = servers[index];
        return _ServerTile(
          key: ValueKey(server.id),
          server: server,
          index: index,
        );
      },
    );
  }
}

class _ServerTile extends ConsumerWidget {
  const new({required this.server, required this.index, super.key});

  final ServerProfile server;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.secondaryContainer,
        foregroundColor: theme.colorScheme.onSecondaryContainer,
        child: const Icon(Icons.dns_outlined),
      ),
      title: Text(server.effectiveName),
      subtitle: Text(_subtitle(l10n)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l10n.actionEdit,
            onPressed: () => context.push(Routes.editServer(server.id)),
            icon: const Icon(Icons.edit_outlined),
          ),
          // The drag handle is explicit rather than relying on long-press:
          // long-press-to-drag is invisible to a screen-reader user and to
          // anyone who has not been told about it.
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(
                Icons.drag_handle,
                color: theme.colorScheme.outline,
                semanticLabel: l10n.serversTitle,
              ),
            ),
          ),
        ],
      ),
      onTap: () => unawaited(_open(context, ref)),
      onLongPress: () => _confirmDelete(context, ref, l10n),
    );
  }

  /// Opens the server, asking for local-network access first if it is needed.
  ///
  /// Section 6.4 wants the rationale "before the first connection", and this
  /// is that moment: a tap on a saved server is the first thing that reaches
  /// the LAN. On every build before Android 17, and on every other platform,
  /// `ensureLocalNetworkAccess` returns true without showing anything.
  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final allowed = await ensureLocalNetworkAccess(context: context, ref: ref);
    if (!allowed || !context.mounted) return;
    await context.push(Routes.shares(server.id));
  }

  /// Host, port when it is not the default, and who we connect as.
  String _subtitle(AppL10n l10n) {
    final address = server.port == 445
        ? server.host
        : '${server.host}:${server.port}';
    final who = server.useGuest
        ? l10n.serverGuestBadge
        : (server.username ?? '');
    return who.isEmpty ? address : '$address · $who';
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    AppL10n l10n,
  ) async {
    final name = server.effectiveName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.serverDeleteTitle(name)),
        content: Text(l10n.serverDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.actionDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    // Sessions first. A session opened under this profile's credentials must
    // not outlive it: it holds an authenticated socket, and the profile is
    // about to stop existing.
    await ref
        .read(smbSessionManagerProvider)
        .closeServer(host: server.host, port: server.port);
    await ref.read(serverRepositoryProvider).delete(server.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.serverDeleted(name))));
  }
}

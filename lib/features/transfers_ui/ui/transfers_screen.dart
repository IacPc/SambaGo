/// The transfer queue, with its per-item and batch actions.
library;

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/shared/ui/state_views.dart';
import 'package:samba_go/features/transfers/application/transfer_notification_text.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers_ui/ui/conflict_dialog.dart';
import 'package:samba_go/features/transfers_ui/ui/transfer_tile.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Shows every transfer and lets the user steer them.
class TransfersScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  ConsumerState<TransfersScreen> createState() => _TransfersScreenState();
}

class _TransfersScreenState extends ConsumerState<TransfersScreen> {
  @override
  void initState() {
    super.initState();
    // The queue may be in the foreground service, which only emits on change.
    // Without asking, a screen opened during a quiet moment -- everything
    // paused, say -- would show stale rates until the next byte moved.
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final coordinator = await ref.read(transfersCoordinatorProvider.future);
    await coordinator.controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final transfers = ref.watch(transferListProvider);
    final snapshot = ref.watch(queueSnapshotProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.transfersTitle),
        actions: [
          if (!snapshot.isEmpty)
            _BatchMenu(snapshot: snapshot, l10n: l10n, onAct: _act),
        ],
      ),
      body: SafeArea(
        top: false,
        child: switch (transfers) {
          AsyncLoading() => const ListSkeleton(),
          AsyncError(:final error) => StatusView(
            icon: Icons.error_outline,
            title: l10n.transfersLoadFailed,
            expandable: error.toString(),
          ),
          AsyncValue(value: final items?) when items.isEmpty => StatusView(
            icon: Icons.download_outlined,
            title: l10n.transfersEmpty,
            detail: l10n.transfersEmptyDetail,
          ),
          AsyncValue(value: final items?) => _TransferList(
            items: items,
            snapshot: snapshot,
            onAct: _act,
            onResolveConflict: _resolveConflict,
          ),
        },
      ),
    );
  }

  /// Asks about [item]'s collision and applies the answer.
  ///
  /// "Apply to all" covers every other upload currently waiting on the same
  /// question -- [pending] -- and not uploads that have not run yet: those
  /// have not collided, and may never.
  void _resolveConflict(TransferItem item, List<TransferItem> pending) =>
      unawaited(_askAndApply(item, pending));

  Future<void> _askAndApply(
    TransferItem item,
    List<TransferItem> pending,
  ) async {
    final l10n = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final choice = await askAboutConflict(
      context,
      fileName: item.fileName,
      pending: pending.length,
    );
    // Dismissed. The item stays failed and still asking, which is better
    // than choosing for them.
    if (choice == null) return;

    final targets = choice.applyToAll ? pending : [item];
    await _act((c) async {
      for (final target in targets) {
        await c.controller.resolveConflict(target.id, choice.policy);
      }
    });

    if (choice.applyToAll && targets.length > 1) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.conflictAppliedToAll(targets.length))),
      );
    }
  }

  /// Runs [action] against whichever controller owns the queue.
  Future<void> _act(
    Future<void> Function(TransfersCoordinator coordinator) action,
  ) async {
    final text = transferNotificationTextFrom(AppL10n.of(context));
    final coordinator = await ref.read(transfersCoordinatorProvider.future);
    await action(coordinator);
    // Resume, Retry and "Keep both" write a row; something has to be running
    // for it to be picked up (QD-15).
    await coordinator.startIfWorkWaiting(text);
  }
}

class _TransferList extends StatelessWidget {
  const new({
    required this.items,
    required this.snapshot,
    required this.onAct,
    required this.onResolveConflict,
  });

  final List<TransferItem> items;
  final QueueSnapshot snapshot;

  /// Asks about one item's collision, and applies the answer.
  final void Function(TransferItem item, List<TransferItem> pending)
  onResolveConflict;
  final Future<void> Function(
    Future<void> Function(TransfersCoordinator coordinator),
  )
  onAct;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    // Unfinished first, each group newest last so a queue reads top to bottom
    // in the order it will run.
    final active = items.where((i) => !i.state.isTerminal).toList();
    final finished = items.where((i) => i.state.isTerminal).toList();
    final live = {for (final r in snapshot.running) r.item.id: r};
    // Every upload waiting on the same question, so "apply to all" knows how
    // many it would cover and the dialog can say so before the user commits.
    final pending = items.where((i) => i.needsConflictChoice).toList();

    return ListView(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 24,
      ),
      children: [
        if (active.isNotEmpty) ...[
          _SectionHeader(label: l10n.transfersSectionActive),
          for (final item in active)
            TransferTile(
              item: item,
              live: live[item.id],
              onPause: () => onAct((c) => c.controller.pause(item.id)),
              onResume: () => onAct((c) => c.controller.resume(item.id)),
              onCancel: () => onAct((c) => c.controller.cancel(item.id)),
              onResolveConflict: () => onResolveConflict(item, pending),
            ),
        ],
        if (finished.isNotEmpty) ...[
          _SectionHeader(label: l10n.transfersSectionFinished),
          for (final item in finished)
            TransferTile(
              item: item,
              onPause: () {},
              onResume: () {},
              onCancel: () {},
            ),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const new({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _BatchMenu extends StatelessWidget {
  const new({required this.snapshot, required this.l10n, required this.onAct});

  final QueueSnapshot snapshot;
  final AppL10n l10n;
  final Future<void> Function(
    Future<void> Function(TransfersCoordinator coordinator),
  )
  onAct;

  @override
  Widget build(BuildContext context) {
    final canPause =
        snapshot.running.isNotEmpty ||
        snapshot.queued > 0 ||
        snapshot.waitingForNetwork > 0;
    final canResume = snapshot.paused > 0 || snapshot.failed > 0;

    return PopupMenuButton<void>(
      tooltip: l10n.actionDetails,
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: canPause,
          onTap: () => onAct((c) => c.controller.pauseAll()),
          child: Text(l10n.transferPauseAll),
        ),
        PopupMenuItem(
          enabled: canResume,
          onTap: () => onAct((c) => c.controller.resumeAll()),
          child: Text(l10n.transferResumeAll),
        ),
        PopupMenuItem(
          enabled: snapshot.activeCount > 0,
          // Cancelling everything discards partly downloaded files, so it
          // asks first. The single-item cancel does not: one row is a small,
          // obvious, undoable-by-re-downloading act, and a confirmation on
          // every tap would be the kind users learn to dismiss.
          onTap: () => unawaited(_confirmCancelAll(context)),
          child: Text(l10n.transferCancelAll),
        ),
        PopupMenuItem(
          onTap: () => unawaited(_clearFinished(context)),
          child: Text(l10n.transferClearFinished),
        ),
      ],
    );
  }

  Future<void> _confirmCancelAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.transferCancelAllTitle),
        content: Text(l10n.transferCancelAllBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionClose),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.transferCancelAll),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await onAct((c) => c.controller.cancelAll());
    }
  }

  Future<void> _clearFinished(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var removed = 0;
    await onAct((c) async {
      removed = await c.runtime.repository.clearFinished();
    });
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.transferClearedFinished(removed))),
    );
  }
}

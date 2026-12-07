/// One row of the transfer queue.
library;

import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/features/transfers/application/transfer_queue.dart';
import 'package:samba_go/features/transfers/domain/transfer_item.dart';
import 'package:samba_go/features/transfers/domain/transfer_progress.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// A transfer, with its progress and the actions its state allows.
class TransferTile extends StatelessWidget {
  /// Creates a row for [item].
  const new({
    required this.item,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
    this.onResolveConflict,
    this.live,
    super.key,
  });

  /// The stored item.
  final TransferItem item;

  /// The worker's own view of it, which is ahead of the database between
  /// flushes, or `null` when it is not running.
  final RunningTransfer? live;

  /// Pauses the transfer.
  final VoidCallback onPause;

  /// Resumes or retries it.
  final VoidCallback onResume;

  /// Cancels it.
  final VoidCallback onCancel;

  /// Asks the user what to do about a destination that already exists.
  ///
  /// Null for a row that is not waiting on that question, which is every row
  /// but an upload that failed with `alreadyExists`.
  final VoidCallback? onResolveConflict;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    // Live progress wins: the row would otherwise step in 4 MiB jumps, which
    // is how often the worker flushes to the database.
    final shown = live?.item ?? item;
    final rate = live?.rate;

    return ListTile(
      leading: _StateIcon(state: item.state),
      title: Text(item.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
      isThreeLine: true,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          _ProgressBar(item: shown, isActive: item.state.isActive),
          const SizedBox(height: 4),
          Text(
            _detail(l10n, locale, shown, rate),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      trailing: _Actions(
        state: item.state,
        onPause: onPause,
        onResume: onResume,
        onCancel: onCancel,
        // A conflict is not retryable: retrying with the same policy fails
        // the same way. The row offers the question instead.
        onResolveConflict: item.needsConflictChoice ? onResolveConflict : null,
        l10n: l10n,
      ),
    );
  }

  /// The one line under the bar: where it is, how fast, and how long left.
  String _detail(
    AppL10n l10n,
    String locale,
    TransferItem shown,
    TransferRate? rate,
  ) {
    final parts = <String>[_label(l10n)];

    final total = shown.totalBytes;
    if (total != null) {
      parts.add(
        l10n.transferProgressOf(
          Formatters.fileSize(shown.bytesDone, locale: locale),
          Formatters.fileSize(total, locale: locale),
        ),
      );
    } else if (shown.bytesDone > 0) {
      parts.add(Formatters.fileSize(shown.bytesDone, locale: locale));
    }

    // Speed and ETA only while bytes are actually moving. A paused transfer
    // that went on claiming "2.4 MiB/s, 3:21 left" would be lying.
    if (item.state.isActive && rate != null && rate.hasRate) {
      parts.add(
        l10n.bytesPerSecond(
          Formatters.fileSize(rate.bytesPerSecond.round(), locale: locale),
        ),
      );
      final eta = rate.eta;
      if (eta != null) {
        parts.add(l10n.transferEta(Formatters.shortDuration(eta)));
      }
    }

    return parts.join(' · ');
  }

  /// The state, or the reason it failed, which is more useful than "Failed".
  String _label(AppL10n l10n) {
    final failure = item.failure;
    if (item.state == TransferState.failed && failure != null) {
      return FailureMessages.of(l10n, failure).title;
    }
    return switch (item.state) {
      TransferState.queued => l10n.transferStateQueued,
      TransferState.running => l10n.transferStateRunning,
      TransferState.paused => l10n.transferStatePaused,
      TransferState.waitingForNetwork => l10n.transferStateWaitingForNetwork,
      TransferState.failed => l10n.transferStateFailed,
      TransferState.completed => l10n.transferStateCompleted,
      TransferState.cancelled => l10n.transferStateCancelled,
    };
  }
}

class _ProgressBar extends StatelessWidget {
  const new({required this.item, required this.isActive});

  final TransferItem item;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    if (item.state == TransferState.completed) {
      return const SizedBox.shrink();
    }
    // An indeterminate bar only while something is actually happening and the
    // size is unknown. A stopped transfer with an animating bar reads as
    // running.
    final value = item.fraction;
    // No `semanticsLabel`: the bar repeats what the line below it says, and
    // labelling it would have TalkBack read the same progress twice.
    return LinearProgressIndicator(value: isActive ? value : (value ?? 0));
  }
}

class _StateIcon extends StatelessWidget {
  const new({required this.state});

  final TransferState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, colour) = switch (state) {
      TransferState.queued => (Icons.schedule, theme.colorScheme.outline),
      TransferState.running => (Icons.download, theme.colorScheme.primary),
      TransferState.paused => (
        Icons.pause_circle_outline,
        theme.colorScheme.outline,
      ),
      TransferState.waitingForNetwork => (
        Icons.wifi_off,
        theme.colorScheme.outline,
      ),
      TransferState.failed => (Icons.error_outline, theme.colorScheme.error),
      TransferState.completed => (
        Icons.check_circle_outline,
        theme.colorScheme.primary,
      ),
      TransferState.cancelled => (
        Icons.remove_circle_outline,
        theme.colorScheme.outline,
      ),
    };
    return Icon(icon, color: colour);
  }
}

class _Actions extends StatelessWidget {
  const new({
    required this.state,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
    required this.l10n,
    this.onResolveConflict,
  });

  final TransferState state;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;
  final VoidCallback? onResolveConflict;
  final AppL10n l10n;

  @override
  Widget build(BuildContext context) {
    if (state.isTerminal) return const SizedBox.shrink();

    final resolve = onResolveConflict;
    if (resolve != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: resolve,
            child: Text(l10n.conflictResolveAction),
          ),
          IconButton(
            onPressed: onCancel,
            icon: const Icon(Icons.close),
            tooltip: l10n.transferCancel,
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.isResumable)
          IconButton(
            onPressed: onResume,
            icon: const Icon(Icons.play_arrow),
            // Section 8 asks for semantic labels; an icon button with a
            // tooltip gets one from it, and the tooltip is also what a
            // sighted user needs on an unlabelled control.
            tooltip: state == TransferState.failed
                ? l10n.transferRetry
                : l10n.transferResume,
          )
        else
          IconButton(
            onPressed: onPause,
            icon: const Icon(Icons.pause),
            tooltip: l10n.transferPause,
          ),
        IconButton(
          onPressed: onCancel,
          icon: const Icon(Icons.close),
          tooltip: l10n.transferCancel,
        ),
      ],
    );
  }
}

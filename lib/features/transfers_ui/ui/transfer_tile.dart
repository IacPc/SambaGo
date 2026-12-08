/// One row of the transfer queue.
library;

import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/status_colors.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/features/shared/ui/status_badge.dart';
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
    //
    // The colour follows the design's split rather than the theme's single
    // progress colour: Mar teal is "progress bars, active transfer", and Fogo
    // orange is "queued or paused transfers". A stalled bar in the running
    // colour would say the wrong thing in the one glance a list gets.
    final status = StatusColors.of(context);
    return LinearProgressIndicator(
      value: isActive ? value : (value ?? 0),
      color: isActive ? status.running.fill : status.queued.fill,
    );
  }
}

/// Which status colour each transfer state takes, as a [StatusBadge].
///
/// A filled disc rather than a tinted glyph for the reason [StatusBadge]
/// gives, and it reads better in a list besides: a column of same-sized
/// glyphs in seven tints asks the eye to compare hues, while a disc of colour
/// is legible in peripheral vision, which is how a queue is actually scanned.
class _StateIcon extends StatelessWidget {
  const new({required this.state});

  final TransferState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    final (icon, colour) = switch (state) {
      // "Queued or paused transfers" covers both of these by name.
      TransferState.queued => (Icons.schedule, status.queued),
      TransferState.paused => (Icons.pause_rounded, status.queued),
      TransferState.running => (Icons.download_rounded, status.running),
      // Not a failure: nothing is wrong and nothing is lost, the transfer is
      // waiting for a network that will come back. Ouro yellow, "warnings".
      TransferState.waitingForNetwork => (
        Icons.wifi_off_rounded,
        status.warning,
      ),
      TransferState.failed => (Icons.error_outline_rounded, status.failed),
      TransferState.completed => (Icons.check_rounded, status.complete),
      // The design names no colour for a cancelled transfer, and inventing
      // one would give it a meaning the palette does not claim. It stays the
      // theme's neutral: the user stopped this on purpose, and it is the one
      // state that needs no attention drawn to it.
      TransferState.cancelled => (
        Icons.remove_rounded,
        StatusColor(
          fill: scheme.surfaceContainerHighest,
          onFill: scheme.onSurfaceVariant,
        ),
      ),
    };

    return StatusBadge(status: colour, icon: icon);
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

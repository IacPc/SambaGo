/// The compact transfer indicator that lives in an app bar.
library;

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// A ring of overall progress with a count, or nothing when the queue is idle.
///
/// Section 4.3 asks for "a compact progress indicator in the app bar". It is
/// absent rather than empty when there is nothing to report: a permanent icon
/// showing zero transfers is noise on every screen in the app.
class TransferIndicator extends ConsumerWidget {
  /// Creates the indicator.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final snapshot = ref.watch(queueSnapshotProvider);
    if (snapshot.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final count = snapshot.activeCount;

    return IconButton(
      onPressed: () => unawaited(context.push(Routes.transfers)),
      tooltip: l10n.transfersTitle,
      icon: Semantics(
        // The ring and the number together say one thing, and TalkBack would
        // otherwise read the badge as a bare digit next to an icon.
        label: '${l10n.transfersTitle}, ${l10n.transfersActive(count)}',
        excludeSemantics: true,
        child: SizedBox(
          width: 28,
          height: 28,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                // Indeterminate while the total size is still unknown, which
                // it is until the first stat comes back.
                value: snapshot.isBusy ? snapshot.fraction : 1,
                strokeWidth: 2.5,
                color: snapshot.failed > 0
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
              if (count > 0)
                Text(
                  '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

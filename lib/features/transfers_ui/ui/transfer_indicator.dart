/// The compact transfer indicator that lives in an app bar.
library;

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/app/status_colors.dart';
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
    final status = StatusColors.of(context);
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
                // Alarme red when something failed, Mar teal otherwise --
                // "progress bars, active transfer".
                //
                // Not Folha green when the queue has finished, tempting as
                // "transfer complete" is: a 2.5 px stroke is a non-text
                // component, which WCAG holds to 3:1, and green measures
                // 2.62:1 on the light window. It clears that easily as a
                // *fill* behind an icon, which is what the completed row in
                // the queue uses it for. A hairline ring is the one place
                // this palette's green does not work.
                color: snapshot.failed > 0
                    ? status.failed.fill
                    : status.running.fill,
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

/// The "Test connection" button and its verdict.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/palette.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/app/status_colors.dart';
import 'package:samba_go/features/servers/application/connection_test.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/servers/ui/guest_warning.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Runs a connection test for [profile] and shows how far it got.
///
/// Section 4.1 requires the failing *step* to be reported -- DNS, TCP, dialect
/// negotiation, authentication, tree connect -- because the remedy differs
/// completely between them, and because "could not connect" sends a user to
/// check their password when the name never resolved.
class ConnectionTestTile extends ConsumerWidget {
  /// Creates the tile for [profile], testing with [password] when the user
  /// has typed one.
  const new({required this.profile, this.password, super.key});

  /// The profile as the form currently describes it.
  final ServerProfile profile;

  /// The password typed into the form, or `null` to use the stored one.
  final String? password;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(connectionTestProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: state is ConnectionTestRunning || !profile.isConnectable
              ? null
              : () => _run(context, ref),
          icon: state is ConnectionTestRunning
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.network_check),
          label: Text(
            state is ConnectionTestRunning
                ? l10n.testRunning
                : l10n.testConnection,
          ),
        ),
        if (state case ConnectionTestFinished(:final report)) ...[
          const SizedBox(height: 12),
          _Verdict(report: report),
        ],
      ],
    );
  }

  Future<void> _run(BuildContext context, WidgetRef ref) async {
    // Section 5 requires a one-time warning before a guest connection, and
    // the test is a real connection, so it is one of the places that has to
    // ask. Declining means not testing, rather than testing anyway.
    if (profile.useGuest && !await confirmGuestConnection(context, ref)) {
      return;
    }
    var effective = password;
    if (effective == null && !profile.useGuest) {
      // The form never holds the stored password, so an untouched field has
      // to be resolved here or testing an unmodified profile would always
      // fail to authenticate.
      effective = await ref
          .read(serverRepositoryProvider)
          .passwordFor(profile.id);
    }
    await ref
        .read(connectionTestProvider.notifier)
        .run(profile, password: effective);
  }
}

class _Verdict extends StatelessWidget {
  const new({required this.report});

  final ConnectionReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failure = report.failure;

    if (failure == null) {
      final summary = l10n.testSucceededDetail(
        // A null dialect means the server agreed to something the library did
        // not name, not that nothing was negotiated.
        report.negotiatedDialect ?? '?',
        report.elapsed.inMilliseconds,
      );
      final traits = [
        if (report.signed) l10n.testSigned else l10n.testUnsigned,
        if (report.encrypted) l10n.testEncrypted,
      ].join(', ');
      return _Panel(
        // "Connected, transfer complete" -- Folha green, and this is the only
        // screen in the app where "connected" is the thing being said. 6.27:1
        // with Surdo black on it.
        //
        // Safe as a saturated fill here specifically because a successful
        // report passes no `technicalDetail`, so the 0.75-alpha monospace ink
        // below never renders on it. The failure panel keeps Material's
        // `errorContainer`, which is a tint rather than a fill, for exactly
        // that reason.
        background: StatusColors.of(context).complete.fill,
        foreground: StatusColors.of(context).complete.onFill,
        icon: Icons.check_circle_outline,
        title: l10n.testSucceeded,
        detail: '$summary · $traits',
      );
    }

    final message = FailureMessages.of(l10n, failure);
    return _Panel(
      background: scheme.errorContainer,
      foreground: scheme.onErrorContainer,
      icon: Icons.error_outline,
      title: message.title,
      detail: [
        l10n.testFailedAt(FailureMessages.stepLabel(l10n, report.reachedStep)),
        if (message.hasRemedy) message.remedy,
      ].join('\n'),
      technicalDetail: message.technicalDetail,
    );
  }
}

class _Panel extends StatelessWidget {
  const new({
    required this.background,
    required this.foreground,
    required this.icon,
    required this.title,
    required this.detail,
    this.technicalDetail,
  });

  final Color background;
  final Color foreground;
  final IconData icon;
  final String title;
  final String detail;
  final String? technicalDetail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(Palette.cardRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foreground),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: foreground,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(color: foreground),
                ),
                if (technicalDetail case final text?) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: foreground.withValues(alpha: 0.75),
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

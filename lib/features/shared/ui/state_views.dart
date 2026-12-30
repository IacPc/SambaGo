/// The loading, empty and error states every screen needs.
library;

import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// A centred message with an icon, an optional detail line and actions.
///
/// Section 8 requires loading, empty, error and offline states on every
/// screen. They share this shape so that the four states of one screen look
/// like each other, and so a new screen gets all four by using it.
class StatusView extends StatelessWidget {
  /// Creates a status view.
  const new({
    required this.icon,
    required this.title,
    this.detail,
    this.actions = const [],
    this.expandable,
    super.key,
  });

  /// The icon above the title.
  final IconData icon;

  /// The headline.
  final String title;

  /// An explanatory line under the title.
  final String? detail;

  /// Buttons under the text, such as "Retry".
  final List<Widget> actions;

  /// Text hidden behind a "Details" expander, for technical detail.
  final String? expandable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppL10n.of(context);
    return Center(
      child: SingleChildScrollView(
        // Scrollable because at 200% text scale (section 8) this content is
        // taller than a phone in landscape, and a clipped error message with
        // its retry button off-screen is a dead end.
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 48, color: theme.colorScheme.outline),
              const SizedBox(height: 16),
              Text(
                title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (detail case final text? when text.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: actions,
                ),
              ],
              if (expandable case final text? when text.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                ExpansionTile(
                  title: Text(
                    l10n.errorDetailsTitle,
                    style: theme.textTheme.bodySmall,
                  ),
                  tilePadding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SelectableText(
                        text,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A [StatusView] built from a [Failure].
class FailureView extends StatelessWidget {
  /// Creates a failure view for [failure], with [onRetry] when retrying makes
  /// sense.
  const new({
    required this.failure,
    this.onRetry,
    this.extraActions = const [],
    super.key,
  });

  /// Further buttons for this screen's own remedy, after Retry.
  final List<Widget> extraActions;

  /// What went wrong.
  final Failure failure;

  /// Called when the user asks to try again.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final message = FailureMessages.of(l10n, failure);
    return StatusView(
      icon: Icons.error_outline,
      title: message.title,
      detail: message.hasRemedy ? message.remedy : null,
      expandable: message.technicalDetail,
      actions: [
        // Offered on the failure's own judgement rather than on whether a
        // callback was supplied: a wrong password is not fixed by retrying
        // the same request, and a button that cannot work teaches the user to
        // distrust the ones that can.
        if (onRetry != null && failure.isRetryable)
          FilledButton.tonalIcon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(l10n.actionRetry),
          ),
        ...extraActions,
      ],
    );
  }
}

/// The loading state: a centred progress indicator with a label.
class LoadingView extends StatelessWidget {
  /// Creates a loading view.
  const new({this.label, super.key});

  /// Replaces the default "Loading…" label.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            label ?? l10n.stateLoading,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

/// A list of shimmering placeholder rows, for a listing that is still loading.
///
/// Preferred over a spinner where the shape of what is coming is known:
/// section 8 asks for a skeleton, and a skeleton tells the user a list is
/// arriving rather than that something unspecified is happening.
class ListSkeleton extends StatelessWidget {
  /// Creates a skeleton of [rows] rows.
  const new({this.rows = 8, super.key});

  /// How many placeholder rows to draw.
  final int rows;

  @override
  Widget build(BuildContext context) {
    final colour = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ListView.builder(
      // Not interactive, and a screen reader should announce the real list
      // when it arrives rather than a row of meaningless placeholders.
      physics: const NeverScrollableScrollPhysics(),
      itemCount: rows,
      itemBuilder: (context, index) => ExcludeSemantics(
        child: ListTile(
          leading: _Block(colour: colour, width: 40, height: 40, radius: 20),
          title: _Block(colour: colour, width: 160, height: 14),
          subtitle: _Block(colour: colour, width: 96, height: 12),
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const new({
    required this.colour,
    required this.width,
    required this.height,
    this.radius = 4,
  });

  final Color colour;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: colour,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

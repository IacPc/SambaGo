/// The sheet that lists servers found on the LAN.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/discovery/application/discovery_controller.dart';
import 'package:samba_go/features/discovery/domain/discovered_server.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Shows discovered servers and returns the one the user picked.
///
/// Section 4.1: "Manual entry always works; discovery never auto-connects."
/// Both are structural here. The sheet *returns* a [DiscoveredServer] and the
/// caller fills in a form with it -- nothing connects -- and every state,
/// including the failure ones, carries a way to type an address instead.
class DiscoverySheet extends ConsumerStatefulWidget {
  /// Creates the sheet.
  const new({super.key});

  /// Opens the sheet and returns the chosen server, or null.
  static Future<DiscoveredServer?> show(BuildContext context) =>
      showModalBottomSheet<DiscoveredServer>(
        context: context,
        showDragHandle: true,
        // Enough height that the list does not start as one visible row with
        // the rest below the fold, which reads as "only one was found".
        constraints: const BoxConstraints(maxHeight: 520),
        builder: (context) => const DiscoverySheet(),
      );

  @override
  ConsumerState<DiscoverySheet> createState() => _DiscoverySheetState();
}

class _DiscoverySheetState extends ConsumerState<DiscoverySheet> {
  @override
  void initState() {
    super.initState();
    // After the first frame: `start` writes to a provider, and doing that
    // during a build is an error in Riverpod.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(discoveryControllerProvider.notifier).start();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(discoveryControllerProvider);
    final controller = ref.read(discoveryControllerProvider.notifier);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.discoveryTitle,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  if (state.isSearching)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                // The promise, where the user can read it before tapping.
                l10n.discoveryNeverConnects,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Flexible(
              child: switch (state.phase) {
                DiscoveryPhase.unavailable => _Empty(
                  icon: Icons.wifi_off,
                  title: l10n.discoveryUnavailable,
                  detail: l10n.discoveryUnavailableDetail,
                ),
                DiscoveryPhase.foundNothing => _Empty(
                  icon: Icons.search_off,
                  title: l10n.discoveryNothingFound,
                  // Honest about why: plenty of NAS boxes simply do not
                  // advertise, and "none found" without that reads as the app
                  // being broken.
                  detail: l10n.discoveryNothingFoundDetail,
                  onRetry: controller.start,
                  retryLabel: l10n.discoveryAgain,
                ),
                DiscoveryPhase.idle || DiscoveryPhase.searching => _Empty(
                  icon: Icons.wifi_find,
                  title: l10n.discoverySearching,
                  detail: '',
                ),
                DiscoveryPhase.found => ListView.builder(
                  shrinkWrap: true,
                  itemCount: state.servers.length,
                  itemBuilder: (context, index) {
                    final server = state.servers[index];
                    return ListTile(
                      leading: const Icon(Icons.dns_outlined),
                      title: Text(server.name),
                      subtitle: Text(
                        server.isCustomPort
                            ? '${server.host} · '
                                  '${l10n.discoveryCustomPort(server.port)}'
                            : server.host,
                      ),
                      onTap: () => Navigator.of(context).pop(server),
                    );
                  },
                ),
              },
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.discoveryAddManually),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A state with nothing to list.
class _Empty extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.detail,
    this.onRetry,
    this.retryLabel,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final retry = onRetry;
    // Scrollable, and `mainAxisSize.min`: an icon, a title, two lines of
    // explanation and a button do not fit in a short sheet -- which a widget
    // test found as an 18-pixel overflow, and which section 8's 200% text
    // scaling turns into a great deal more than 18. Centred while it fits,
    // scrolled when it does not.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (retry != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh),
              label: Text(retryLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

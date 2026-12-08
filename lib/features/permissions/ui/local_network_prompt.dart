/// Section 6.4's rationale, and the dead end it avoids.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/permissions/application/local_network_controller.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/platform/local_network.g.dart';

/// Makes sure the app may reach the LAN, asking if it has not yet.
///
/// Section 6.4 asks for three things, and this is all three:
///
///  - a **rationale screen before the first connection**, so the system
///    dialog does not arrive without explanation. Android shows that dialog
///    once; a user who refuses it because they did not know what it was for
///    has to be sent to Settings afterwards, which is a much worse journey;
///  - a **dedicated "local network permission denied" error**, rather than
///    the connection failure the user would otherwise see, which looks
///    identical to the server being switched off;
///  - a **re-request path**, which is the "Allow access" button when Android
///    will still ask, and Settings when it will not.
///
/// Returns true when the caller may proceed.
Future<bool> ensureLocalNetworkAccess({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  final controller = ref.read(localNetworkControllerProvider.notifier);
  await controller.refresh();
  var access = ref.read(localNetworkControllerProvider).value;
  access ??= await ref.read(localNetworkGateProvider).status();

  if (LocalNetworkController.allows(access)) return true;
  if (!context.mounted) return false;

  // Only when Android will still show its dialog. After a permanent denial a
  // rationale is a lie: tapping "Continue" would do nothing at all.
  if (access == LocalNetworkAccess.denied) {
    final agreed = await _showRationale(context);
    if (agreed != true || !context.mounted) return false;

    access = await controller.ask();
    if (LocalNetworkController.allows(access)) return true;

    // The usual outcome: the system dialog is now on screen and the platform
    // could not wait for it. `refresh` on resume is what sees the grant, so
    // this attempt stops here and the next one succeeds. Saying nothing is
    // right -- an error over the top of the system dialog would be noise.
    if (access == LocalNetworkAccess.denied) return false;
  }

  if (!context.mounted) return false;
  await _showDenied(context, ref, permanent: true);
  return false;
}

/// Why the app is about to ask. Returns true when the user agreed.
Future<bool?> _showRationale(BuildContext context) {
  final l10n = AppL10n.of(context);
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.wifi_tethering),
      title: Text(l10n.localNetworkTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.localNetworkRationale),
          const SizedBox(height: 12),
          // The sentence that answers the question a cautious user actually
          // has when an app asks to see their network.
          Text(
            l10n.localNetworkRationaleNote,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.localNetworkNotNow),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.localNetworkContinue),
        ),
      ],
    ),
  );
}

/// The dedicated error, with the only route out of it.
Future<void> _showDenied(
  BuildContext context,
  WidgetRef ref, {
  required bool permanent,
}) {
  final l10n = AppL10n.of(context);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.wifi_off),
      title: Text(l10n.localNetworkDeniedTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.localNetworkDeniedBody),
          if (permanent) ...[
            const SizedBox(height: 12),
            Text(l10n.localNetworkPermanentBody),
            const SizedBox(height: 12),
            // Written out as well as offered as a button: `openSettings` can
            // fail on a cut-down build, and a user who is told only "Open
            // Settings" and then lands nowhere has no way forward.
            Text(
              l10n.localNetworkSettingsPath,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        FilledButton(
          onPressed: () async {
            final notifier = ref.read(localNetworkControllerProvider.notifier);
            Navigator.of(context).pop();
            if (permanent) {
              await notifier.openSettings();
            } else {
              await notifier.ask();
            }
          },
          child: Text(
            permanent
                ? l10n.localNetworkOpenSettings
                : l10n.localNetworkDeniedRetry,
          ),
        ),
      ],
    ),
  );
}

/// Section 8's settings screen.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/features/settings/application/settings_controller.dart';
import 'package:samba_go/features/settings/domain/app_settings.dart';
import 'package:samba_go/features/settings/ui/about_tile.dart';
import 'package:samba_go/features/settings/ui/diagnostics_tile.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Everything section 8 lists under "Settings".
///
/// One screen rather than a tree. Eleven settings in six groups is small
/// enough to scroll, and a sub-screen per group would mean six taps to find
/// the one a bug report asks the user to change.
class SettingsScreen extends ConsumerWidget {
  /// Creates the screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final settings = ref.watch(settingsControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
        actions: [
          IconButton(
            onPressed: settings.hasValue
                ? () => unawaited(_confirmReset(context, ref, l10n))
                : null,
            icon: const Icon(Icons.restart_alt),
            tooltip: l10n.settingsReset,
          ),
        ],
      ),
      body: switch (settings) {
        AsyncData(:final value) => _Body(settings: value),
        AsyncError() => Center(child: Text(l10n.errorGeneric)),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Future<void> _confirmReset(
    BuildContext context,
    WidgetRef ref,
    AppL10n l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.settingsResetConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.settingsReset),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    await ref.read(settingsControllerProvider.notifier).reset();
    messenger.showSnackBar(SnackBar(content: Text(l10n.settingsResetDone)));
  }
}

class _Body extends ConsumerWidget {
  const new({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final controller = ref.read(settingsControllerProvider.notifier);

    String size(int bytes) => Formatters.fileSize(bytes, locale: locale);

    return ListView(
      // The bottom inset, because the list runs under the navigation bar.
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 24,
      ),
      children: [
        _Group(title: l10n.settingsPlayback),
        // A `RadioGroup` ancestor, not `groupValue` on each tile: Flutter
        // deprecated the per-tile group API after 3.32, and the ancestor is
        // also what gives the pair a single accessibility group for a screen
        // reader rather than two unrelated radios.
        RadioGroup<DefaultOpenAction>(
          groupValue: settings.defaultOpenAction,
          onChanged: (value) => unawaited(_setOpen(controller, value)),
          child: Column(
            children: [
              RadioListTile<DefaultOpenAction>(
                value: DefaultOpenAction.externalPlayer,
                title: Text(l10n.settingsOpenExternal),
                subtitle: Text(l10n.settingsOpenExternalDetail),
              ),
              RadioListTile<DefaultOpenAction>(
                value: DefaultOpenAction.inApp,
                title: Text(l10n.settingsOpenInApp),
                subtitle: Text(l10n.settingsOpenInAppDetail),
              ),
            ],
          ),
        ),

        _Group(title: l10n.settingsBrowsing),
        SwitchListTile(
          value: settings.showHiddenFiles,
          onChanged: (value) => unawaited(controller.setShowHiddenFiles(value)),
          title: Text(l10n.settingsShowHidden),
          subtitle: Text(l10n.settingsShowHiddenDetail),
        ),
        ListTile(
          title: Text(l10n.settingsThumbnails),
          subtitle: Text(switch (settings.thumbnails) {
            ThumbnailPolicy.off => l10n.settingsThumbnailsOff,
            ThumbnailPolicy.unmeteredOnly => l10n.settingsThumbnailsUnmetered,
            ThumbnailPolicy.always => l10n.settingsThumbnailsAlways,
          }),
          trailing: DropdownButton<ThumbnailPolicy>(
            value: settings.thumbnails,
            onChanged: (value) => unawaited(
              value == null
                  ? Future<void>.value()
                  : controller.setThumbnails(value),
            ),
            items: [
              for (final policy in ThumbnailPolicy.values)
                DropdownMenuItem(
                  value: policy,
                  child: Text(switch (policy) {
                    ThumbnailPolicy.off => l10n.settingsThumbnailsOff,
                    ThumbnailPolicy.unmeteredOnly =>
                      l10n.settingsThumbnailsUnmetered,
                    ThumbnailPolicy.always => l10n.settingsThumbnailsAlways,
                  }),
                ),
            ],
          ),
        ),
        if (settings.thumbnails == ThumbnailPolicy.always)
          // Section 8 wants thumbnails off on metered networks by default.
          // Overriding that is allowed; doing it unwarned is not.
          _Note(text: l10n.settingsThumbnailsMeteredWarning),

        _Group(title: l10n.settingsStorage),
        ListTile(
          title: Text(l10n.settingsCacheSize),
          subtitle: Text(size(settings.cacheSizeBytes)),
          trailing: DropdownButton<int>(
            value: settings.cacheSizeBytes,
            onChanged: (value) => unawaited(
              value == null
                  ? Future<void>.value()
                  : controller.setCacheSizeBytes(value),
            ),
            items: [
              for (final bytes in AppSettings.cacheSizeChoices)
                DropdownMenuItem(value: bytes, child: Text(size(bytes))),
            ],
          ),
        ),

        _Group(title: l10n.settingsTransfers),
        ListTile(
          title: Text(l10n.settingsConcurrency),
          subtitle: Text(
            '${settings.transferConcurrency} · '
            '${l10n.settingsApplyOnNextTransfer}',
          ),
          trailing: DropdownButton<int>(
            value: settings.transferConcurrency,
            onChanged: (value) => unawaited(
              value == null
                  ? Future<void>.value()
                  : controller.setTransferConcurrency(value),
            ),
            items: [
              for (final n in AppSettings.concurrencyChoices)
                DropdownMenuItem(value: n, child: Text('$n')),
            ],
          ),
        ),
        _Note(text: l10n.settingsConcurrencyDetail),

        _Group(title: l10n.settingsSmb),
        SwitchListTile(
          value: settings.signingRequired,
          onChanged: (value) => unawaited(controller.setSigningRequired(value)),
          title: Text(l10n.settingsSigning),
          subtitle: Text(l10n.settingsSigningDetail),
        ),
        SwitchListTile(
          value: settings.encryptionPreferred,
          onChanged: (value) =>
              unawaited(controller.setEncryptionPreferred(value)),
          title: Text(l10n.settingsEncryption),
          subtitle: Text(l10n.settingsEncryptionDetail),
        ),

        _Group(title: l10n.settingsDiagnostics),
        SwitchListTile(
          value: settings.verboseLogging,
          onChanged: (value) => unawaited(controller.setVerboseLogging(value)),
          title: Text(l10n.settingsVerboseLogging),
          subtitle: Text(l10n.settingsVerboseLoggingDetail),
        ),
        const DiagnosticsTile(),

        _Group(title: l10n.settingsAbout),
        const AboutTiles(),
      ],
    );
  }

  Future<void> _setOpen(
    SettingsController controller,
    DefaultOpenAction? value,
  ) => value == null
      ? Future<void>.value()
      : controller.setDefaultOpenAction(value);
}

/// A section heading.
class _Group extends StatelessWidget {
  const new({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 24, bottom: 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// An explanatory line under a setting.
class _Note extends StatelessWidget {
  const new({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

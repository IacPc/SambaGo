/// "Export diagnostics", from section 5.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:samba_go/core/logging.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/settings/application/diagnostics_export.dart';
import 'package:samba_go/features/settings/application/settings_controller.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:share_plus/share_plus.dart';

/// Writes a redacted log and offers it to the share sheet.
///
/// The share sheet rather than a file saved somewhere the user must then find:
/// the only use for this file is sending it to somebody, and a path in
/// internal storage is not somewhere a user can browse to.
class DiagnosticsTile extends ConsumerStatefulWidget {
  /// Creates the tile.
  const new({super.key});

  @override
  ConsumerState<DiagnosticsTile> createState() => _DiagnosticsTileState();
}

class _DiagnosticsTileState extends ConsumerState<DiagnosticsTile> {
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return ListTile(
      title: Text(l10n.settingsExportDiagnostics),
      subtitle: Text(l10n.settingsExportDiagnosticsDetail),
      trailing: _busy
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.ios_share),
      enabled: !_busy,
      onTap: _busy ? null : () => unawaited(_export(l10n)),
    );
  }

  Future<void> _export(AppL10n l10n) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final info = await PackageInfo.fromPlatform();
      final directory = Directory(
        '${(await getApplicationCacheDirectory()).path}/diagnostics',
      );
      final export = DiagnosticsExport(
        log: appLog,
        directory: directory,
        version: '${info.version}+${info.buildNumber}',
      );

      final result = await export(
        settings: ref.read(settingsControllerProvider).value,
      );
      if (!mounted) return;

      switch (result) {
        case Err(:final failure):
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                failure is NothingToExportFailure
                    ? l10n.diagnosticsEmpty
                    : l10n.diagnosticsExportFailed,
              ),
            ),
          );
        case Ok(:final value):
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.diagnosticsExported)),
          );
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(value.file.path, mimeType: 'text/plain')],
              text: l10n.diagnosticsRedactedNotice,
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

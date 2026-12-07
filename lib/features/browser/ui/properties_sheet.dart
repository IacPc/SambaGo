/// The properties sheet from section 4.2.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_entry.dart';

/// Shows what is known about [entry].
///
/// Everything here comes from the listing already on screen, so opening it
/// costs no round trip. That is also its limit: a directory listing does not
/// carry a folder's recursive size, and computing one would mean walking the
/// tree, so folders show no size rather than a wrong one.
Future<void> showPropertiesSheet(
  BuildContext context, {
  required BrowseLocation location,
  required SmbEntry entry,
  required String serverName,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  // The sheet is a column of rows that can be long on a small screen at a
  // large text scale, and a fixed-height sheet would clip the last of them.
  isScrollControlled: true,
  builder: (context) => _PropertiesSheet(
    location: location,
    entry: entry,
    serverName: serverName,
  ),
);

class _PropertiesSheet extends StatelessWidget {
  const new({
    required this.location,
    required this.entry,
    required this.serverName,
  });

  final BrowseLocation location;
  final SmbEntry entry;
  final String serverName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final path = location.path.isRoot
        ? entry.name
        : '${location.path.libraryPath}/${entry.name}';
    final full = '${location.share}/$path';

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            _Row(label: l10n.browserPropertyKind, value: _kindOf(l10n)),
            if (!entry.isDirectory)
              _Row(
                label: l10n.browserPropertySize,
                value: Formatters.fileSize(entry.size),
              ),
            _Row(
              label: l10n.browserPropertyModified,
              value: Formatters.dateTime(entry.modified),
            ),
            if (entry.created != null)
              _Row(
                label: l10n.browserPropertyCreated,
                value: Formatters.dateTime(entry.created!),
              ),
            _Row(label: l10n.browserPropertyServer, value: serverName),
            _Row(label: l10n.browserPropertyPath, value: full),
            _Row(
              label: l10n.browserPropertyAttributes,
              value: _attributesOf(l10n),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                icon: const Icon(Icons.copy_outlined),
                label: Text(l10n.browserCopyPath),
                onPressed: () {
                  // The share-relative path, not a URL: a URL would need the
                  // host, and section 5 keeps credentials out of anything
                  // that can be pasted elsewhere.
                  unawaited(Clipboard.setData(ClipboardData(text: full)));
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.browserPathCopied)),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _kindOf(AppL10n l10n) {
    if (entry.isDirectory) return l10n.browserFolderLabel;
    final extension = entry.name.contains('.')
        ? entry.name.substring(entry.name.lastIndexOf('.') + 1).toUpperCase()
        : null;
    return extension ?? l10n.browserPropertyKind;
  }

  String _attributesOf(AppL10n l10n) {
    final set = <String>[
      if (entry.isHidden) l10n.browserAttributeHidden,
      if (entry.isReadOnly) l10n.browserAttributeReadOnly,
    ];
    return set.isEmpty ? l10n.browserAttributeNone : set.join(', ');
  }
}

/// One label-and-value row.
class _Row extends StatelessWidget {
  const new({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      // A column rather than a row of two: at 200% text scale a label and a
      // long path side by side overflow, and section 4.2 asks for the app to
      // hold up at that scale.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(value, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

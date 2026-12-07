/// The dialogs behind "new folder", "rename" and "delete".
///
/// Separated from `browser_screen.dart` because each is a small conversation
/// with the user -- ask, validate, act, report -- and because the ordering
/// rule they all share is easy to get wrong in a widget: take the messenger
/// *before* the first await, or showing the result reaches for a
/// `BuildContext` that may be gone.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/application/browser_providers.dart';
import 'package:samba_go/features/browser/application/file_operations.dart';
import 'package:samba_go/features/browser/application/selection_controller.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_entry.dart';
import 'package:samba_go/smb/smb_path.dart';

/// Asks for a folder name and creates it.
Future<void> createFolderAction({
  required BuildContext context,
  required WidgetRef ref,
  required BrowseLocation location,
}) async {
  final l10n = AppL10n.of(context);
  final name = await _askForName(
    context,
    title: l10n.browserNewFolder,
    label: l10n.browserNewFolderName,
    confirm: l10n.browserNewFolderCreate,
  );
  if (name == null) return;
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final operations = await _operationsFor(ref, location);
  if (operations case Err(:final failure)) {
    _report(messenger, l10n, failure);
    return;
  }

  final result = await (operations as Ok<FileOperations>).value.createFolder(
    location,
    name,
  );
  switch (result) {
    case Ok(:final value):
      _refresh(ref, location);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.browserNewFolderCreated(value.name))),
      );
    case Err(:final failure):
      _report(messenger, l10n, failure);
  }
}

/// Asks for a new name for [entry] and renames it.
Future<void> renameAction({
  required BuildContext context,
  required WidgetRef ref,
  required BrowseLocation location,
  required SmbEntry entry,
}) async {
  final l10n = AppL10n.of(context);
  final name = await _askForName(
    context,
    title: l10n.browserRename,
    label: l10n.browserRenameTo,
    confirm: l10n.browserRenameSave,
    initial: entry.name,
    // The stem, so renaming "holiday.mp4" does not make the user retype the
    // extension or risk deleting it. Every file manager does this.
    selection: _stemRange(entry.name),
  );
  if (name == null || name == entry.name) return;
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final operations = await _operationsFor(ref, location);
  if (operations case Err(:final failure)) {
    _report(messenger, l10n, failure);
    return;
  }

  final result = await (operations as Ok<FileOperations>).value.rename(
    location,
    entry,
    name,
  );
  switch (result) {
    case Ok(:final value):
      _refresh(ref, location);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.browserRenamed(value.name))),
      );
    case Err(:final failure):
      _report(messenger, l10n, failure);
  }
}

/// Confirms, then deletes [entries].
///
/// Section 4.2 requires the confirmation. It is here rather than in
/// [FileOperations] so that the operation stays testable without a widget,
/// and so a future batch job can delete without one.
Future<void> deleteAction({
  required BuildContext context,
  required WidgetRef ref,
  required BrowseLocation location,
  required List<SmbEntry> entries,
}) async {
  if (entries.isEmpty) return;
  final l10n = AppL10n.of(context);

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.browserDeleteConfirmTitle(entries.length)),
      content: Text(
        // A folder takes its contents with it, which is a bigger promise than
        // deleting a file and worth saying before the user agrees to it.
        entries.any((e) => e.isDirectory)
            ? l10n.browserDeleteConfirmFolderBody
            : l10n.browserDeleteConfirmBody,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.actionCancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.browserDeleteConfirm),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final operations = await _operationsFor(ref, location);
  if (operations case Err(:final failure)) {
    _report(messenger, l10n, failure);
    return;
  }

  final report = await (operations as Ok<FileOperations>).value.delete(
    location,
    entries,
  );
  _refresh(ref, location);
  // A selection of names that are gone would otherwise keep claiming them.
  ref
      .read(selectionControllerProvider(location).notifier)
      .retain(report.failures.keys);

  if (report.deleted.isEmpty) {
    final first = report.failures.values.firstOrNull;
    if (first != null) {
      _report(messenger, l10n, first);
    } else {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.browserDeleteNothing)),
      );
    }
    return;
  }

  messenger.showSnackBar(
    SnackBar(
      content: Text(
        // Partial outcomes get their own wording: "Deleted 3 items" after a
        // batch of five would be a half-truth.
        report.isComplete
            ? l10n.browserDeleted(report.deleted.length)
            : l10n.browserDeletedPartly(
                report.deleted.length,
                report.attempted,
              ),
      ),
    ),
  );
}

/// Asks the user for a name, returning `null` when they cancelled.
Future<String?> _askForName(
  BuildContext context, {
  required String title,
  required String label,
  required String confirm,
  String initial = '',
  TextRange? selection,
}) => showDialog<String>(
  context: context,
  builder: (context) => _NameDialog(
    title: title,
    label: label,
    confirm: confirm,
    initial: initial,
    selection: selection,
  ),
);

/// The name prompt, as a stateful widget so it owns its controller.
///
/// Not a controller created beside `showDialog` and disposed with
/// `whenComplete`: the dialog's exit animation keeps building the text field
/// after the future completes, so disposing there throws "A
/// TextEditingController was used after being disposed" on every successful
/// rename. A State's own `dispose` runs once the route is really gone.
class _NameDialog extends StatefulWidget {
  const new({
    required this.title,
    required this.label,
    required this.confirm,
    required this.initial,
    required this.selection,
  });

  final String title;
  final String label;
  final String confirm;
  final String initial;
  final TextRange? selection;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final selection = widget.selection;
    if (selection != null) {
      _controller.selection = TextSelection(
        baseOffset: selection.start,
        extentOffset: selection.end,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(labelText: widget.label),
          // Validated here as well as in `SmbPath.child`, so the user is told
          // before a request is made rather than after one fails. The rule
          // itself is not duplicated: `firstForbiddenCharacter` is the one
          // copy of it.
          validator: (value) {
            final trimmed = (value ?? '').trim();
            if (trimmed.isEmpty) return l10n.browserNameEmpty;
            if (trimmed == '.' || trimmed == '..') {
              return l10n.browserNameEmpty;
            }
            if (trimmed.contains('/') || trimmed.contains(r'\')) {
              return l10n.browserNameIllegal;
            }
            if (SmbPath.firstForbiddenCharacter(trimmed) != null) {
              return l10n.browserNameIllegal;
            }
            return null;
          },
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        TextButton(onPressed: _submit, child: Text(widget.confirm)),
      ],
    );
  }
}

/// The range covering [name]'s stem, so the extension stays unselected.
TextRange _stemRange(String name) {
  final dot = name.lastIndexOf('.');
  final end = dot <= 0 ? name.length : dot;
  return TextRange(start: 0, end: end);
}

Future<Result<FileOperations>> _operationsFor(
  WidgetRef ref,
  BrowseLocation location,
) => fileOperationsFor(ref, location);

/// Drops the cached listing and the provider built on it.
void _refresh(WidgetRef ref, BrowseLocation location) {
  // `FileOperations` has already invalidated the cache entry; this is the
  // Riverpod half, which is what makes the screen rebuild.
  ref.invalidate(directoryListingProvider(location));
}

void _report(ScaffoldMessengerState messenger, AppL10n l10n, Failure failure) {
  final message = FailureMessages.of(l10n, failure);
  messenger.showSnackBar(
    SnackBar(content: Text('${message.title}. ${message.remedy}')),
  );
}

/// Section 4.3's conflict dialog: overwrite, keep both or skip, for all.
library;

import 'package:material_ui/material_ui.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/conflict_naming.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// What the user chose, and whether it stands for the rest of the batch.
final class ConflictChoice {
  /// Creates a choice.
  const new({required this.policy, required this.applyToAll});

  /// What to do with this upload.
  final ConflictPolicy policy;

  /// Whether to do the same for every other upload waiting on an answer.
  final bool applyToAll;
}

/// Asks what to do about [fileName] already existing on the server.
///
/// Returns `null` when the user dismissed it, which leaves the upload where
/// it was -- failed, still asking -- rather than guessing on their behalf.
///
/// "Apply to all" is a checkbox rather than a second row of buttons because
/// the three actions are already the widest thing in the dialog, and because
/// the state it controls has to be visible before the choice is made: a user
/// who taps "Replace" needs to know beforehand whether they are replacing one
/// file or forty.
Future<ConflictChoice?> askAboutConflict(
  BuildContext context, {
  required String fileName,
  int pending = 1,
}) => showDialog<ConflictChoice>(
  context: context,
  builder: (context) => _ConflictDialog(fileName: fileName, pending: pending),
);

class _ConflictDialog extends StatefulWidget {
  const new({required this.fileName, required this.pending});

  final String fileName;
  final int pending;

  @override
  State<_ConflictDialog> createState() => _ConflictDialogState();
}

class _ConflictDialogState extends State<_ConflictDialog> {
  var _applyToAll = false;

  void _choose(ConflictPolicy policy) =>
      Navigator.of(context)
          .pop(ConflictChoice(policy: policy, applyToAll: _applyToAll));

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    // Only an estimate of the name that would be used: by the time the
    // upload runs, "clip (1).mp4" may itself be taken and the worker will
    // pick the next free one. Shown anyway, because "Keep both" without an
    // example of the result is a guess the user has to make.
    final alternative = ConflictNaming.nth(widget.fileName, 1);
    final others = widget.pending - 1;

    return AlertDialog(
      title: Text(l10n.conflictTitle(widget.fileName)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.conflictBody),
          const SizedBox(height: 8),
          _Option(
            icon: Icons.swap_horiz,
            title: l10n.conflictOverwrite,
            detail: l10n.conflictOverwriteDetail,
            onTap: () => _choose(ConflictPolicy.overwrite),
          ),
          _Option(
            icon: Icons.content_copy_outlined,
            title: l10n.conflictKeepBoth,
            detail: l10n.conflictKeepBothDetail(alternative),
            onTap: () => _choose(ConflictPolicy.keepBoth),
          ),
          _Option(
            icon: Icons.skip_next_outlined,
            title: l10n.conflictSkip,
            detail: l10n.conflictSkipDetail,
            onTap: () => _choose(ConflictPolicy.skip),
          ),
          if (others > 0)
            CheckboxListTile(
              value: _applyToAll,
              onChanged: (value) =>
                  setState(() => _applyToAll = value ?? false),
              title: Text(l10n.conflictApplyToAll),
              subtitle: Text(l10n.conflictPending(others)),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
      ],
    );
  }
}

/// One of the three choices, as a row that is the button.
class _Option extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(detail),
    onTap: onTap,
    contentPadding: EdgeInsets.zero,
  );
}

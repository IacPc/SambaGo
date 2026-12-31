/// Asking for a password when none can be saved.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Asks for the password of the server [profileId], and keeps it for this run.
///
/// `UnavailableCredentialStore` promises that "an authenticated share asks for
/// the password each time", and until now nothing did the asking (QD-12). The
/// answer is held in memory by the repository and written nowhere. Returns
/// whether a password was entered, so the caller can retry what failed.
Future<bool> askForPassword(
  BuildContext context,
  WidgetRef ref, {
  required String profileId,
  required String serverName,
}) async {
  final repository = ref.read(serverRepositoryProvider);
  final password = await showDialog<String>(
    context: context,
    builder: (_) => _PasswordDialog(serverName: serverName),
  );
  if (password == null || password.isEmpty) return false;
  await repository.rememberForSession(profileId, password);
  return true;
}

class _PasswordDialog extends StatefulWidget {
  const new({required this.serverName});

  final String serverName;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();
  var _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AlertDialog(
      title: Text(l10n.passwordPromptTitle(widget.serverName)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        obscureText: _obscure,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: l10n.formPassword,
          helperText: l10n.passwordPromptHelp,
          suffixIcon: IconButton(
            tooltip: _obscure ? l10n.formShowPassword : l10n.formHidePassword,
            icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(l10n.passwordPromptConnect),
        ),
      ],
    );
  }
}

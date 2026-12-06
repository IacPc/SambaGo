/// The one-time warning shown before connecting as a guest.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'guest_warning.g.dart';

/// Whether the guest warning has been dismissed for good.
///
/// In preferences rather than the database: it is a UI preference with no
/// relationship to any saved server, and section 5 only forbids *credentials*
/// from living here.
@Riverpod(keepAlive: true)
class GuestWarningSuppressed extends _$GuestWarningSuppressed {
  static const _key = 'guest_warning_suppressed';

  @override
  Future<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  /// Records that the user does not want to see the warning again.
  Future<void> suppress() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
    state = const AsyncValue.data(true);
  }
}

/// Asks the user to confirm a guest connection, unless they have opted out.
///
/// Returns whether to go ahead. Section 5 requires "a one-time warning when
/// connecting as guest", and the warning has to be honest about what is
/// actually weaker: a guest session is unauthenticated *and*, as ADR 0007
/// established, unsignable. Saying only "no password" would understate it.
Future<bool> confirmGuestConnection(BuildContext context, WidgetRef ref) async {
  final suppressed = await ref.read(guestWarningSuppressedProvider.future);
  if (suppressed || !context.mounted) return suppressed;

  final l10n = AppL10n.of(context);
  var remember = false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        icon: const Icon(Icons.no_encryption_outlined),
        title: Text(l10n.guestWarningTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: SingleChildScrollView(child: Text(l10n.guestWarningBody)),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: remember,
              onChanged: (value) => setState(() => remember = value ?? false),
              title: Text(l10n.guestWarningRemember),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.guestWarningConfirm),
          ),
        ],
      ),
    ),
  );

  // Only remembered when the user actually went ahead. Ticking the box and
  // then cancelling means "stop asking me about this", not "and connect".
  if (confirmed == true && remember) {
    await ref.read(guestWarningSuppressedProvider.notifier).suppress();
  }
  return confirmed ?? false;
}

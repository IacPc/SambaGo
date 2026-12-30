/// The share list for one saved server.
library;

import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/browser/application/browser_providers.dart';
import 'package:samba_go/features/servers/application/keyring.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/servers/ui/guest_warning.dart';
import 'package:samba_go/features/servers/ui/password_prompt.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/features/shared/ui/state_views.dart';
import 'package:samba_go/features/transfers_ui/ui/transfer_indicator.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_entry.dart';

/// Lists the shares on the server with [profileId].
class SharesScreen extends ConsumerStatefulWidget {
  /// Creates the share list.
  const new({required this.profileId, super.key});

  /// The saved server whose shares these are.
  final String profileId;

  @override
  ConsumerState<SharesScreen> createState() => _SharesScreenState();
}

class _SharesScreenState extends ConsumerState<SharesScreen> {
  var _guestChecked = false;

  @override
  void initState() {
    super.initState();
    // The warning has to come before the first connection, and opening this
    // screen *is* the first connection: enumerating shares needs a session.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkGuest());
  }

  Future<void> _checkGuest() async {
    if (_guestChecked || !mounted) return;
    _guestChecked = true;
    final profile = await ref.read(
      serverProfileProvider(widget.profileId).future,
    );
    if (profile == null || !profile.useGuest || !mounted) return;
    if (!await confirmGuestConnection(context, ref) && mounted) {
      // Declining a guest connection means not making one, so there is
      // nothing for this screen to show; going back is the honest outcome.
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final profile = ref.watch(serverProfileProvider(widget.profileId));
    final shares = ref.watch(visibleShareListProvider(widget.profileId));

    return Scaffold(
      appBar: AppBar(
        title: Text(profile.value?.effectiveName ?? l10n.sharesTitle),
        actions: [
          const TransferIndicator(),
          IconButton(
            tooltip: l10n.browserRefresh,
            onPressed: () =>
                ref.invalidate(shareListProvider(widget.profileId)),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: l10n.actionEdit,
            onPressed: () => context.push(Routes.editServer(widget.profileId)),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: switch (shares) {
          AsyncLoading() => const ListSkeleton(),
          AsyncError(:final error) => StatusView(
            icon: Icons.error_outline,
            title: l10n.errUnknownTitle,
            detail: l10n.errUnknownFix,
            expandable: error.toString(),
          ),
          AsyncValue(value: final result?) => _ShareResult(
            profileId: widget.profileId,
            result: result,
          ),
        },
      ),
    );
  }
}

class _ShareResult extends ConsumerWidget {
  const new({required this.profileId, required this.result});

  final String profileId;
  final Result<List<SmbShare>> result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);

    switch (result) {
      case Err(:final failure):
        final message = FailureMessages.of(l10n, failure);
        // Section 4.2: "if enumeration is denied, let the user type the share
        // name". A server that hides its share list is a configuration, not a
        // dead end -- the user often knows the name already.
        return ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewPaddingOf(context).bottom + 24,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: _Notice(
                title: message.title,
                detail: l10n.sharesEnumerationDeniedHelp,
                technicalDetail: message.technicalDetail,
              ),
            ),
            // Refused for want of a password nobody could save: say why, and
            // ask for it (QD-12).
            if (isCredentialFailure(failure) &&
                (ref.watch(needsPasswordProvider(profileId)).value ?? false))
              _NoKeyringPrompt(profileId: profileId),
            _ManualShareEntry(profileId: profileId),
          ],
        );

      case Ok(:final value) when value.isEmpty:
        return ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewPaddingOf(context).bottom + 24,
          ),
          children: [
            const SizedBox(height: 24),
            StatusView(
              icon: Icons.folder_off_outlined,
              title: l10n.sharesEmpty,
              detail: l10n.sharesEmptyHelp,
            ),
            _ManualShareEntry(profileId: profileId),
          ],
        );

      case Ok(:final value):
        return ListView.builder(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewPaddingOf(context).bottom + 24,
          ),
          itemCount: value.length,
          itemBuilder: (context, index) {
            final share = value[index];
            return ListTile(
              leading: Icon(
                share.isAdministrative
                    ? Icons.admin_panel_settings_outlined
                    : Icons.folder_shared_outlined,
              ),
              title: Text(share.name),
              subtitle: switch (share.comment) {
                final comment? when comment.trim().isNotEmpty => Text(comment),
                _ => null,
              },
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.browse(profileId, share.name)),
            );
          },
        );
    }
  }
}

/// Lets the user open a share by typing its name.
class _ManualShareEntry extends ConsumerStatefulWidget {
  const new({required this.profileId});

  final String profileId;

  @override
  ConsumerState<_ManualShareEntry> createState() => _ManualShareEntryState();
}

class _ManualShareEntryState extends ConsumerState<_ManualShareEntry> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    unawaited(context.push(Routes.browse(widget.profileId, name)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.sharesOpenNamed,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  decoration: InputDecoration(
                    labelText: l10n.sharesNameLabel,
                    prefixIcon: const Icon(Icons.folder_outlined),
                  ),
                  autocorrect: false,
                  onSubmitted: (_) => _open(),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(onPressed: _open, child: Text(l10n.sharesOpen)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Explains why the password is missing and asks for it.
class _NoKeyringPrompt extends ConsumerWidget {
  const new({required this.profileId});

  final String profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final profile = ref.watch(serverProfileProvider(profileId)).value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.formPasswordNotSaved,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.key_outlined),
            label: Text(l10n.passwordPromptAction),
            onPressed: () async {
              final entered = await askForPassword(
                context,
                ref,
                profileId: profileId,
                serverName: profile?.effectiveName ?? '',
              );
              if (entered) {
                ref
                  ..invalidate(needsPasswordProvider(profileId))
                  ..invalidate(shareListProvider(profileId));
              }
            },
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const new({required this.title, required this.detail, this.technicalDetail});

  final String title;
  final String detail;
  final String? technicalDetail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(detail, style: theme.textTheme.bodySmall),
                if (technicalDetail case final text?) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

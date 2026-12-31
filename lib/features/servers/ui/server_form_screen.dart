/// The add/edit form for a saved server.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/features/discovery/ui/discovery_sheet.dart';
import 'package:samba_go/features/servers/application/connection_test.dart';
import 'package:samba_go/features/servers/application/keyring.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/features/servers/ui/connection_test_tile.dart';
import 'package:samba_go/features/shared/ui/state_views.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Creates a server, or edits the one with [profileId].
class ServerFormScreen extends ConsumerWidget {
  /// Creates the form. A null [profileId] means a new server.
  const new({this.profileId, super.key});

  /// The server being edited, or `null` when adding one.
  final String? profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = profileId;
    if (id == null) {
      final newId = ref.watch(serverRepositoryProvider).newId();
      return _ServerForm(initial: ServerProfile.blank(newId), isNew: true);
    }
    // An edit cannot start until the profile is loaded: a form that appears
    // empty and then fills in underneath the user's typing loses whatever
    // they typed first.
    final profile = ref.watch(serverProfileProvider(id));
    final l10n = AppL10n.of(context);
    return switch (profile) {
      AsyncLoading() => Scaffold(
        appBar: AppBar(title: Text(l10n.serversEdit)),
        body: const LoadingView(),
      ),
      AsyncError(:final error) => Scaffold(
        appBar: AppBar(title: Text(l10n.serversEdit)),
        body: StatusView(
          icon: Icons.error_outline,
          title: l10n.serversLoadFailed,
          detail: error.toString(),
        ),
      ),
      AsyncValue(value: final value?) => _ServerForm(
        initial: value,
        isNew: false,
      ),
      _ => Scaffold(
        appBar: AppBar(title: Text(l10n.serversEdit)),
        body: StatusView(icon: Icons.search_off, title: l10n.serversLoadFailed),
      ),
    };
  }
}

class _ServerForm extends ConsumerStatefulWidget {
  const new({required this.initial, required this.isNew});

  final ServerProfile initial;
  final bool isNew;

  @override
  ConsumerState<_ServerForm> createState() => _ServerFormState();
}

class _ServerFormState extends ConsumerState<_ServerForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _displayName;
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _domain;
  late final TextEditingController _username;
  late final TextEditingController _defaultShare;
  final _password = TextEditingController();

  late ServerProfile _profile;
  var _passwordTouched = false;
  var _obscurePassword = true;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _profile = widget.initial;
    _displayName = TextEditingController(text: _profile.displayName);
    _host = TextEditingController(text: _profile.host);
    _port = TextEditingController(
      // Shown blank when it is the default, so the field reads as "unset"
      // rather than as a value the user chose and has to maintain.
      text: _profile.port == SmbTarget.defaultPort
          ? ''
          : _profile.port.toString(),
    );
    _domain = TextEditingController(text: _profile.domain ?? '');
    _username = TextEditingController(text: _profile.username ?? '');
    _defaultShare = TextEditingController(text: _profile.defaultShare ?? '');
  }

  /// Offers the LAN's servers, and fills the form in with the chosen one.
  ///
  /// Section 4.1: discovery "never auto-connects". What it does is type for
  /// the user -- host, port and a display name -- and leave them in front of
  /// the same form they would have filled in by hand, credentials included.
  Future<void> _discover() async {
    final chosen = await DiscoverySheet.show(context);
    if (chosen == null || !mounted) return;

    setState(() {
      _host.text = chosen.host;
      _port.text = '${chosen.port}';
      // Only when the user has not already named it themselves.
      if (_displayName.text.trim().isEmpty) {
        _displayName.text = chosen.name;
      }
    });
    _onFieldChanged();
  }

  @override
  void dispose() {
    _displayName.dispose();
    _host.dispose();
    _port.dispose();
    _domain.dispose();
    _username.dispose();
    _defaultShare.dispose();
    _password.dispose();
    super.dispose();
  }

  /// The profile as the fields currently describe it.
  ///
  /// The optional fields are normalised back to `null` when they are blank.
  /// A `TextEditingController` yields `''` for an empty field, and `''` is a
  /// different value from "absent": storing it would write an empty string
  /// into a nullable column, and -- the reason this was noticed -- it made
  /// [_isDirty] true the instant an existing profile was opened, so leaving
  /// an untouched form asked the user to discard changes they never made.
  ServerProfile get _current => _profile.copyWith(
    displayName: _displayName.text,
    host: _host.text.trim(),
    port:
        int.tryParse(_port.text.trim()) ??
        (_port.text.trim().isEmpty ? SmbTarget.defaultPort : _profile.port),
    domain: _blank(_domain.text),
    username: _blank(_username.text),
    defaultShare: _blank(_defaultShare.text),
  );

  /// An empty or whitespace-only field, as absent.
  static String? _blank(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  bool get _isDirty =>
      _current != widget.initial || (_passwordTouched && _password.text != '');

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final hasStored = widget.isNew
        ? const AsyncValue<bool>.data(false)
        : ref.watch(hasStoredPasswordProvider(widget.initial.id));

    return PopScope(
      // Predictive back (section 4.2): `canPop` false lets Android run its
      // back-preview animation and then hand the gesture here, instead of the
      // deprecated WillPopScope's block-and-ask, which cannot be previewed.
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || !_isDirty) return;
        final discard = await _confirmDiscard(l10n);
        // `context.mounted`, not `mounted`: inside `build` the parameter
        // shadows `State.context`, so this is a plain BuildContext and the
        // State's own liveness says nothing about it.
        if (!discard || !context.mounted) return;
        // The gesture was already consumed by the time it reached here, so
        // the pop has to be re-issued rather than allowed.
        context.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.isNew ? l10n.formNewServer : l10n.serversEdit),
          actions: [
            TextButton(
              onPressed: _saving ? null : _save,
              child: Text(l10n.actionSave),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: Form(
            key: _formKey,
            // Validated as the user types rather than only on save, but only
            // once a field has been interacted with -- `onUserInteraction`
            // is what stops a brand-new form from opening covered in errors.
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: ListView(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 8,
                bottom: MediaQuery.viewPaddingOf(context).bottom + 32,
              ),
              children: [
                _SectionHeader(l10n.formSectionConnection),
                // Only on a new server. Discovery suggests a host, and
                // offering it on an existing profile invites replacing a
                // working address with a guess.
                if (widget.isNew) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(_discover()),
                      icon: const Icon(Icons.wifi_find),
                      label: Text(l10n.discoveryFind),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _displayName,
                  decoration: InputDecoration(
                    labelText: l10n.formDisplayName,
                    helperText: l10n.formDisplayNameHelp,
                    prefixIcon: const Icon(Icons.label_outline),
                  ),
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => _onFieldChanged(),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _host,
                  decoration: InputDecoration(
                    labelText: l10n.formHost,
                    helperText: l10n.formHostHelp,
                    prefixIcon: const Icon(Icons.computer_outlined),
                  ),
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  // A hostname is not a sentence, and `TextCapitalization.none`
                  // is already the default, so nothing is needed to keep
                  // `nas.local` from becoming `Nas.local`.
                  textInputAction: TextInputAction.next,
                  validator: (value) => _hostError(l10n, value ?? ''),
                  onChanged: (_) => _onFieldChanged(),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _port,
                  decoration: InputDecoration(
                    labelText: l10n.formPort,
                    helperText: l10n.formPortHelp,
                    prefixIcon: const Icon(Icons.numbers),
                    hintText: '${SmbTarget.defaultPort}',
                  ),
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  validator: (value) => _portError(l10n, value ?? ''),
                  onChanged: (_) => _onFieldChanged(),
                ),
                const SizedBox(height: 24),

                _SectionHeader(l10n.formSectionCredentials),
                SwitchListTile(
                  value: _profile.useGuest,
                  onChanged: (value) {
                    setState(
                      () => _profile = _profile.copyWith(useGuest: value),
                    );
                    _onFieldChanged();
                  },
                  title: Text(l10n.formUseGuest),
                  subtitle: Text(l10n.formUseGuestHelp),
                  contentPadding: EdgeInsets.zero,
                ),
                // The credential fields are removed rather than disabled when
                // guest is on. A greyed-out username still reads as something
                // that will be sent; an absent one does not.
                if (!_profile.useGuest) ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _username,
                    decoration: InputDecoration(
                      labelText: l10n.formUsername,
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    validator: (value) =>
                        ServerProfileValidator.needsUsername(
                          useGuest: _profile.useGuest,
                          username: value ?? '',
                        )
                        ? l10n.valUsernameRequired
                        : null,
                    onChanged: (_) => _onFieldChanged(),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _password,
                    decoration: InputDecoration(
                      labelText: l10n.formPassword,
                      // The stored password is never read into this field --
                      // the UI has no reason to hold a credential it only
                      // needs the existence of. This says so, so that a blank
                      // field does not look like a lost password.
                      helperText: !ref.watch(keyringAvailableProvider)
                          // No keyring: say so before the user types a
                          // password that is about to be dropped (QD-12).
                          ? l10n.formPasswordNotSaved
                          : hasStored.value ?? false
                          ? l10n.formPasswordKept
                          : null,
                      helperMaxLines: 6,
                      prefixIcon: const Icon(Icons.key_outlined),
                      // Section 8's semantic labels. Found unlabelled by the
                      // accessibility audit: a screen reader announced it as
                      // "button" and nothing more, on the one field where
                      // guessing wrong means typing a password in the clear.
                      // The tooltip doubles as the label and as a hint for
                      // anyone using a pointer.
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? l10n.formShowPassword
                            : l10n.formHidePassword,
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    obscureText: _obscurePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      _passwordTouched = true;
                      _onFieldChanged();
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _domain,
                    decoration: InputDecoration(
                      labelText: l10n.formDomain,
                      helperText: l10n.formDomainHelp,
                      prefixIcon: const Icon(Icons.business_outlined),
                    ),
                    autocorrect: false,
                    onChanged: (_) => _onFieldChanged(),
                  ),
                ],
                const SizedBox(height: 24),

                _SectionHeader(l10n.formSectionSecurity),
                DropdownButtonFormField<SmbDialect>(
                  initialValue: _profile.minimumDialect,
                  // Without this the button sizes to its widest item and
                  // overflows a 400dp-wide phone by 19px once the prefix icon
                  // is accounted for -- "SMB 2.0.2 and later" is long, and
                  // the Italian strings are longer. Expanded, it fills the
                  // field and ellipsizes instead.
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n.formMinimumDialect,
                    prefixIcon: const Icon(Icons.shield_outlined),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: SmbDialect.smb2,
                      child: Text(l10n.formDialectSmb2),
                    ),
                    DropdownMenuItem(
                      value: SmbDialect.smb3,
                      child: Text(l10n.formDialectSmb3),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(
                      () => _profile = _profile.copyWith(minimumDialect: value),
                    );
                    _onFieldChanged();
                  },
                ),
                SwitchListTile(
                  value: _profile.signing,
                  // Signing cannot apply to a guest session (ADR 0007), so
                  // the switch is disabled and says why, rather than being
                  // left on to imply a protection that is not there.
                  onChanged: _profile.useGuest
                      ? null
                      : (value) {
                          setState(
                            () => _profile = _profile.copyWith(signing: value),
                          );
                          _onFieldChanged();
                        },
                  title: Text(l10n.formSigning),
                  subtitle: Text(
                    _profile.useGuest
                        ? l10n.formSigningGuestHelp
                        : l10n.formSigningHelp,
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _profile.encryption,
                  onChanged: (value) {
                    setState(
                      () => _profile = _profile.copyWith(encryption: value),
                    );
                    _onFieldChanged();
                  },
                  title: Text(l10n.formEncryption),
                  subtitle: Text(l10n.formEncryptionHelp),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _profile.showAdministrativeShares,
                  onChanged: (value) {
                    setState(
                      () => _profile = _profile.copyWith(
                        showAdministrativeShares: value,
                      ),
                    );
                    _onFieldChanged();
                  },
                  title: Text(l10n.formShowAdminShares),
                  subtitle: Text(l10n.formShowAdminSharesHelp),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _defaultShare,
                  decoration: InputDecoration(
                    labelText: l10n.formDefaultShare,
                    helperText: l10n.formDefaultShareHelp,
                    prefixIcon: const Icon(Icons.folder_shared_outlined),
                  ),
                  autocorrect: false,
                  validator: (value) => _shareError(l10n, value ?? ''),
                  onChanged: (_) => _onFieldChanged(),
                ),
                const SizedBox(height: 24),
                ConnectionTestTile(
                  profile: _current,
                  password: _passwordTouched ? _password.text : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onFieldChanged() {
    // A verdict about a different host is worse than no verdict, so any edit
    // clears the last test result.
    ref.read(connectionTestProvider.notifier).reset();
    setState(() {});
  }

  String? _hostError(AppL10n l10n, String value) =>
      switch (ServerProfileValidator.host(value)) {
        null => null,
        HostProblem.empty => l10n.valHostEmpty,
        HostProblem.hasScheme => l10n.valHostScheme,
        HostProblem.hasPath => l10n.valHostPath,
        HostProblem.hasSpace => l10n.valHostSpace,
        HostProblem.hasPort => l10n.valHostPort,
      };

  String? _portError(AppL10n l10n, String value) =>
      switch (ServerProfileValidator.port(value)) {
        null => null,
        PortProblem.notANumber => l10n.valPortNotANumber,
        PortProblem.outOfRange => l10n.valPortRange,
      };

  String? _shareError(AppL10n l10n, String value) =>
      switch (ServerProfileValidator.share(value)) {
        null => null,
        ShareProblem.hasSeparator => l10n.valShareSeparator,
        ShareProblem.illegalCharacter => l10n.valShareIllegal,
      };

  Future<bool> _confirmDiscard(AppL10n l10n) async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.formDiscardTitle),
        content: Text(l10n.formDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.formKeepEditing),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.formDiscardConfirm),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final profile = _current;
      final repository = ref.read(serverRepositoryProvider);
      await repository.save(
        profile,
        password: _passwordTouched && _password.text.isNotEmpty
            ? _password.text
            : null,
        // Switching a profile to guest should not leave its old password in
        // the keystore: nothing will use it again, and a credential nobody
        // can see is still a credential on the device.
        clearPassword: profile.useGuest,
      );
      // Security options and credentials may both have changed, so any live
      // session for this server was negotiated under terms that no longer
      // apply.
      await ref
          .read(smbSessionManagerProvider)
          .closeServer(host: profile.host, port: profile.port);
      if (!mounted) return;
      if (widget.isNew) {
        // Replaces the form rather than stacking on it, so that going back
        // from the share list lands on the server list and not on the form
        // for a server that is now saved.
        context.pushReplacement(Routes.shares(profile.id));
      } else {
        context.pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const new(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(
        label,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

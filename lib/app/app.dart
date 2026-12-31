/// The root widget.
library;

import 'dart:async' show unawaited;

// Material and Cupertino moved out of the Flutter SDK into their own packages
// after Flutter 3.47; `flutter_localizations` still owns the *widgets*
// delegate, so all three are imported here. See
// docs/decisions/0006-material-ui-migration.md.
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/app/theme.dart';
import 'package:samba_go/features/permissions/application/local_network_controller.dart';
import 'package:samba_go/features/transfers/application/transfer_notification_text.dart';
import 'package:samba_go/features/transfers/application/transfer_providers.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// The application root.
class SambaGoApp extends ConsumerStatefulWidget {
  /// Creates the app root.
  const new({super.key});

  @override
  ConsumerState<SambaGoApp> createState() => _SambaGoAppState();
}

class _SambaGoAppState extends ConsumerState<SambaGoApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // After the first frame, so the app is visibly in the foreground: a
    // user-initiated job can only be scheduled from there.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_resumeTransfers()),
    );
  }

  static final _log = Logger('app.transfers');

  Future<void> _startWaitingTransfers() async {
    try {
      final coordinator = await ref.read(transfersCoordinatorProvider.future);
      await coordinator.startIfWorkWaiting(
        transferNotificationTextForPlatformLocale(),
      );
    } on Object catch (error, stack) {
      _log.warning('could not start waiting transfers', error, stack);
    }
  }

  /// Picks up transfers a previous run of the app left unfinished (QD-14).
  Future<void> _resumeTransfers() async {
    try {
      final coordinator = await ref.read(transfersCoordinatorProvider.future);
      await coordinator.resumeOnLaunch(
        transferNotificationTextForPlatformLocale(),
      );
    } on Object catch (error, stack) {
      // Never a reason to stop the app opening; the items are still queued
      // and the next transfer the user starts picks them up.
      _log.warning('could not resume transfers at launch', error, stack);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Section 3.4 asks for a reconnect on app resume, and section 7 explains
    // why it is not optional: a suspended process has its SMB sockets killed
    // under it, and the pool cannot tell that from an idle connection. The
    // manager drops its sessions so the next request reconnects rather than
    // waiting out a timeout on a socket that is already dead.
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(smbSessionManagerProvider).onAppResumed());
      // Section 6.4's re-request path. Resume is the only moment a grant made
      // outside the app is observable: the system permission dialog cannot be
      // awaited from the platform side, and a user who went to Settings to
      // turn the permission on comes back here. One path covers both.
      unawaited(ref.read(localNetworkControllerProvider.notifier).refresh());
      // A job the platform stopped is rescheduled at its leisure. With the
      // app in front, queued work can be started now instead.
      unawaited(_startWaitingTransfers());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppL10n.of(context).appTitle,
      routerConfig: ref.watch(routerProvider),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      localizationsDelegates: const [
        AppL10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        // Material text fields use Cupertino selection controls on iOS, which
        // assert without this delegate once the locale is not English.
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppL10n.supportedLocales,
    );
  }
}

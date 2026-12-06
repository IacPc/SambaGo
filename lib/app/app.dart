/// The root widget.
library;

// Material and Cupertino moved out of the Flutter SDK into their own packages
// after Flutter 3.47; `flutter_localizations` still owns the *widgets*
// delegate, so all three are imported here. See
// docs/decisions/0006-material-ui-migration.md.
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/theme.dart';

/// The application root.
///
/// Routing (`go_router`) and the real screens arrive in M1; M0 ships the
/// bootstrap, the theme and the localisation wiring so that every later
/// milestone adds screens rather than plumbing.
class SambaGoApp extends ConsumerWidget {
  /// Creates the app root.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      onGenerateTitle: (context) => 'SambaGo',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        // Material text fields use Cupertino selection controls on iOS, which
        // assert without this delegate once the locale is not English.
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('it')],
      home: const _M0StatusPage(),
    );
  }
}

/// What M0 has built so far, shown instead of a fake browser screen.
class _M0StatusPage extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('SambaGo')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Milestone 0', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(
                    'Spike and decisions. The SMB layer, the loopback range '
                    'server and their tests are in place; the browser UI '
                    'arrives in M1.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Run the spike harness against the Docker test server '
                    'with:',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    'dart run tool/m0_spike.dart',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

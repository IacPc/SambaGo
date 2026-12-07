/// The app's routes.
library;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/ui/browser_screen.dart';
import 'package:samba_go/features/browser/ui/shares_screen.dart';
import 'package:samba_go/features/servers/ui/server_form_screen.dart';
import 'package:samba_go/features/servers/ui/servers_screen.dart';
import 'package:samba_go/features/settings/ui/settings_screen.dart';
import 'package:samba_go/features/transfers_ui/ui/transfers_screen.dart';
import 'package:samba_go/smb/smb_path.dart';

part 'router.g.dart';

/// Route paths, in one place so a link cannot be misspelled at a call site.
abstract final class Routes {
  /// The saved-server list, and the app's home.
  static const servers = '/';

  /// The form for a new server.
  static const newServer = '/servers/new';

  /// The transfer queue.
  ///
  /// Must stay equal to `transfersDeepLink`, which the foreground service's
  /// isolate uses when the user taps the progress notification. That isolate
  /// cannot import this file -- doing so would pull every screen in the app
  /// into the service's engine -- so `router_test.dart` asserts the two
  /// agree instead.
  static const transfers = '/transfers';

  /// Section 8's settings.
  static const settings = '/settings';

  /// The form for an existing server, by id.
  static String editServer(String id) => '/servers/$id';

  /// The share list for a server, by id.
  static String shares(String profileId) => '/servers/$profileId/shares';

  /// A directory on a share.
  ///
  /// The path travels as a query parameter rather than as path segments.
  /// A remote path contains slashes, and nesting it in the URL would make
  /// `/a/b` indistinguishable from a route with its own segments; it can also
  /// contain `#`, `%` and `+`, which the test dataset deliberately includes.
  /// One encoded parameter keeps all of that reversible.
  static String browse(
    String profileId,
    String share, {
    SmbPath path = SmbPath.root,
  }) {
    final base = '/servers/$profileId/browse/${Uri.encodeComponent(share)}';
    return path.isRoot
        ? base
        : '$base?path=${Uri.encodeQueryComponent(path.libraryPath)}';
  }
}

/// The app's [GoRouter].
@Riverpod(keepAlive: true)
GoRouter router(Ref ref) => GoRouter(
  initialLocation: Routes.servers,
  routes: [
    GoRoute(
      path: Routes.servers,
      builder: (context, state) => const ServersScreen(),
      routes: [
        GoRoute(
          // Declared before the `:id` route so that "new" is matched as a
          // literal and not captured as an id -- otherwise the add form would
          // try to load a server called "new".
          path: 'servers/new',
          builder: (context, state) => const ServerFormScreen(),
        ),
        GoRoute(
          // Relative, so it nests under the home route and `pop` returns to
          // the server list however the user arrived -- including from the
          // notification, which launches the app at this path.
          path: 'transfers',
          builder: (context, state) => const TransfersScreen(),
        ),
        GoRoute(
          path: 'settings',
          builder: (context, state) => const SettingsScreen(),
        ),
        GoRoute(
          path: 'servers/:id',
          builder: (context, state) =>
              ServerFormScreen(profileId: state.pathParameters['id']),
        ),
        GoRoute(
          path: 'servers/:id/shares',
          builder: (context, state) =>
              SharesScreen(profileId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: 'servers/:id/browse/:share',
          builder: (context, state) {
            final raw = state.uri.queryParameters['path'] ?? '';
            return BrowserScreen(
              location: BrowseLocation(
                profileId: state.pathParameters['id']!,
                share: state.pathParameters['share']!,
                // A path that will not parse would otherwise throw during
                // routing, where there is no screen yet to show the error on.
                // Falling back to the share root lands the user somewhere
                // real; the browser then shows what is actually there.
                path: SmbPath.parse(raw).valueOr(SmbPath.root),
              ),
            );
          },
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(),
    body: Center(child: Text('No route for ${state.uri.path}')),
  ),
);

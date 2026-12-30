// A harness for the widget tests: a real provider graph with fake edges.
//
// The infrastructure providers are overridden rather than the derived ones,
// so each test drives the actual providers, controllers and screens and only
// the database, keystore and network are faked. That is the part worth
// testing -- a screen wired to a stubbed view model proves very little.
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
// `Override` is in misc.dart, not the main library: Riverpod 3 moved the
// types you only need when overriding providers out of the default import.
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/providers.dart';
import 'package:samba_go/features/browser/data/listing_cache.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_repository.dart';
import 'package:samba_go/smb/smb_session_manager.dart';

/// An in-memory [ServerRepository] whose timing and failures a test controls.
class FakeServerRepository implements ServerRepository {
  new({List<ServerProfile> profiles = const []}) {
    for (final p in profiles) {
      _profiles[p.id] = p;
    }
    _controller.add(_sorted());
  }

  final Map<String, ServerProfile> _profiles = {};
  final Map<String, String> passwords = {};
  final _controller = StreamController<List<ServerProfile>>.broadcast(
    sync: true,
  );

  /// Delays every read, so a test can observe the loading state.
  Duration delay = Duration.zero;

  /// When set, `watchAll` emits this error instead of a list.
  Object? loadError;

  var _nextId = 0;

  List<ServerProfile> _sorted() {
    final all = _profiles.values.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return all;
  }

  @override
  Stream<List<ServerProfile>> watchAll() {
    if (loadError case final error?) {
      return Stream.error(error);
    }
    if (delay > Duration.zero) {
      // A stream that never completes leaves the screen in its loading state
      // for as long as the test wants to look at it.
      return Stream.fromFuture(Future.delayed(delay, _sorted))
          .asBroadcastStream();
    }
    return Stream.value(_sorted())
        .asyncExpand((first) => _controller.stream.startWith(first));
  }

  @override
  Future<List<ServerProfile>> loadAll() async => _sorted();

  @override
  Future<ServerProfile?> load(String id) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    return _profiles[id];
  }

  @override
  Future<void> save(
    ServerProfile profile, {
    String? password,
    bool clearPassword = false,
  }) async {
    _profiles[profile.id] = profile;
    if (clearPassword) {
      passwords.remove(profile.id);
    } else if (password != null) {
      passwords[profile.id] = password;
    }
    _controller.add(_sorted());
  }

  @override
  Future<void> delete(String id) async {
    _profiles.remove(id);
    passwords.remove(id);
    _controller.add(_sorted());
  }

  @override
  Future<void> reorder(List<String> idsInOrder) async {
    for (var i = 0; i < idsInOrder.length; i++) {
      final existing = _profiles[idsInOrder[i]];
      if (existing != null) {
        _profiles[idsInOrder[i]] = existing.copyWith(sortOrder: i);
      }
    }
    _controller.add(_sorted());
  }

  @override
  Future<String?> passwordFor(String id) async => passwords[id];

  @override
  Future<bool> hasPassword(String id) async => passwords.containsKey(id);

  @override
  Future<void> rememberForSession(String id, String password) async =>
      passwords[id] = password;

  @override
  String newId() => 'generated-${_nextId++}';

  void dispose() => _controller.close();
}

extension<T> on Stream<T> {
  /// Emits [first], then everything this stream emits.
  Stream<T> startWith(T first) async* {
    yield first;
    yield* this;
  }
}

/// Builds the SMB session manager a test should use.
typedef SessionFactory = SmbRepository Function(SmbTarget target);

/// Pumps [child] inside a provider scope with fake infrastructure.
///
/// Returns the [FakeServerRepository] so a test can inspect what the screen
/// wrote to it.
Future<FakeServerRepository> pumpApp(
  WidgetTester tester,
  Widget child, {
  List<ServerProfile> profiles = const [],
  FakeServerRepository? repository,
  SessionFactory? sessions,
  Locale locale = const Locale('en'),
  Size surface = const Size(400, 800),
  List<Override> overrides = const [],
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(surface);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final repo = repository ?? FakeServerRepository(profiles: profiles);
  addTearDown(repo.dispose);

  final manager = SmbSessionManager(
    factory: sessions ?? (_) => FakeSmbRepository(),
  );
  addTearDown(manager.dispose);

  // A real GoRouter, not a bare `home:`. The screens call `context.pop` and
  // `context.push`, which assert "No GoRouter found in context" without one.
  // The stub route beneath the screen gives `pop` somewhere to go, so a
  // discard or a save behaves as it does in the app instead of throwing.
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: SizedBox.shrink()),
        routes: [GoRoute(path: 'screen', builder: (context, state) => child)],
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        serverRepositoryProvider.overrideWithValue(repo),
        smbSessionManagerProvider.overrideWithValue(manager),
        listingCacheProvider.overrideWithValue(ListingCache()),
        // Last, so a caller can replace one of the three above as well as
        // add its own.
        ...overrides,
      ],
      child: MaterialApp.router(
        locale: locale,
        routerConfig: router,
        // Section 8 asks for "text scaling to 200 %". Applied here rather
        // than per screen so that every screen can be checked at it, and
        // through `MediaQuery` rather than by scaling the theme, because that
        // is how the platform actually delivers it.
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: child ?? const SizedBox.shrink(),
        ),
        localizationsDelegates: const [
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          // Without this, any non-English locale asserts as soon as a
          // Material text field builds its selection controls -- the same
          // delegate the app itself has to carry. See app.dart.
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppL10n.supportedLocales,
      ),
    ),
  );
  unawaited(router.push('/screen'));
  // Two frames: one to start the push, one long enough to finish its
  // transition. `pumpAndSettle` would be wrong here -- a test that wants to
  // observe a loading state must not wait for the load to complete.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return repo;
}

/// Finds a [PopScope] without naming its type argument.
///
/// `PopScope` is generic and the screens do not write the parameter, so its
/// inferred type is not something a test can spell reliably.
Finder findPopScope() => find.byWidgetPredicate(
  (w) => w.runtimeType.toString().startsWith('PopScope'),
);

/// The [PopScope] in the tree, for asserting on predictive-back behaviour.
PopScope<Object?> popScopeOf(WidgetTester tester) =>
    tester.widgetList(findPopScope()).whereType<PopScope<Object?>>().first;

/// A profile with sensible defaults, so a test names only what it cares about.
ServerProfile aProfile({
  String id = 'p1',
  String displayName = 'Media NAS',
  String host = 'nas.local',
  int port = SmbTarget.defaultPort,
  String? username = 'alice',
  bool useGuest = false,
  int sortOrder = 0,
}) => ServerProfile(
  id: id,
  displayName: displayName,
  host: host,
  port: port,
  username: username,
  useGuest: useGuest,
  sortOrder: sortOrder,
);

// Section 3.4: one pool per (server, share), lazy connect, and a reconnect on
// network change and app resume. The per-session half lives in
// DartSmb2Repository; this covers the part no single session can decide.
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';
import 'package:samba_go/smb/smb_repository.dart';
import 'package:samba_go/smb/smb_session_manager.dart';

/// Counts how often it was built and disconnected.
class CountingRepository extends FakeSmbRepository {
  new();

  int disconnectCalls = 0;

  @override
  Future<void> disconnect() async {
    disconnectCalls++;
    await super.disconnect();
  }
}

/// A [Connectivity] whose change stream the test drives.
class FakeConnectivity implements Connectivity {
  final _controller = StreamController<List<ConnectivityResult>>.broadcast();

  void emit(List<ConnectivityResult> result) => _controller.add(result);

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      _controller.stream;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [
    ConnectivityResult.wifi,
  ];

  void dispose() => _controller.close();
}

SmbTarget target(String share, {String host = 'nas.local', int port = 445}) =>
    SmbTarget(
      host: host,
      share: share,
      port: port,
      username: 'alice',
      password: 'pw',
    );

void main() {
  late List<CountingRepository> built;
  late FakeConnectivity connectivity;
  late SmbSessionManager manager;

  setUp(() {
    built = [];
    connectivity = FakeConnectivity();
    manager = SmbSessionManager(
      factory: (_) {
        final repo = CountingRepository();
        built.add(repo);
        return repo;
      },
      connectivity: connectivity,
    );
  });

  tearDown(() async {
    await manager.dispose();
    connectivity.dispose();
  });

  group('session sharing', () {
    test('builds one session per (server, share)', () {
      manager
        ..sessionFor(target('media'))
        ..sessionFor(target('backup'));
      expect(built, hasLength(2));
      expect(manager.sessionCount, 2);
    });

    test('reuses the session for the same share', () {
      // Two screens browsing one share must not open two pools.
      final first = manager.sessionFor(target('media'));
      final second = manager.sessionFor(target('media'));
      expect(second, same(first));
      expect(built, hasLength(1));
    });

    test('treats the same share on another port as a different session', () {
      manager
        ..sessionFor(target('media'))
        ..sessionFor(target('media', port: 1445));
      expect(built, hasLength(2));
    });

    test('does not connect until the session is used', () {
      // Lazy connect: building the repository must not open a socket.
      final session = manager.sessionFor(target('media'));
      expect(session, isA<CountingRepository>());
      expect(built.single.disconnectCalls, 0);
    });
  });

  group('closing', () {
    test('close disconnects one share and forgets it', () async {
      manager.sessionFor(target('media'));
      await manager.close(target('media'));
      expect(built.single.disconnectCalls, 1);
      expect(manager.sessionCount, 0);
    });

    test('close is harmless for a share with no session', () {
      expect(manager.close(target('media')), completes);
    });

    test('closeServer drops every share of one server only', () async {
      manager
        ..sessionFor(target('media'))
        ..sessionFor(target('backup'))
        ..sessionFor(target('media', host: 'other.local'));
      await manager.closeServer(host: 'nas.local', port: 445);
      expect(manager.sessionCount, 1);
    });

    test('closeServer distinguishes servers by port', () async {
      manager
        ..sessionFor(target('media'))
        ..sessionFor(target('media', port: 1445));
      await manager.closeServer(host: 'nas.local', port: 1445);
      expect(manager.sessionCount, 1);
    });

    test('a failing disconnect does not stop the others closing', () async {
      // Disconnect is best-effort cleanup; one session refusing to go must
      // not leave the rest behind.
      manager =
          SmbSessionManager(
              factory: (t) => t.share == 'bad'
                  ? _ThrowingRepository()
                  : CountingRepository(),
              connectivity: connectivity,
            )
            ..sessionFor(target('bad'))
            ..sessionFor(target('good'));
      await manager.closeAll();
      expect(manager.sessionCount, 0);
    });
  });

  group('network changes', () {
    test('drops sessions when connectivity actually changes', () async {
      // A session that survives a network change is worse than none: its
      // socket is dead but it does not know, so the next request waits out a
      // timeout before failing.
      manager
        ..startWatchingNetwork()
        ..sessionFor(target('media'));
      connectivity.emit([ConnectivityResult.wifi]);
      await pumpEventQueue();
      expect(manager.sessionCount, 1, reason: 'first event is the baseline');

      connectivity.emit([ConnectivityResult.mobile]);
      await pumpEventQueue();
      expect(manager.sessionCount, 0);
      expect(built.single.disconnectCalls, 1);
    });

    test('ignores a repeat of the same connectivity', () async {
      // connectivity_plus re-emits, and tearing down a working browse session
      // under a scrolling user would be a bug with no upside.
      manager
        ..startWatchingNetwork()
        ..sessionFor(target('media'));
      connectivity.emit([ConnectivityResult.wifi]);
      await pumpEventQueue();
      connectivity.emit([ConnectivityResult.wifi]);
      await pumpEventQueue();
      expect(manager.sessionCount, 1);
    });

    test('ignores reordering of the same set of results', () async {
      manager
        ..startWatchingNetwork()
        ..sessionFor(target('media'));
      connectivity.emit([ConnectivityResult.wifi, ConnectivityResult.vpn]);
      await pumpEventQueue();
      connectivity.emit([ConnectivityResult.vpn, ConnectivityResult.wifi]);
      await pumpEventQueue();
      expect(manager.sessionCount, 1);
    });

    test('does not subscribe twice', () async {
      manager
        ..startWatchingNetwork()
        ..startWatchingNetwork()
        ..sessionFor(target('media'));
      connectivity.emit([ConnectivityResult.wifi]);
      await pumpEventQueue();
      connectivity.emit([ConnectivityResult.mobile]);
      await pumpEventQueue();
      expect(built.single.disconnectCalls, 1);
    });
  });

  group('app resume', () {
    test(
      'drops sessions, because a suspended process loses its sockets',
      () async {
        manager.sessionFor(target('media'));
        await manager.onAppResumed();
        expect(manager.sessionCount, 0);
        expect(built.single.disconnectCalls, 1);
      },
    );

    test('is cheap when there are no sessions', () {
      expect(manager.onAppResumed(), completes);
    });
  });

  group('dispose', () {
    test('closes every session', () async {
      manager
        ..sessionFor(target('media'))
        ..sessionFor(target('backup'));
      await manager.dispose();
      expect(manager.sessionCount, 0);
      expect(built.every((r) => r.disconnectCalls == 1), isTrue);
    });

    test('refuses to hand out a session afterwards', () async {
      await manager.dispose();
      expect(() => manager.sessionFor(target('media')), throwsStateError);
    });
  });
}

/// Fails to disconnect, to prove cleanup continues around it.
class _ThrowingRepository extends FakeSmbRepository {
  @override
  Future<void> disconnect() async => throw StateError('nope');
}

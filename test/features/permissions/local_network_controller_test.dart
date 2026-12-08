// Section 6.4's three requirements, as logic: "rationale screen before the
// first connection, a dedicated 'local network permission denied' error, and a
// re-request path", all "gated on SDK/target checks".
//
// The gate is the part worth being careful about. `notRequired` has to mean
// "proceed", because that is what every build before Android 17 and every
// non-Android platform reports -- so a bug that treated it as a denial would
// block every connection on every device in existence today, and would do it
// only in release, since a test with a fake gate would never see it.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/permissions/application/local_network_access.dart';
import 'package:samba_go/features/permissions/application/local_network_controller.dart';
import 'package:samba_go/platform/local_network.g.dart';

/// A gate the test drives.
class FakeGate implements LocalNetworkAccessGate {
  new({this.current = LocalNetworkAccess.notRequired, this.afterRequest});

  /// What [status] reports.
  LocalNetworkAccess current;

  /// What [request] reports, and becomes [current]. Null means unchanged.
  LocalNetworkAccess? afterRequest;

  int statusCalls = 0;
  int requestCalls = 0;
  int settingsCalls = 0;

  /// Whether [openSettings] succeeds.
  bool settingsOpen = true;

  @override
  Future<LocalNetworkAccess> status() async {
    statusCalls++;
    return current;
  }

  @override
  Future<LocalNetworkAccess> request() async {
    requestCalls++;
    final next = afterRequest;
    if (next != null) current = next;
    return current;
  }

  @override
  Future<bool> openSettings() async {
    settingsCalls++;
    return settingsOpen;
  }
}

void main() {
  late FakeGate gate;

  setUp(() {
    gate = FakeGate();
  });

  ProviderContainer containerWith([List<Override> extra = const []]) {
    final container = ProviderContainer(
      overrides: [localNetworkGateProvider.overrideWithValue(gate), ...extra],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('what counts as permission to proceed', () {
    test('granted does', () {
      expect(LocalNetworkController.allows(LocalNetworkAccess.granted), isTrue);
    });

    test('and so does notRequired, which is every device today', () {
      // The one that matters. Below Android 17, and on iOS and desktop, there
      // is nothing to ask for -- so treating this as a denial would block
      // every connection everywhere, and only in release.
      expect(
        LocalNetworkController.allows(LocalNetworkAccess.notRequired),
        isTrue,
      );
    });

    test('denied does not', () {
      expect(LocalNetworkController.allows(LocalNetworkAccess.denied), isFalse);
    });

    test('and nor does a permanent denial', () {
      expect(
        LocalNetworkController.allows(LocalNetworkAccess.permanentlyDenied),
        isFalse,
      );
    });

    test('the two denials are distinct, because they need different words', () {
      // One leads to a request, the other to Settings. Collapsing them would
      // either tell a user to visit Settings they do not need, or offer an
      // "Allow access" button that does nothing at all.
      expect(
        LocalNetworkAccess.denied,
        isNot(LocalNetworkAccess.permanentlyDenied),
      );
    });
  });

  group('the initial state', () {
    test('comes from the platform', () async {
      gate.current = LocalNetworkAccess.denied;
      final container = containerWith();

      final state = await container.read(localNetworkControllerProvider.future);

      expect(state, LocalNetworkAccess.denied);
      expect(gate.statusCalls, 1);
    });

    test('and is notRequired where the permission does not exist', () async {
      final container = containerWith();

      expect(
        await container.read(localNetworkControllerProvider.future),
        LocalNetworkAccess.notRequired,
      );
    });
  });

  group('asking', () {
    test('a grant is reported and stored', () async {
      gate
        ..current = LocalNetworkAccess.denied
        ..afterRequest = LocalNetworkAccess.granted;
      final container = containerWith();
      await container.read(localNetworkControllerProvider.future);

      final result = await container
          .read(localNetworkControllerProvider.notifier)
          .ask();

      expect(result, LocalNetworkAccess.granted);
      expect(
        container.read(localNetworkControllerProvider).value,
        LocalNetworkAccess.granted,
      );
    });

    test('a permanent denial is reported at once', () async {
      // The one case the platform can answer synchronously: no dialog is
      // shown, so there is nothing to wait for.
      gate
        ..current = LocalNetworkAccess.denied
        ..afterRequest = LocalNetworkAccess.permanentlyDenied;
      final container = containerWith();
      await container.read(localNetworkControllerProvider.future);

      final result = await container
          .read(localNetworkControllerProvider.notifier)
          .ask();

      expect(result, LocalNetworkAccess.permanentlyDenied);
    });

    test('a pending dialog still reads as denied', () async {
      // The usual outcome. Pigeon's signature is synchronous, so the Android
      // side fires the dialog and returns the state as-of-now; `refresh` on
      // resume is what sees the grant.
      gate.current = LocalNetworkAccess.denied;
      final container = containerWith();
      await container.read(localNetworkControllerProvider.future);

      expect(
        await container.read(localNetworkControllerProvider.notifier).ask(),
        LocalNetworkAccess.denied,
      );
    });
  });

  group('the re-request path', () {
    test('refresh sees a grant made outside the app', () async {
      // Section 6.4's "re-request path", and the only way a trip to Settings
      // becomes visible: there is no callback for it.
      gate.current = LocalNetworkAccess.permanentlyDenied;
      final container = containerWith();
      await container.read(localNetworkControllerProvider.future);

      gate.current = LocalNetworkAccess.granted;
      await container.read(localNetworkControllerProvider.notifier).refresh();

      expect(
        container.read(localNetworkControllerProvider).value,
        LocalNetworkAccess.granted,
      );
    });

    test('and a revocation made outside the app', () async {
      // The other direction, which happens when a user revokes the permission
      // while the app is backgrounded. Without it the app would keep trying
      // and keep failing with a connection error.
      gate.current = LocalNetworkAccess.granted;
      final container = containerWith();
      await container.read(localNetworkControllerProvider.future);

      gate.current = LocalNetworkAccess.denied;
      await container.read(localNetworkControllerProvider.notifier).refresh();

      expect(
        container.read(localNetworkControllerProvider).value,
        LocalNetworkAccess.denied,
      );
    });

    test('refresh with no change does not rebuild', () async {
      // It runs on every resume. Writing the same value would invalidate
      // every watcher each time the app comes to the front.
      gate.current = LocalNetworkAccess.granted;
      final container = containerWith();
      await container.read(localNetworkControllerProvider.future);
      var rebuilds = 0;
      container.listen(localNetworkControllerProvider, (_, _) => rebuilds++);

      await container.read(localNetworkControllerProvider.notifier).refresh();

      expect(rebuilds, 0);
    });
  });

  group('Settings', () {
    test('is opened on request', () async {
      final container = containerWith();

      final opened = await container
          .read(localNetworkControllerProvider.notifier)
          .openSettings();

      expect(opened, isTrue);
      expect(gate.settingsCalls, 1);
    });

    test('and a failure is reported rather than swallowed', () async {
      // A cut-down build with no Settings activity. The UI writes the path
      // out in words for exactly this case, so it has to know.
      gate.settingsOpen = false;
      final container = containerWith();

      expect(
        await container
            .read(localNetworkControllerProvider.notifier)
            .openSettings(),
        isFalse,
      );
    });
  });

  group('the loopback proxy is unaffected', () {
    test('127.0.0.1 is not the local network', () {
      // Section 6.4 asks to "confirm the loopback proxy is unaffected".
      // Structurally it is: ACCESS_LOCAL_NETWORK governs traffic to other
      // hosts, and the streaming server binds 127.0.0.1 only -- a packet to
      // loopback never leaves the device, so there is no network to reach.
      //
      // The confirmation that matters here is that nothing in the streaming
      // path consults this gate: if it ever did, a denied permission would
      // break playback of a file the app had already downloaded, which has
      // nothing to do with the LAN.
      final sources = [
        'lib/features/playback/application/streaming_host.dart',
        'lib/features/playback/application/streaming_session.dart',
        'lib/features/playback/ui/open_entry_action.dart',
      ].map(File.new);

      for (final source in sources) {
        expect(source.existsSync(), isTrue, reason: source.path);
        expect(
          source.readAsStringSync(),
          isNot(contains('localNetwork')),
          reason: '${source.path} must not gate loopback on a LAN permission',
        );
      }
    });

    test('and the server still binds loopback only', () {
      // The other half of the claim, pinned where a change would be noticed.
      // `local_media_server.dart` is where the bind happens; the files above
      // are the ones that drive it.
      final source = File('lib/streaming/local_media_server.dart')
          .readAsLinesSync()
          // Comments excluded: the file's own documentation says "never
          // `anyIPv4`", and a grep over the whole text finds that sentence.
          // What is being pinned is the code.
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');

      final binds = source
          .split('\n')
          .where((line) => line.contains('HttpServer.bind'))
          .toList();

      expect(binds, hasLength(1));
      expect(binds.single, contains('InternetAddress.loopbackIPv4'));
      expect(source, isNot(contains('anyIPv4')));
      expect(source, isNot(contains('anyIPv6')));
      expect(source, isNot(contains('localNetwork')));
    });
  });

  group('the real gate, where there is no channel', () {
    test('reports notRequired rather than failing', () async {
      // Every build before this one has no such channel, and a missing
      // channel must not stop a user connecting. This is the same decision as
      // `notRequired` meaning "proceed", at the other end of the stack.
      expect(
        await const NoLocalNetworkGate().status(),
        LocalNetworkAccess.notRequired,
      );
      expect(
        await const NoLocalNetworkGate().request(),
        LocalNetworkAccess.notRequired,
      );
    });

    test('and declines to open Settings, since there are none to open', () {
      expect(const NoLocalNetworkGate().openSettings(), completion(isFalse));
    });
  });
}

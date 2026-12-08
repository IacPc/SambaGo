// Section 4.1's discovery: "LAN discovery via mDNS `_smb._tcp` ... Manual
// entry always works; discovery never auto-connects."
//
// Over a fake browser, because the interesting behaviour is not mDNS. It is
// what the app decides: when to stop saying "searching", what to do when a
// browse fails, and that a server appearing after the window still shows. A
// widget test has no multicast, and a real browse on a developer machine
// finds whatever happens to be on that network.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/discovery/application/discovery_controller.dart';
import 'package:samba_go/features/discovery/application/service_browser.dart';
import 'package:samba_go/features/discovery/domain/discovered_server.dart';

/// A browser the test drives.
///
/// It models the one part of the real browser's lifecycle the UI depends on:
/// cancelling the subscription stops the browse, which is what releases the
/// Wi-Fi multicast lock. A fake that ignored `onCancel` would make the lock
/// test pass for the wrong reason.
class FakeBrowser implements ServiceBrowser {
  new() {
    _controller = StreamController<List<DiscoveredServer>>.broadcast(
      onCancel: () => stops++,
    );
  }

  late final StreamController<List<DiscoveredServer>> _controller;

  /// How many times the browse was stopped by a cancel.
  int stops = 0;

  /// How many times [dispose] was called.
  int disposals = 0;

  /// Publishes a snapshot.
  void emit(List<DiscoveredServer> servers) => _controller.add(servers);

  /// Fails the browse.
  void fail(Object error) => _controller.addError(error);

  @override
  Stream<List<DiscoveredServer>> browse() => _controller.stream;

  @override
  Future<void> dispose() async {
    disposals++;
    await _controller.close();
  }
}

void main() {
  late FakeBrowser browser;

  setUp(() {
    browser = FakeBrowser();
  });

  ProviderContainer containerWith([List<Override> extra = const []]) {
    final container = ProviderContainer(
      overrides: [serviceBrowserProvider.overrideWithValue(browser), ...extra],
    );
    addTearDown(container.dispose);
    // A listener, because the controller is autoDispose: without one it is
    // disposed the moment `read` returns, and the next read gets a fresh
    // `idle` instead of what `start` just set. In the app the sheet's own
    // `watch` is this listener.
    container.listen(discoveryControllerProvider, (_, _) {});
    return container;
  }

  DiscoveredServer server(String name, {String? host, int port = 445}) =>
      DiscoveredServer(name: name, host: host ?? '192.168.1.10', port: port);

  group('before anything is found', () {
    test('it starts idle, so a sheet can render before browsing', () {
      final container = containerWith();

      final state = container.read(discoveryControllerProvider);

      expect(state.phase, DiscoveryPhase.idle);
      expect(state.servers, isEmpty);
      expect(state.isSearching, isFalse);
    });

    test('start moves to searching', () {
      final container = containerWith();

      container.read(discoveryControllerProvider.notifier).start();

      final state = container.read(discoveryControllerProvider);
      expect(state.phase, DiscoveryPhase.searching);
      expect(state.isSearching, isTrue);
    });
  });

  group('when servers answer', () {
    test('they are listed', () async {
      final container = containerWith();
      container.read(discoveryControllerProvider.notifier).start();

      browser.emit([server('Living room'), server('Office', host: '10.0.0.4')]);
      await pumpEventQueue();

      final state = container.read(discoveryControllerProvider);
      expect(state.phase, DiscoveryPhase.found);
      expect(state.servers.map((s) => s.name), ['Living room', 'Office']);
    });

    test('the spinner stays, because mDNS has no "that is all"', () async {
      // A server that is switched on a second later should still appear, so
      // the browse is still running and the UI has to say so.
      final container = containerWith();
      container.read(discoveryControllerProvider.notifier).start();

      browser.emit([server('Living room')]);
      await pumpEventQueue();

      expect(container.read(discoveryControllerProvider).isSearching, isTrue);
    });

    test('a later snapshot replaces the list', () async {
      final container = containerWith();
      container.read(discoveryControllerProvider.notifier).start();

      browser.emit([server('Living room')]);
      await pumpEventQueue();
      browser.emit([server('Living room'), server('Office', host: '10.0.0.4')]);
      await pumpEventQueue();

      expect(container.read(discoveryControllerProvider).servers, hasLength(2));
    });

    test('a server going away is removed', () async {
      final container = containerWith();
      container.read(discoveryControllerProvider.notifier).start();
      browser.emit([server('Living room'), server('Office', host: '10.0.0.4')]);
      await pumpEventQueue();

      browser.emit([server('Office', host: '10.0.0.4')]);
      await pumpEventQueue();

      expect(
        container.read(discoveryControllerProvider).servers.single.name,
        'Office',
      );
    });

    test('everything going away returns to searching, not to "none"', () async {
      // The window may still have time left. Saying "no servers answered"
      // while still looking would be wrong, and the user would stop waiting.
      final container = containerWith();
      container.read(discoveryControllerProvider.notifier).start();
      browser.emit([server('Living room')]);
      await pumpEventQueue();

      browser.emit([]);
      await pumpEventQueue();

      expect(
        container.read(discoveryControllerProvider).phase,
        DiscoveryPhase.searching,
      );
    });
  });

  group('when nothing answers', () {
    test('it says so after the window, not immediately', () {
      fakeAsync((async) {
        final container = containerWith();
        container.read(discoveryControllerProvider.notifier).start();

        async.elapse(DiscoveryController.searchWindow - _aMoment);
        expect(
          container.read(discoveryControllerProvider).phase,
          DiscoveryPhase.searching,
        );

        async.elapse(_aMoment * 2);
        expect(
          container.read(discoveryControllerProvider).phase,
          DiscoveryPhase.foundNothing,
        );
      });
    });

    test('and the spinner stops', () {
      fakeAsync((async) {
        final container = containerWith();
        container.read(discoveryControllerProvider.notifier).start();

        async.elapse(DiscoveryController.searchWindow * 2);

        expect(
          container.read(discoveryControllerProvider).isSearching,
          isFalse,
        );
      });
    });

    test('a server found before the window stops the timeout', () {
      fakeAsync((async) {
        final container = containerWith();
        container.read(discoveryControllerProvider.notifier).start();
        browser.emit([server('Living room')]);
        async
          ..flushMicrotasks()
          ..elapse(DiscoveryController.searchWindow * 2);

        // Still "found", not overwritten by the deadline.
        expect(
          container.read(discoveryControllerProvider).phase,
          DiscoveryPhase.found,
        );
        expect(
          container.read(discoveryControllerProvider).servers,
          hasLength(1),
        );
      });
    });

    test('searching again restarts the window', () {
      fakeAsync((async) {
        final container = containerWith();
        final controller = container.read(discoveryControllerProvider.notifier)
          ..start();
        async.elapse(DiscoveryController.searchWindow * 2);
        expect(
          container.read(discoveryControllerProvider).phase,
          DiscoveryPhase.foundNothing,
        );

        controller.start();

        expect(
          container.read(discoveryControllerProvider).phase,
          DiscoveryPhase.searching,
        );
      });
    });
  });

  group('when the browse fails', () {
    test('it reports unavailable rather than throwing', () async {
      // Section 4.1: manual entry always works. A device with no mDNS, or a
      // denied permission, is a missing convenience and not an error.
      final container = containerWith();
      container.read(discoveryControllerProvider.notifier).start();

      browser.fail(StateError('no multicast'));
      await pumpEventQueue();

      expect(
        container.read(discoveryControllerProvider).phase,
        DiscoveryPhase.unavailable,
      );
    });

    test('and lists nothing, rather than a stale result', () async {
      final container = containerWith();
      container.read(discoveryControllerProvider.notifier).start();
      browser.emit([server('Living room')]);
      await pumpEventQueue();

      browser.fail(StateError('the interface went away'));
      await pumpEventQueue();

      expect(container.read(discoveryControllerProvider).servers, isEmpty);
    });
  });

  group('the multicast lock', () {
    test('is released when the provider is disposed', () async {
      // A browse holds a Wi-Fi multicast lock (section 4.1). Holding it for
      // the life of the app would cost battery for a feature the user visits
      // for a few seconds, so the provider is not keepAlive and disposal has
      // to actually stop the browse.
      final container = ProviderContainer(
        overrides: [serviceBrowserProvider.overrideWithValue(browser)],
      );
      container.read(discoveryControllerProvider.notifier).start();

      container.dispose();
      await pumpEventQueue();

      // The subscription is cancelled, which is what stops the browse. The
      // browser object itself is owned by `serviceBrowserProvider` and
      // outlives the sheet on purpose -- constructing one per sheet would
      // re-initialise the platform channel every time.
      expect(browser.stops, 1);
      expect(browser.disposals, 0);
    });

    test('stop ends the browse but keeps what was found', () async {
      final container = containerWith();
      final controller = container.read(discoveryControllerProvider.notifier)
        ..start();
      browser.emit([server('Living room')]);
      await pumpEventQueue();

      controller.stop();

      final state = container.read(discoveryControllerProvider);
      expect(state.isSearching, isFalse);
      expect(state.servers, hasLength(1));
    });

    test('a later arrival is ignored once stopped', () async {
      final container = containerWith();
      container.read(discoveryControllerProvider.notifier)
        ..start()
        ..stop();

      browser.emit([server('Too late')]);
      await pumpEventQueue();

      expect(container.read(discoveryControllerProvider).servers, isEmpty);
    });
  });

  group('DiscoveredServer', () {
    test('a non-default port is flagged, because the form must show it', () {
      expect(server('a').isCustomPort, isFalse);
      expect(server('a', port: 1445).isCustomPort, isTrue);
    });

    test('one NAS on two interfaces is two keys, not one row collapsed', () {
      // Deduplication is on name *and* host: the same box reached two ways is
      // genuinely two addresses, and the user may only be able to use one.
      expect(server('NAS').key, isNot(server('NAS', host: '10.0.0.4').key));
    });

    test('two servers sharing a friendly name stay distinct', () {
      expect(
        server('Synology', host: '192.168.1.2'),
        isNot(server('Synology', host: '192.168.1.3')),
      );
    });

    test('the same server twice is one entry', () {
      expect(server('NAS'), server('NAS'));
      expect(server('NAS').key, server('NAS').key);
    });
  });

  group('NoServiceBrowser', () {
    test('finds nothing, without failing', () async {
      // The platform fallback. "Nothing found" is the honest answer where
      // there is no mDNS; an error would send the user looking for a problem.
      expect(await const NoServiceBrowser().browse().first, isEmpty);
    });
  });
}

const _aMoment = Duration(milliseconds: 100);

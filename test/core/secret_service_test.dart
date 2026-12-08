// The Linux keyring probe, and what the app does without one.
//
// This exists because of a crash, not a hypothetical. On a KDE session with
// `Enabled=false` in kwalletrc there is no `org.freedesktop.secrets` on the
// bus, and saving a server killed the app outright:
//
//     terminate called after throwing an instance of 'LibsecretError'
//
// That is an uncaught C++ exception reaching `std::terminate` inside
// `flutter_secure_storage_linux`. **No Dart try/catch can intercept it**,
// which is the whole reason the app has to ask before it calls rather than
// catch after. These tests pin the asking and the fallback; the throw itself
// belongs to the plugin and cannot be reproduced here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/secret_service.dart';

void main() {
  group('the probe', () {
    test('is always true off Linux, where the question does not arise', () {
      // Android has the Keystore and iOS the Keychain; neither can be absent
      // and neither aborts. Only Linux needs asking, so only Linux pays for
      // a D-Bus round trip at start-up.
      if (Platform.isLinux) return;

      expect(hasSecretService(), completion(isTrue));
    });

    test('answers without throwing, whatever the session looks like', () async {
      // The point of the probe is to keep the app alive, so the probe itself
      // must not be the thing that takes it down. It runs before `runApp`,
      // where an exception is a blank screen rather than a caught error.
      //
      // Both answers are correct here: this suite runs on machines with a
      // keyring and on machines without one.
      expect(await hasSecretService(), isA<bool>());
    });

    test('a running keyring counts', () {
      expect(
        secretServiceAvailable((owned: true, activatable: const <String>[])),
        isTrue,
      );
    });

    test('and so does one that is merely activatable', () {
      // The case that matters on an ordinary GNOME session, and the one a
      // naive `NameHasOwner` check gets wrong: gnome-keyring is D-Bus
      // activated, so nobody owns the name until something asks. Reporting
      // "no keyring" there would silently stop the app saving passwords on a
      // machine perfectly able to save them.
      expect(
        secretServiceAvailable((
          owned: false,
          activatable: const [secretServiceName],
        )),
        isTrue,
      );
    });

    test('an empty bus does not', () {
      expect(
        secretServiceAvailable((owned: false, activatable: const <String>[])),
        isFalse,
      );
    });

    test('and nor does a bus with other services but no keyring', () {
      // The exact shape of this machine's KDE session: kwalletd is
      // activatable, but with `Enabled=false` in kwalletrc nothing claims
      // org.freedesktop.secrets. Matching on a substring, or on any
      // wallet-sounding name, would call this a keyring and crash.
      expect(
        secretServiceAvailable((
          owned: false,
          activatable: const [
            'org.kde.kwalletd6',
            'org.freedesktop.portal.Desktop',
            'org.gnome.keyring.SystemPrompter',
          ],
        )),
        isFalse,
      );
    });

    test(
      'a lookup that throws is treated as no keyring, not a crash',
      () async {
        // The probe runs before `runApp`. An exception here would be a blank
        // window, which is worse than the crash it exists to prevent.
        if (!Platform.isLinux) return;

        expect(
          await hasSecretService(
            lookup: () async => throw StateError('no bus'),
          ),
          isFalse,
        );
      },
    );

    test('names the portable bus name, not a desktop-specific one', () {
      // gnome-keyring, KWallet's compat layer, KeePassXC and the rest all
      // claim this one name. Checking for `org.gnome.keyring` or
      // `org.kde.kwalletd6` instead would report "no keyring" on a session
      // that has a perfectly good one.
      expect(secretServiceName, 'org.freedesktop.secrets');
    });
  });

  group('without a keyring', () {
    const store = UnavailableCredentialStore();

    test('nothing is stored', () async {
      await store.write('p1', 'hunter2');

      expect(await store.read('p1'), isNull);
      expect(await store.has('p1'), isFalse);
    });

    test(
      'and a write does not throw, so saving a server still works',
      () async {
        // The server itself is saved in the database; only the password is
        // lost. Throwing here would turn a missing keyring into "you cannot
        // add a server at all", which is a much worse failure than "you will
        // be asked for the password again".
        await expectLater(store.write('p1', 'hunter2'), completes);
        await expectLater(store.delete('p1'), completes);
      },
    );

    test('it satisfies the same interface as the real store', () {
      // So that swapping it in at start-up is an override and not a special
      // case threaded through the repository.
      expect(store, isA<CredentialStore>());
    });

    test('and it explains itself in words a user can act on', () {
      // Shown in the UI. "Secret Service unavailable" would be true and
      // useless; this names the two things that fix it.
      expect(UnavailableCredentialStore.reason, contains('keyring'));
      expect(UnavailableCredentialStore.reason, contains('KWallet'));
      expect(UnavailableCredentialStore.reason, contains('GNOME Keyring'));
    });

    test('and it never writes the password anywhere, including a log', () {
      // Section 5. The fallback is reached precisely when the platform has
      // nowhere safe to put a credential, so inventing a file -- or leaking
      // one into an exportable log -- would be worse than not saving it.
      final source = File('lib/core/secret_service.dart').readAsStringSync();

      expect(source, isNot(contains(r'$password')));
      expect(source, isNot(contains('File(')));
    });
  });
}

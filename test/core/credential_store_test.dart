// Section 4.1: "passwords only in flutter_secure_storage" and "if decryption
// fails, wipe the entry and ask for the password again; never crash."
//
// That last clause is the one worth testing hardest. Keystore keys are not
// included in Android backups, so a device-to-device transfer or a cloud
// restore brings back ciphertext with no key left to decrypt it -- and every
// read of that entry fails forever until something deletes it.
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/logging.dart';

class MockSecureStorage extends Mock implements FlutterSecureStorage;

void main() {
  late MockSecureStorage storage;
  late SecureCredentialStore store;

  setUpAll(() {
    registerFallbackValue('');
  });

  setUp(() {
    storage = MockSecureStorage();
    store = SecureCredentialStore(storage: storage);
    secretRegistry.clear();
  });

  group('read', () {
    test('returns the stored password', () async {
      when(() => storage.read(key: any(named: 'key')))
          .thenAnswer((_) async => 'hunter2');
      expect(await store.read('profile-1'), 'hunter2');
    });

    test('returns null when there is nothing stored', () async {
      when(() => storage.read(key: any(named: 'key')))
          .thenAnswer((_) async => null);
      expect(await store.read('profile-1'), isNull);
    });

    test('namespaces the key, so another feature cannot collide', () async {
      when(() => storage.read(key: any(named: 'key')))
          .thenAnswer((_) async => 'pw');
      await store.read('profile-1');
      final captured =
          verify(() => storage.read(key: captureAny(named: 'key')))
                  .captured
                  .single
              as String;
      expect(captured, contains('profile-1'));
      expect(captured, isNot('profile-1'));
    });

    test('registers the password for redaction', () async {
      // Section 12 requires a test proving credentials cannot reach the logs.
      // A password *read back* has to be registered too, or the proof only
      // holds for one the user just typed.
      when(() => storage.read(key: any(named: 'key')))
          .thenAnswer((_) async => 'hunter2');
      await store.read('profile-1');
      expect(
        secretRegistry.scrub('password is hunter2'),
        isNot(contains('hunter2')),
      );
    });

    test('does not register an empty password', () async {
      // Registering '' would make the scrubber match everywhere.
      when(() => storage.read(key: any(named: 'key')))
          .thenAnswer((_) async => '');
      await store.read('profile-1');
      expect(secretRegistry.scrub('nothing to hide'), 'nothing to hide');
    });

    group('when the entry cannot be decrypted', () {
      setUp(() {
        when(() => storage.read(key: any(named: 'key')))
            .thenThrow(PlatformException(code: 'BadPaddingException'));
        when(() => storage.delete(key: any(named: 'key')))
            .thenAnswer((_) async {});
      });

      test('returns null instead of throwing', () async {
        expect(await store.read('profile-1'), isNull);
      });

      test('deletes the unreadable entry', () async {
        // The entry is permanently unreadable, so deleting it is the only way
        // out; asking for the password again is the only thing left to offer.
        await store.read('profile-1');
        verify(() => storage.delete(key: any(named: 'key'))).called(1);
      });

      test('deletes only that entry, not every saved password', () async {
        // `resetOnError` defaults to true in the plugin, which erases the
        // whole namespace. One bad entry must not cost the user every
        // password they have saved.
        await store.read('profile-1');
        verifyNever(() => storage.deleteAll());
      });

      test('still does not throw when the cleanup delete also fails', () async {
        when(() => storage.delete(key: any(named: 'key')))
            .thenThrow(PlatformException(code: 'Unavailable'));
        expect(await store.read('profile-1'), isNull);
      });
    });
  });

  group('write', () {
    test('stores the password and registers it for redaction', () async {
      when(
        () => storage.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((_) async {});
      await store.write('profile-1', 'hunter2');
      verify(
        () => storage.write(
          key: any(named: 'key'),
          value: 'hunter2',
        ),
      ).called(1);
      expect(secretRegistry.scrub('hunter2'), isNot(contains('hunter2')));
    });
  });

  group('delete', () {
    test('removes the entry', () async {
      when(() => storage.delete(key: any(named: 'key')))
          .thenAnswer((_) async {});
      await store.delete('profile-1');
      verify(() => storage.delete(key: any(named: 'key'))).called(1);
    });

    test('does not throw when the platform refuses', () async {
      when(() => storage.delete(key: any(named: 'key')))
          .thenThrow(PlatformException(code: 'Unavailable'));
      // Delete is called while saving and while deleting a server; a storage
      // error there must not become a crash in either flow.
      expect(store.delete('profile-1'), completes);
    });
  });

  group('has', () {
    test('reports what the platform says', () async {
      when(() => storage.containsKey(key: any(named: 'key')))
          .thenAnswer((_) async => true);
      expect(await store.has('profile-1'), isTrue);
    });

    test('reports false when the keystore itself errors', () async {
      // "No password saved" is the answer that leads somewhere: it prompts
      // for one.
      when(() => storage.containsKey(key: any(named: 'key')))
          .thenThrow(PlatformException(code: 'Unavailable'));
      expect(await store.has('profile-1'), isFalse);
    });
  });
}

// The Android manifest, asserted against the Dart that depends on it.
//
// Nothing else checks this file. `flutter analyze` does not read it, the
// manifest merger does not know what the app needs, and a missing declaration
// shows up as a service that refuses to start on a device -- which is the one
// place this project cannot test. Writing M2 found exactly that: the
// foreground service the whole transfer queue runs in was never declared,
// because `flutter_foreground_task` declares only its receivers and leaves
// the service to the app.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:xml/xml.dart';

void main() {
  late XmlDocument manifest;

  setUpAll(() {
    manifest = XmlDocument.parse(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
    );
  });

  Iterable<XmlElement> elements(String name) =>
      manifest.findAllElements(name);

  String? attribute(XmlElement element, String name) =>
      element.getAttribute('android:$name');

  group('the transfer foreground service', () {
    test('is declared, under the name the plugin looks up', () {
      final services = elements('service').toList();

      expect(services, hasLength(1));
      expect(
        attribute(services.single, 'name'),
        'com.pravera.flutter_foreground_task.service.ForegroundService',
        reason: 'the plugin resolves its service by this exact class name',
      );
    });

    test('is dataSync, and not also specialUse', () {
      final type = attribute(
        elements('service').single,
        'foregroundServiceType',
      );

      // ADR 0001 reserves specialUse for the streaming proxy, whose sessions
      // must not be cut by the 6 h / 24 h cap dataSync carries. Declaring both
      // on one service would make every transfer claim a type that Play
      // reviews separately.
      expect(type, 'dataSync');
    });

    test('is not exported', () {
      expect(attribute(elements('service').single, 'exported'), 'false');
    });

    test('has the permission its type requires', () {
      // Since Android 14 a foreground service must hold the permission for
      // its declared type, or it cannot start at all.
      expect(
        _permissions(manifest),
        contains('android.permission.FOREGROUND_SERVICE_DATA_SYNC'),
      );
    });
  });

  group('the application class', () {
    test("is the app's own, so service engines get its channels", () {
      // SambaGoApplication registers MediaStorePublisher on every engine the
      // foreground service creates. Reverting this to ${applicationName}
      // would leave a download finishing inside the service with nowhere to
      // publish.
      expect(
        attribute(elements('application').single, 'name'),
        '.SambaGoApplication',
      );
    });
  });

  group('the notification icon', () {
    test('is declared under the name the Dart side asks for', () {
      final names = elements('meta-data')
          .map((e) => attribute(e, 'name'))
          .toList();

      // The plugin resolves the drawable by this meta-data name rather than by
      // resource id, because the service's engine has no access to R.
      expect(
        names,
        contains(TransfersCoordinator.notificationIconMetaDataName),
      );
    });

    test('points at a drawable that exists', () {
      final icon = elements('meta-data').firstWhere(
        (e) =>
            attribute(e, 'name') ==
            TransfersCoordinator.notificationIconMetaDataName,
      );
      final resource = attribute(icon, 'resource');

      expect(resource, startsWith('@drawable/'));
      final name = resource!.substring('@drawable/'.length);
      expect(
        File('android/app/src/main/res/drawable/$name.xml').existsSync(),
        isTrue,
        reason: 'a missing drawable fails the resource link, not a test',
      );
    });
  });

  group("section 6.3's permission checklist", () {
    test('holds every permission the spec lists', () {
      final held = _permissions(manifest);

      for (final required in const [
        'android.permission.INTERNET',
        'android.permission.ACCESS_NETWORK_STATE',
        'android.permission.ACCESS_WIFI_STATE',
        'android.permission.CHANGE_WIFI_MULTICAST_STATE',
        'android.permission.WAKE_LOCK',
        'android.permission.FOREGROUND_SERVICE',
        'android.permission.FOREGROUND_SERVICE_DATA_SYNC',
        'android.permission.FOREGROUND_SERVICE_SPECIAL_USE',
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.WRITE_EXTERNAL_STORAGE',
        'android.permission.ACCESS_LOCAL_NETWORK',
      ]) {
        expect(held, contains(required), reason: required);
      }
    });

    test('caps WRITE_EXTERNAL_STORAGE at 28', () {
      // Section 4.3: from API 29 the MediaStore path is used instead, and
      // leaving the permission uncapped asks newer devices for storage access
      // the app does not use.
      final write = elements('uses-permission').firstWhere(
        (e) =>
            attribute(e, 'name') ==
            'android.permission.WRITE_EXTERNAL_STORAGE',
      );

      expect(attribute(write, 'maxSdkVersion'), '28');
    });
  });

  group('the rest of section 6.3', () {
    test('opts into predictive back', () {
      expect(
        attribute(
          elements('application').single,
          'enableOnBackInvokedCallback',
        ),
        'true',
      );
    });

    test('keeps a network security config and backup rules', () {
      final application = elements('application').single;

      expect(
        attribute(application, 'networkSecurityConfig'),
        '@xml/network_security_config',
      );
      expect(attribute(application, 'dataExtractionRules'), isNotNull);
      expect(attribute(application, 'fullBackupContent'), isNotNull);
    });

    test('declares a FileProvider', () {
      expect(
        elements('provider').map((e) => attribute(e, 'name')),
        contains('androidx.core.content.FileProvider'),
      );
    });
  });
}

/// Every permission the manifest declares.
Set<String> _permissions(XmlDocument manifest) => manifest
    .findAllElements('uses-permission')
    .map((e) => e.getAttribute('android:name'))
    .whereType<String>()
    .toSet();

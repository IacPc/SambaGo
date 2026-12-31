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
import 'package:samba_go/features/transfers/application/background_host.dart';
import 'package:samba_go/features/transfers/application/transfer_job_host.dart';
import 'package:samba_go/features/transfers/application/transfers_coordinator.dart';
import 'package:xml/xml.dart';

void main() {
  late XmlDocument manifest;

  setUpAll(() {
    manifest = XmlDocument.parse(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
    );
  });

  Iterable<XmlElement> elements(String name) => manifest.findAllElements(name);

  String? attribute(XmlElement element, String name) =>
      element.getAttribute('android:$name');

  /// The `<service>` whose `android:name` ends with [suffix].
  XmlElement service(String suffix) => elements('service').firstWhere(
    (e) => attribute(e, 'name')!.endsWith(suffix),
    orElse: () => fail('no <service> named ...$suffix'),
  );

  test('a shared file is never taken for a route to open', () {
    // Flutter's deep linking is on by default, and a share may carry the
    // file as intent data.
    final flag = elements('meta-data').where(
      (e) => attribute(e, 'name') == 'flutter_deeplinking_enabled',
    );

    expect(flag.map((e) => attribute(e, 'value')), ['false']);
  });

  group('the transfer foreground service', () {
    test('is declared, under the name the plugin looks up', () {
      expect(
        attribute(
          service('flutter_foreground_task.service.ForegroundService'),
          'name',
        ),
        'com.pravera.flutter_foreground_task.service.ForegroundService',
        reason: 'the plugin resolves its service by this exact class name',
      );
    });

    test('is dataSync, and not also specialUse', () {
      final type = attribute(
        service('flutter_foreground_task.service.ForegroundService'),
        'foregroundServiceType',
      );

      // ADR 0001 reserves specialUse for the streaming proxy, whose sessions
      // must not be cut by the 6 h / 24 h cap dataSync carries. Declaring both
      // on one service would make every transfer claim a type that Play
      // reviews separately.
      expect(type, 'dataSync');
    });

    test('is not exported', () {
      expect(
        attribute(
          service('flutter_foreground_task.service.ForegroundService'),
          'exported',
        ),
        'false',
      );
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

  group('the streaming foreground service', () {
    test("is declared, as the app's own class", () {
      // Not the plugin's: that one class is already the transfer queue's, and
      // two services needing different types cannot share a declaration.
      expect(attribute(service('.StreamingService'), 'name'), isNotNull);
    });

    test('is specialUse, so a long film is not cut at six hours', () {
      expect(
        attribute(service('.StreamingService'), 'foregroundServiceType'),
        'specialUse',
        reason: 'ADR 0001; dataSync would cap a viewing session at 6 h / 24 h',
      );
    });

    test('is not exported', () {
      expect(attribute(service('.StreamingService'), 'exported'), 'false');
    });

    test('has the permission its type requires', () {
      expect(
        _permissions(manifest),
        contains('android.permission.FOREGROUND_SERVICE_SPECIAL_USE'),
      );
    });

    test('declares the subtype Play reviews it against', () {
      // Without this property a specialUse service is rejected at install
      // time on API 34+, and the only symptom is a service that will not
      // start.
      final property = service('.StreamingService')
          .findElements('property')
          .firstWhere(
            (e) =>
                attribute(e, 'name') ==
                'android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE',
            orElse: () => fail('no PROPERTY_SPECIAL_USE_FGS_SUBTYPE'),
          );

      expect(attribute(property, 'value'), '@string/streaming_fgs_subtype');
    });

    test('that subtype resource exists and explains the use case', () {
      final strings = XmlDocument.parse(
        File('android/app/src/main/res/values/strings.xml').readAsStringSync(),
      );
      final value = strings
          .findAllElements('string')
          .firstWhere(
            (e) => e.getAttribute('name') == 'streaming_fgs_subtype',
            orElse: () => fail('no streaming_fgs_subtype string'),
          )
          .innerText;

      // A reviewer reads this. An empty or placeholder value gets the
      // declaration rejected, which blocks the release rather than the build.
      expect(value.length, greaterThan(80));
      expect(value, contains('127.0.0.1'));
    });

    test('stops when the task is removed', () {
      // The proxy's registry lives in the main isolate. If the app's task is
      // gone, every URL the player still holds would 404, so a notification
      // that outlived it would describe nothing.
      expect(attribute(service('.StreamingService'), 'stopWithTask'), 'true');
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
            attribute(e, 'name') == 'android.permission.WRITE_EXTERNAL_STORAGE',
      );

      expect(attribute(write, 'maxSdkVersion'), '28');
    });
  });

  group("section 4.3's share sheet", () {
    // Found the same way the missing <service> was: nothing in Dart can tell
    // these are absent. The plugin's stream simply stays empty, which looks
    // exactly like nobody having shared anything.
    List<XmlElement> sendFilters() => manifest
        .findAllElements('intent-filter')
        .where(
          (filter) => filter
              .findElements('action')
              .any(
                (action) =>
                    attribute(action, 'name') == 'android.intent.action.SEND' ||
                    attribute(action, 'name') ==
                        'android.intent.action.SEND_MULTIPLE',
              ),
        )
        .toList();

    test('accepts a single shared file and several', () {
      final actions = sendFilters()
          .expand((f) => f.findElements('action'))
          .map((a) => attribute(a, 'name'))
          .toSet();

      expect(actions, contains('android.intent.action.SEND'));
      expect(actions, contains('android.intent.action.SEND_MULTIPLE'));
    });

    test('accepts any type, not only media', () {
      // image/* and video/* would leave a PDF unshareable, which is not a
      // limit a user could work out from the sheet.
      for (final filter in sendFilters()) {
        expect(
          filter.findElements('data').map((d) => attribute(d, 'mimeType')),
          contains('*/*'),
        );
      }
    });

    test('the filters are on the launcher activity', () {
      // On another activity the share would start something with no Flutter
      // engine behind it.
      final activity = elements('activity').single;

      expect(sendFilters(), hasLength(2));
      for (final filter in sendFilters()) {
        expect(filter.parentElement, same(activity));
      }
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

  group('the transfer notification icon', () {
    // Found on a release build, by listing the APK's resources. The job's
    // notification icon was resolved by name with
    // `Resources.getIdentifier`, and the name it was given --
    // `ic_bg_service_small` -- is `flutter_foreground_task`'s own drawable,
    // not this app's, and is in no build of this APK. `getIdentifier`
    // answers 0 for a name it cannot find, the Kotlin fell back to
    // `android.R.drawable.stat_sys_download`, and so every job notification
    // wore Android's generic download arrow while nothing anywhere failed.
    //
    // A name resolved at runtime is invisible to the compiler, to
    // `flutter analyze` and to the manifest merger. This is the one place
    // that can see it, so this is where it is pinned.
    String iconMetaData() {
      final declared = elements('meta-data').firstWhere(
        (e) => attribute(e, 'name')!.endsWith('TRANSFER_NOTIFICATION_ICON'),
        orElse: () => throw StateError('no notification-icon meta-data'),
      );
      return attribute(declared, 'resource')!;
    }

    test('is declared in the manifest as a drawable', () {
      expect(iconMetaData(), startsWith('@drawable/'));
    });

    test('names a drawable this app actually ships', () {
      final name = iconMetaData().substring('@drawable/'.length);
      final candidates = [
        File('android/app/src/main/res/drawable/$name.xml'),
        File('android/app/src/main/res/drawable/$name.png'),
      ];

      expect(
        candidates.any((f) => f.existsSync()),
        isTrue,
        reason:
            'the manifest points at @drawable/$name, which is not in res/ -- '
            'the platform resolves this one, so a wrong name here is a '
            'notification with the wrong icon and no error',
      );
    });

    test('and the name Dart passes down agrees with it', () {
      // Two sources of truth that could drift, and did. The Kotlin prefers
      // the manifest now, but this name is still what it falls back to, and a
      // fallback that cannot resolve is how the bug hid in the first place.
      final fromManifest = iconMetaData().substring('@drawable/'.length);
      final host = TransferJobHostAdapter(
        gate: const NoTransferJobGate(),
        fallback: _NoHost(),
        entryPoint: _unusedEntryPoint,
        isAndroid: false,
      );

      expect(host.notificationIconName, fromManifest);
    });
  });
}

/// A fallback the icon test never starts; the host just has to exist.
class _NoHost implements BackgroundHost {
  @override
  String get describe => 'none';

  @override
  BackgroundHostPlacement get placement =>
      BackgroundHostPlacement.thisIsolate;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} is not used here');
}

@pragma('vm:entry-point')
void _unusedEntryPoint() {}

/// Every permission the manifest declares.
Set<String> _permissions(XmlDocument manifest) => manifest
    .findAllElements('uses-permission')
    .map((e) => e.getAttribute('android:name'))
    .whereType<String>()
    .toSet();

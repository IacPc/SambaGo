// Stubs for the platform channels the transfer code reaches for.
//
// `flutter test` runs with no platform behind any channel, so a call to
// path_provider or permission_handler throws "No implementation found". These
// install handlers that answer the way a device would, which is what lets the
// real resolver, runtime and coordinator be tested rather than mocked out.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/features/transfers/application/upload_source.dart';

/// Points every path_provider directory at a temporary one.
///
/// Returns the directory, so a test can look at what was written there. It is
/// removed on tear-down.
Directory stubPathProvider() {
  final root = Directory.systemTemp.createTempSync('sambago_paths');
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        // Every directory the app asks for lands under one root, so a test can
        // assert that a download went where the resolver said it would.
        return switch (call.method) {
          'getApplicationSupportDirectory' => _sub(root, 'support'),
          'getApplicationDocumentsDirectory' => _sub(root, 'documents'),
          'getApplicationCacheDirectory' => _sub(root, 'cache'),
          'getTemporaryDirectory' => _sub(root, 'temp'),
          'getDownloadsDirectory' => _sub(root, 'downloads'),
          _ => null,
        };
      });

  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  return root;
}

String _sub(Directory root, String name) {
  final dir = Directory('${root.path}/$name');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  return dir.path;
}

/// An [UploadSource] for tests, staging into [directory].
///
/// The real [PlatformUploadSource]: its `content://` branch is the only part
/// that touches a platform channel, and a test handing it a local path never
/// reaches that branch. A fake here would test the fake.
UploadSource stubUploadSource(Directory directory) =>
    PlatformUploadSource(stagingDirectory: directory);

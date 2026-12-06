import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/licenses.dart';

void main() {
  // Needed because the licence texts are loaded from the asset bundle.
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every declared licence asset is actually shipped and non-empty',
    () async {
      // A missing asset would only show up when a user opened the licence page,
      // which is exactly where a missing licence must not be discovered.
      registerNativeLicenses();
      final entries = await LicenseRegistry.licenses.toList();
      final ours = entries
          .where(
            (e) => e.packages.any(
              (p) => p == 'libsmb2' || p == 'OpenSSL (libcrypto)',
            ),
          )
          .toList();

      expect(
        ours,
        hasLength(nativeLicenseAssets.length),
        reason: 'expected one entry per declared asset',
      );
      for (final entry in ours) {
        final text = entry.paragraphs.map((p) => p.text).join('\n');
        expect(text.trim(), isNotEmpty);
      }
    },
  );

  test('the LGPL text is the real one, not a placeholder', () async {
    registerNativeLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final lgpl = entries.firstWhere((e) => e.packages.contains('libsmb2'));
    final text = lgpl.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('GNU LESSER GENERAL PUBLIC LICENSE'));
    expect(text, contains('Version 2.1, February 1999'));
    // Section 6 is the clause that makes dynamic linking sufficient, so its
    // presence is what the bundled text has to carry.
    expect(text, contains('combine or link a "work that uses the Library"'));
  });

  test('the notice names libsmb2, OpenSSL and where the source is', () async {
    registerNativeLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final notice = entries.lastWhere((e) => e.packages.length == 2);
    final text = notice.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('libsmb2'));
    expect(text, contains('OpenSSL'));
    // The LGPL requires that the corresponding source be identified.
    expect(text, contains('libsmb2-scripts'));
    expect(text, contains('github.com/sahlberg/libsmb2'));
  });
}

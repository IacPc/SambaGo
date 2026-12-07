// Section 3.5: every native binary SambaGo ships needs its licence in front
// of the user, with the corresponding source identified.
//
// Nothing else checks this. A missing asset shows up only when a user opens
// the licence page, which is exactly where a missing licence must not be
// discovered -- and shipping a *truncated* licence would be worse than
// shipping none, so each text is checked for the clause it exists to carry.
//
// Two sets of binaries are covered: libsmb2 and OpenSSL, bundled by
// `dart_smb2` under LGPL-2.1; and libmpv and FFmpeg, bundled by `media_kit`
// under LGPLv3 (its own package is MIT and ships no text for them).
import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/core/licenses.dart';

void main() {
  // Needed because the licence texts are loaded from the asset bundle.
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> texts;

  // `setUpAll`, not `setUp`: `LicenseRegistry.addLicense` appends a
  // *collector*, and the registry is global process state. Registering once
  // per test would yield every text once per test, so by the third test every
  // marker would match three entries.
  setUpAll(() async {
    registerNativeLicenses();
    final declared = nativeLicenseAssets.values.expand((p) => p).toSet();
    final entries = await LicenseRegistry.licenses.toList();
    texts = entries
        .where((e) => e.packages.any(declared.contains))
        .map((e) => e.paragraphs.map((p) => p.text).join('\n'))
        .toList();
  });

  /// The one registered text containing [marker].
  ///
  /// Identified by content rather than by asset path, because two assets can
  /// name the same packages -- the LGPLv3 and GPLv3 texts both cover libmpv
  /// and FFmpeg -- so the package list does not identify an entry.
  String withText(String marker) {
    final found = texts.where((t) => t.contains(marker)).toList();
    if (found.length != 1) {
      fail(
        'expected exactly one registered text containing "$marker", '
        'found ${found.length}',
      );
    }
    return found.single;
  }

  test('every declared licence asset is shipped and non-empty', () {
    expect(
      texts,
      hasLength(nativeLicenseAssets.length),
      reason: 'expected one entry per declared asset',
    );
    for (final text in texts) {
      expect(text.trim(), isNotEmpty);
    }
  });

  group('libsmb2 and OpenSSL, from dart_smb2', () {
    test('the LGPL 2.1 text is the real one, not a placeholder', () {
      final text = withText('Version 2.1, February 1999');

      expect(text, contains('GNU LESSER GENERAL PUBLIC LICENSE'));
      // Section 6 is the clause that makes dynamic linking sufficient, so its
      // presence is what the bundled text has to carry.
      expect(text, contains('combine or link a "work that uses the Library"'));
    });

    test('the notice names both, and where the source is', () {
      final text = withText('libsmb2-scripts');

      expect(text, contains('libsmb2'));
      expect(text, contains('OpenSSL'));
      // The LGPL requires that the corresponding source be identified.
      expect(text, contains('github.com/sahlberg/libsmb2'));
    });
  });

  group('libmpv and FFmpeg, from media_kit', () {
    test('the LGPL 3 text is the real one', () {
      // Identified by "Combined Works": LGPLv3 section 4, the clause a
      // dynamically loaded `.so` satisfies, and a heading that appears in
      // neither the LGPL 2.1 nor the GPL 3 text.
      final text = withText('Combined Works');

      expect(text, contains('GNU LESSER GENERAL PUBLIC LICENSE'));
      expect(text, contains('Version 3, 29 June 2007'));
    });

    test('the GPL 3 text is shipped too, because LGPLv3 needs it', () {
      // LGPLv3 is not self-contained: it "incorporates the terms and
      // conditions of version 3 of the GNU General Public License". Shipping
      // only the LGPL would leave the user without the terms it refers to.
      // "GNU GENERAL PUBLIC LICENSE" without LESSER: the LGPLv3 text refers
      // to the GPL in mixed case and never carries that heading.
      final text = withText('GNU GENERAL PUBLIC LICENSE');

      expect(text, contains('Version 3, 29 June 2007'));
      expect(text, contains('Corresponding Source'));
      expect(text, isNot(contains('LESSER')));
    });

    test('the notice records how the licence was determined', () {
      // Not by citation: by reading the configure string out of the shipped
      // binary. A GPL build of FFmpeg would make SambaGo itself GPL, so the
      // evidence belongs where a reader can re-run it.
      final text = withText('--enable-version3');

      expect(text, contains('libmpv'));
      expect(text, contains('FFmpeg'));
      expect(text, contains('--disable-gpl'));
      expect(text, contains('github.com/media-kit/media-kit'));
    });

    test('it does not claim a GPL or a nonfree build', () {
      final text = withText('--enable-version3');

      expect(text, isNot(contains('--enable-gpl ')));
      expect(text, isNot(contains('--enable-nonfree ')));
    });
  });

  test('the LGPL 2.1 and LGPL 3 texts are distinct documents', () {
    // Shipping the same file twice under two names would satisfy every test
    // above that checks for a heading, and would leave one of the two sets of
    // binaries without its actual licence.
    expect(
      withText('Version 2.1, February 1999'),
      isNot(withText('Combined Works')),
    );
  });
}

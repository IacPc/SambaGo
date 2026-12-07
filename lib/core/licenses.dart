/// Registers the licences of the native code SambaGo bundles.
///
/// `dart_smb2` is BSD-3-Clause, which Flutter's own licence page picks up from
/// the package. The binaries it bundles are not covered by that: the package's
/// NOTICE states plainly that Flutter's licence page lists neither libsmb2 nor
/// OpenSSL, and that an app distributing them must include the LGPL-2.1 text,
/// OpenSSL's Apache-2.0 text and the notice itself, and point at the
/// corresponding source.
///
/// LGPL-2.1 section 6 is the operative part: a work using the library may be
/// distributed under terms of our choosing provided the user can replace the
/// library with a modified version. libsmb2 arrives as a dynamically loaded
/// framework on iOS and macOS and a `.so` on Android and Linux
/// (`linkMode: DynamicLoadingBundled`), and `dart_smb2`'s
/// `hooks.user_defines` substitutes a different build at compile time -- so
/// both the dynamic-linking and the relinking conditions are met.
///
/// The full licence texts are too long to inline, and shipping a truncated
/// licence would be worse than useless. They are loaded from assets declared
/// in `pubspec.yaml`; [registerNativeLicenses] is what puts them in front of
/// the user.
library;

import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;

/// The asset paths of the licence texts shipped with the app.
///
/// Each entry maps the packages a text covers to the asset holding it. The
/// package names are what appear as headings on the licence page.
const Map<String, List<String>> nativeLicenseAssets = <String, List<String>>{
  'assets/licenses/LICENCE-LGPL-2.1.txt': <String>['libsmb2'],
  'assets/licenses/LICENSE-OpenSSL.txt': <String>['OpenSSL (libcrypto)'],
  'assets/licenses/NOTICE-dart_smb2.txt': <String>[
    'libsmb2',
    'OpenSSL (libcrypto)',
  ],
  // media_kit's own package is MIT and ships no text for the libraries it
  // bundles -- the same gap dart_smb2's NOTICE warns about. Section 3.5
  // requires the check be made for every native binary shipped, and it was:
  // the configure string read out of the shipped `libmpv.so` says
  // `--disable-gpl --enable-version3`, so LGPLv3 applies and the GPLv3 text
  // it incorporates by reference is needed too.
  'assets/licenses/LICENCE-LGPL-3.0.txt': <String>['libmpv', 'FFmpeg'],
  'assets/licenses/LICENCE-GPL-3.0.txt': <String>['libmpv', 'FFmpeg'],
  'assets/licenses/NOTICE-media_kit.txt': <String>['libmpv', 'FFmpeg'],
};

/// Adds the bundled native libraries' licences to Flutter's licence registry,
/// so `showLicensePage` lists them.
///
/// Call once during startup. The registry takes a lazy stream, so nothing is
/// read from disk unless the user actually opens the licence page.
void registerNativeLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final entry in nativeLicenseAssets.entries) {
      final text = await rootBundle.loadString(entry.key);
      yield LicenseEntryWithLineBreaks(entry.value, text);
    }
  });
}

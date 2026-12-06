# Bundled native-library licences

These are shipped in the app and shown on its licence page by
`lib/core/licenses.dart`. The `dart_smb2` NOTICE requires it: Flutter's own
licence page lists neither libsmb2 nor OpenSSL, so an app distributing them
has to add the texts and point at the corresponding source.

| File | What it covers | Where it came from |
| --- | --- | --- |
| `LICENCE-LGPL-2.1.txt` | libsmb2 | GNU LGPL 2.1, February 1999, verbatim (`/usr/share/licenses/audit-libs/lgpl-2.1.txt`; 502 lines, checked against two other system copies) |
| `LICENSE-OpenSSL.txt` | OpenSSL's libcrypto, linked statically into libsmb2 from r11 | Apache License 2.0, January 2004, verbatim (`/usr/share/licenses/kf6-karchive/Apache-2.0.txt`; 1581 words, matching two other system copies) |
| `NOTICE-dart_smb2.txt` | both, plus the source pointers | Copied verbatim from `dart_smb2` 0.5.2's own `NOTICE` |

The NOTICE names the `libsmb2-rN` release each binary comes from and the
libsmb2-scripts commit it was built from, which is the corresponding source
the LGPL requires be identified. Keep it in step with the pinned `dart_smb2`
version: a different release means a different source commit.

These are the standard licence texts, not copies pulled from the release
archive. They are the same licences; if the release's own `COPYING` and
`LICENCE-LGPL-2.1.txt` are ever needed verbatim, they can be taken from the
release that `dart_smb2`'s build hook downloads.

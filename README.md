# SambaGo

An SMB2/3 client for Android and iOS, built with Flutter. Browse network
shares, transfer files, and play media in whatever player you already have --
without your password ever leaving the app.

> **Status: M0 (foundations) in progress.** The SMB layer, the streaming proxy
> and the Android build configuration exist and are tested. There is no user
> interface yet beyond a status page. See
> [docs/reports/M0.md](docs/reports/M0.md) for exactly what is done, what is
> measured, and what is still unverified.

## What it does

- **Browse** SMB shares with signing on by default, SMB1 refused outright, and
  an error message that tells you which of "wrong password", "no such share",
  "host unreachable" and "guest refused" actually happened.
- **Transfer** files in either direction, with resume, conflict handling and a
  foreground service that checkpoints its queue rather than losing it.
- **Stream** video and audio to VLC, MX Player or the system player through a
  loopback HTTP server that speaks RFC 9110 ranges. Seeking works; the file is
  never downloaded first; the player never sees your credentials.

## Security

The rules the code is held to, from section 5 of the specification:

- Credentials live in the Keychain or the Android Keystore. Never in logs,
  never in preferences, never in a crash report, never in a URL or an intent.
- Secure storage is excluded from Android cloud backup *and* device-to-device
  transfer, because the Keystore key is not backed up -- restored ciphertext
  would be undecryptable, so carrying it over would only produce something
  that looks like a saved password.
- The streaming server binds to `127.0.0.1` only, on a random port, behind a
  128-bit token regenerated every time it starts. An unknown token gets a 404,
  not a 403.
- Cleartext HTTP is permitted for `127.0.0.1` and `localhost` and nothing else.
- No analytics. No trackers. Diagnostics are exported by you, redacted, when
  you ask for them.

The last point is enforced rather than promised:
`test/core/logging_redaction_test.dart` asserts that a registered password
cannot reach the log in any of the four shapes it has been seen to leak in,
and that a streaming token cannot either.

## Getting set up

Requires **Flutter 3.50.0 or later** (Dart 3.14). Earlier SDKs cannot build
this project at all -- `dart_smb2` needs 3.47+, and six other dependencies
need Dart 3.12 to 3.14.

```bash
flutter pub get
flutter analyze      # expected: No issues found!
flutter test         # expected: all tests passed
```

Android builds need a JDK 21 and Gradle 9.5. If `flutter build apk` complains
about `JAVA_HOME`, point Flutter at Android Studio's bundled JDK:

```bash
flutter config --jdk-dir=/path/to/android-studio/jbr
```

## The test server

Integration tests and the M0 validation spike need a real Samba server. One is
defined in `test_server/`, as two containers: a main server on port **1445**
with guest, authenticated and encryption-required shares, and a second on
**1446** with signing mandatory -- because Samba's `server signing` is a
global setting, so one server cannot offer both.

```bash
sudo systemctl start docker     # if it is not already running
./test_server/up.sh             # builds, seeds and starts both servers
```

`up.sh` also generates the dataset from section 10.3 of the spec: names with
accents in both NFC and NFD, emoji, spaces, `#`, `%` and an illegal `?`; a
10,000-file directory; a 5 GiB sparse file with a marker in its final 16 bytes;
MP4s with the `moov` atom at either end; an MKV with `.srt` sidecars in three
languages; and a JPEG with an embedded EXIF thumbnail. Everything is generated
locally with ffmpeg, exiftool and PIL -- nothing is downloaded.

From the Android emulator the host is `10.0.2.2`, not `127.0.0.1`.

```bash
./test_server/down.sh           # stop
./test_server/down.sh --purge   # stop and delete the dataset
```

Tests that need the server skip themselves cleanly when it is not running.

## Validating the SMB library

```bash
dart run tool/m0_spike.dart              # the full matrix
dart run tool/m0_spike.dart --quick      # skip the 5 GiB and throughput checks
dart run tool/m0_spike.dart --only signing
```

It prints a pass/fail table and a verdict. This is the check M0 is gated on:
whether `dart_smb2` really does signing, encryption, guest access, 64-bit
offsets, Unicode and the error mappings against a real server.

## Checking 16 KB page alignment

Android 15+ devices may use 16 KB memory pages, and a `.so` aligned to the old
4 KB default will not load. The libsmb2 binaries come from `dart_smb2`, so
their alignment is somebody else's build flags:

```bash
flutter build apk --release
tool/check_16kb_alignment.sh
```

Three independent checks -- zip offset, ELF `p_align`, and uncompressed
packaging. Exits non-zero on failure, so CI can gate on it. See
[ADR 0005](docs/decisions/0005-16kb-alignment.md).

## How the code is arranged

```
lib/
  core/        Result/Failure, redacted logging, MIME mapping
  smb/         SmbRepository (the seam), its dart_smb2 implementation,
               an in-memory fake, paths, errors, cancellation
  streaming/   The loopback range server, range parsing, token registry,
               chunk cache, subtitle matching
  app/         Theme and app shell
```

The one rule worth knowing: **`lib/smb/dart_smb2_repository.dart` is the only
file that imports `dart_smb2`.** Everything else talks to the `SmbRepository`
interface, which also has an in-memory implementation that the streaming tests
use. Replacing the SMB library means rewriting one file.

## Documentation

- [docs/decisions/](docs/decisions/) -- architecture decision records, each
  one explaining a choice that is not obvious from the code.
- [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) -- what SambaGo does not do,
  and which items are deliberate versus blocked.
- [docs/reports/](docs/reports/) -- a report per milestone: what was built,
  what was measured, what deviated.

## Licence

libsmb2, reached through `dart_smb2`, is LGPL-2.1 and is dynamically linked.
See [ADR 0002](docs/decisions/0002-smb-library.md).

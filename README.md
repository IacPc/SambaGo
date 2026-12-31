# SambaGo

An SMB2/3 client for Android and iOS, built with Flutter. Browse network
shares, transfer files, and play media in whatever player you already have --
without your password ever leaving the app.

> **Status: M5 complete**, and with it every milestone in the plan. You can
> save servers, browse shares, download and upload files through one persistent
> queue that resumes downloads and runs in an Android foreground service,
> create, rename and delete on the share, and open a file: a video or audio
> file streams to your own player over loopback with its sidecar subtitles and
> resumes where you stopped, an image opens a viewer that swipes through the
> folder, and anything else is fetched to an LRU cache and handed to whichever
> app opens its type. Servers on the network are offered by mDNS, image folders
> show thumbnails from the photo's EXIF head, settings and a redacted
> diagnostics export are in place, and the app is audited against section 8's
> accessibility requirements.
>
> §6.2's stretch is in too, built as a chain rather than a migration: on
> Android 14 and later a transfer runs as a user-initiated data transfer job,
> exempt from the 6 h / 24 h cap, and falls back to the foreground service on
> older devices and whenever the scheduler refuses.
>
> **One device run, and no iOS code compiled.** On 2026-12-08 the transfer job
> moved a file on a Realme phone running Android 16
> ([the report](docs/reports/device-verification.md)). Everything else is
> written and unverified on hardware -- in particular the foreground service,
> the external-player handoff, the in-app player's decoding, mDNS on a real
> network, the Android 17 permission flow and every line of Swift. No
> screen reader has read the app aloud. See
> [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) and the checklist below. The
> per-milestone reports in [docs/reports/](docs/reports/) say exactly what is
> done, what is measured, and what is still unverified.

## What it does

- **Browse** SMB shares with signing on by default, SMB1 refused outright, and
  an error message that tells you which of "wrong password", "no such share",
  "host unreachable" and "guest refused" actually happened.
- **Transfer** files through one persistent queue that survives the process
  being killed: it resumes from the byte offset, parks itself when the network
  goes away, runs in an Android foreground service so swiping the app away
  does not stop it, and checkpoints rather than losing its place when the
  platform takes the service back. Downloads land in the phone's Downloads
  folder. **Download acts on files, not folders:** a folder shows a "not
  supported" message, and the app has no copy or move on the share -- see [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md).
- **Upload** from the file picker, from the system share sheet, or from any app
  that hands over a `content://` URI -- through that same queue. A name that is
  already taken stops the item and asks: replace, keep both, or skip, with
  "apply to all"; the answer survives the app being killed. Uploads do not
  resume, and
  [ADR 0014](docs/decisions/0014-uploads-do-not-resume.md) says why.
- **Change what is on the share**: create a folder, rename, and delete -- one
  entry or a multi-selection, with a confirmation before anything goes.
- **Stream** video and audio to VLC, MX Player or the system player through a
  loopback HTTP server that speaks RFC 9110 ranges. Seeking works; the file is
  never downloaded first; the player never sees your credentials. Sidecar
  subtitles next to the file are published alongside it and passed as external
  tracks, and the position the player reports on exit is remembered, so
  reopening the file offers to resume.
- **Play in the app** when no external player will take the file, behind a
  `PlayerBackend` interface with libmpv behind that -- so MKV, HEVC, AC-3 and
  DTS work on devices whose own decoders refuse them. A file nothing can decode
  says so rather than pretending.
- **View images** in a viewer that swipes through the folder, pinch-zooms, and
  fetches the neighbour before you reach it.
- **Find servers** on the LAN over mDNS. Tapping one fills in the add-server
  form; nothing connects until you say so, and typing an address by hand always
  works -- including when the network blocks mDNS.
- **See thumbnails** in image folders, taken from the photo's embedded EXIF
  thumbnail when it has one, which costs 128 KiB rather than the whole file.
  Off on metered networks by default, cancelled when a tile scrolls away, and
  cached on disk keyed on the file's size and modification time, so replacing
  a photo replaces its picture.
- **Open anything else** in whichever app handles its type, fetched first to an
  LRU cache with a 500 MB cap, because a gallery or document app will not take
  an `http` URL. "Clear cache" is on the home screen's menu.
- **Set it up the way you want**: eleven preferences, each read by something --
  the cache cap, whether hidden files show, how many transfers run at once
  (read inside the service isolate, which has no providers), what tapping a
  media file does, and verbose logging. A diagnostics export writes the device,
  the app version, the settings and the recent log, with hostnames, usernames,
  paths and tokens redacted before anything leaves the app.
- **Keep going past six hours.** On Android 14 and later a transfer runs as a
  user-initiated data transfer job, which is exempt from the 6 h / 24 h cap a
  `dataSync` foreground service carries, so a large library copies in one go.
  Older devices, and any device where the scheduler refuses, use the
  foreground service instead; neither has run on real hardware yet.
- **Work with a screen reader.** Every tappable control carries a label, touch
  targets clear 48 dp (and iOS's 44), the theme's text colours clear WCAG AA in
  light and dark, and no screen overflows at 200 % text on a 320 by 568 phone.
  Audited by 56 tests; what they cannot check is in
  [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md).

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

## Running it on Linux

Not a supported target — the spec is Android and iOS — but the desktop build
works and is handy for development, because the SMB core is the same
`libsmb2` the integration tests already use.

```bash
# Fedora; the equivalents elsewhere are libsecret, jsoncpp and libmpv.
sudo dnf install -y libsecret-devel jsoncpp-devel mpv-devel

flutter config --enable-linux-desktop
flutter run -d linux
```

Point it at the test server below with host `127.0.0.1` and port **1445**
(not 445 — the containers publish on an unprivileged port).

Passwords are only saved if a keyring is running. Without one the app says so
in the log and asks each time; see
[ADR 0025](docs/decisions/0025-linux-desktop.md) and
[KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) for why it does not fall back to
a file. On KDE, check `Enabled` in `~/.config/kwalletrc`.

## The test server

Integration tests and the M0 validation spike need a real Samba server. One is
defined in `test_server/`, as two containers: a main server on port **1445**
with guest, authenticated and encryption-required shares, and a second on
**1446** with signing mandatory -- because Samba's `server signing` is a
global setting, so one server cannot offer both.

```bash
./test_server/up.sh             # builds, seeds and starts both servers
```

`up.sh` finds a container engine itself: a Docker daemon if one is running,
otherwise a rootless Podman, starting `podman.socket` if it has to. Neither
needs `sudo`. It stops anything already running before it reseeds, so running
it twice is safe.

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

Tests that need the server **fail** when it is not running, and say how to
start it; a skip is indistinguishable from "nothing ran", which is how they
once went three milestones unexecuted (`test/integration/matrix.dart`). To
leave them out on purpose, run `flutter test --exclude-tags integration`. With
the matrix up, `dart run tool/check_integration_count.dart` runs them and
prints how many passed, failed and skipped; it fails below the expected 61, or
if any is skipped.

## Validating the SMB library

```bash
dart run tool/m0_spike.dart              # the full matrix
dart run tool/m0_spike.dart --quick      # skip the 5 GiB and throughput checks
dart run tool/m0_spike.dart --only signing
```

It prints a pass/fail table and a verdict. This is the check M0 is gated on:
whether `dart_smb2` really does signing, encryption, guest access, 64-bit
offsets, Unicode and the error mappings against a real server.

## Regenerating code

Three generators run over this project. After editing a freezed model, a
Riverpod provider or a drift table:

```bash
dart run build_runner build
```

After editing an ARB file:

```bash
flutter gen-l10n
```

After editing a Pigeon definition in `pigeons/`:

```bash
dart run pigeon --input pigeons/media_store.dart
```

The generated files are committed, so a clean checkout builds without running
any of these.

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
  app/         App shell, router, theme, the dependency graph
  core/        Result/Failure, redacted logging, MIME mapping, formatters,
               the drift database, the credential store
  smb/         SmbRepository (the seam), its dart_smb2 implementation,
               an in-memory fake, paths, errors, cancellation
  streaming/   The loopback range server, range parsing, token registry,
               chunk cache, subtitle matching
  platform/    Pigeon channels, and the app's own interfaces in front of them
  features/
    servers/   Saved servers: the form, the list, the connection test
    browser/   Shares and directories, sorting, filtering, the listing cache,
               multi-select, and create / rename / delete
    transfers/ The queue, its state machine, the download and upload
               engines, the background host, and where a finished file is
               published
    transfers_ui/  The transfer screen, its rows, the app-bar indicator, the
               conflict dialog, and the two ways an upload starts
  l10n/        ARB files (en, it) and the generated localisations
```

Two rules worth knowing:

- **`lib/smb/dart_smb2_repository.dart` is the only file that imports
  `dart_smb2`.** Everything else talks to the `SmbRepository` interface, which
  also has an in-memory implementation that the streaming tests use. Replacing
  the SMB library means rewriting one file.
- **The UI never holds a `TransferQueue`.** On Android that queue usually
  lives in the foreground service's own Flutter engine, so feature code goes
  through `TransfersCoordinator` and cannot tell where it is. See
  [ADR 0011](docs/decisions/0011-transfer-background-host.md).
- **No file bytes cross a platform channel.** Native code is given paths and
  URIs and copies file-to-stream itself, in both directions. A `content://`
  upload is copied into staging natively first, because there is no path to
  read.

## Manual QA checklist

Section 10.5's matrix. Everything here needs hardware, another vendor's
server, or a store build, which is why it is a checklist rather than a test
suite -- see [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) for what that leaves
unverified today.

Tick a row only when it was run on a real device against a real server. The
automated suite covers the logic underneath each of these; what it cannot
cover is the device, the vendor and the network.

### Servers

| Server | Browse | Download | Upload | Stream | Notes |
| --- | --- | --- | --- | --- | --- |
| Windows 11 24H2 Pro (signing required, guest blocked) | ☐ | ☐ | ☐ | ☐ | The default configuration most users have |
| Synology DSM | ☐ | ☐ | ☐ | ☐ | |
| QNAP QTS | ☐ | ☐ | ☐ | ☐ | |
| TrueNAS SCALE | ☐ | ☐ | ☐ | ☐ | |
| Linux Samba 4.x | ☐ | ☐ | ☐ | ☐ | Covered in CI by the Docker matrix |
| macOS file sharing | ☐ | ☐ | ☐ | ☐ | |

### Players

| Player | First frame | Seek | Subtitles | Resume on exit |
| --- | --- | --- | --- | --- |
| VLC for Android | ☐ | ☐ | ☐ | ☐ |
| MX Player | ☐ | ☐ | ☐ | ☐ |
| mpv-android | ☐ | ☐ | ☐ | ☐ |
| The device default | ☐ | ☐ | ☐ | ☐ |
| The in-app player | ☐ | ☐ | ☐ | ☐ |

### Scenarios

- ☐ **Seek-heavy playback.** Scrub back and forth for two minutes; the stream
  should not stall or restart from zero.
- ☐ **4K HEVC**, in an external player and in the in-app one.
- ☐ **Airplane mode mid-transfer.** The item parks rather than failing, and
  resumes from its offset when the network returns.
- ☐ **Wi-Fi to mobile data and back** during a transfer.
- ☐ **Rotation during a transfer**, with the progress unaffected.
- ☐ **Swiping the app away during a transfer.** The foreground service keeps
  going; the notification stays accurate.
- ☐ **Low storage.** A download that cannot finish says so and does not leave
  a `.part` file behind.
- ☐ **A transfer longer than six hours**, on Android 14+, to confirm the
  user-initiated job's quota exemption. (The notification does not duplicate
  itself as progress updates: checked on a device on 2026-12-08,
  [ADR 0028](docs/decisions/0028-a-jobs-notification-is-one-notification.md).)
- ☐ **The same transfer on Android 13 or older**, where there is no such job
  and the foreground service must take over.
- ☐ **A 16 KB-page emulator.** `flutter run` on an Android 15+ 16 KB system
  image; the native libraries are checked automatically by
  `tool/check_alignment.sh`, but loading them is not.
- ☐ **Android 17 with `targetSdk 37`.** The `ACCESS_LOCAL_NETWORK` rationale
  appears before the first connection, a denial gives the dedicated message,
  and the loopback player still works with the permission denied.
- ☐ **iOS with local network denied.** The prompt appears at all (it does not
  without `NSLocalNetworkUsageDescription`), and the guidance names Settings.
- ☐ **TalkBack, then VoiceOver**, through every screen: the traversal order
  makes sense and every control is reachable by swipe.
- ☐ **200 % text on a real device**, looking for clipped descenders -- which a
  widget test cannot see.

## Documentation

- [docs/decisions/](docs/decisions/) -- architecture decision records, each
  one explaining a choice that is not obvious from the code.
- [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) -- what SambaGo does not do,
  and which items are deliberate versus blocked.
- [docs/reports/](docs/reports/) -- a report per milestone: what was built,
  what was measured, what deviated.
- [docs/release/play-console-declarations.md](docs/release/play-console-declarations.md)
  -- the foreground-service declarations and demo-video shot lists Google Play
  requires, drafted and waiting for console access.

## Licence

libsmb2, reached through `dart_smb2`, is LGPL-2.1 and is dynamically linked.
See [ADR 0002](docs/decisions/0002-smb-library.md).

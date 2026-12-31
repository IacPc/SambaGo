# Known limitations

What SambaGo does not do, and why. Section 0 of the spec requires that
anything out of scope be written down here rather than left as a `TODO` in the
code, so this file is the authoritative list.

Each entry says whether it is a deliberate v1 boundary, a blocked item waiting
on something, or a risk that still needs confirming.

---

## Needs a human

### A Play Console declaration for `specialUse`
**Status: blocked on a person, before any release.**

The streaming proxy runs as a `specialUse` foreground service so that a long
film is not cut off by the 6-hour `dataSync` cap. `specialUse` requires a
declaration in the Play Console explaining the use case, which Google reviews.

The declaration text is **drafted and ready to paste**, for this type and for
the transfer service's `dataSync`, in
[docs/release/play-console-declarations.md](docs/release/play-console-declarations.md),
together with the shot list for each demo video Google asks for. What is still
missing is console access and a device to record on.

If the declaration is rejected, the fallback is to accept the `dataSync` cap
and tell the user plainly when playback stops. See
[ADR 0001](docs/decisions/0001-foreground-service-types.md).

### The transfer job has now run on a device; four of its parts had never
**Status: verified 2026-12-08 on a Realme RMX5085, Android 16 / API 36.**

Section 6.2's user-initiated data transfer job now runs transfers end to end
against a real NAS: `transfers running via job`, an SMB session opened from
the job's own isolate, ~19 MiB published through MediaStore in 4.7 s, and the
job ending itself 10.014 s later when the queue drained. One notification,
with a progress bar — which settles ADR 0024's open question and M5's
question 7: posting to the same channel and id revises the job's notification
rather than adding a second one. See
[ADR 0028](docs/decisions/0028-a-jobs-notification-is-one-notification.md).

Nothing in that path had ever executed before, and five things in it were
broken in ways no test on this host could see. They are fixed, and recorded in
[ADR 0026](docs/decisions/0026-where-the-queue-is-is-a-typed-question.md),
[ADR 0027](docs/decisions/0027-durable-first-then-start.md) and
[ADR 0028](docs/decisions/0028-a-jobs-notification-is-one-notification.md).
The pattern is worth stating on its own, because it is the reason this file
exists: **every one of them failed silently.** A job that took its quota
exemption and transferred nothing, a background isolate with no log sink, a
Pigeon channel registered on the wrong engine, a notification permission never
requested, and a progress notification with no progress in it. Not one threw,
and the unit suite was green through all of them.

What is still unverified on the job path: a transfer long enough to be
interrupted, a reschedule after `onStopJob`, and the 6 h / 24 h exemption
actually being exercised — the whole reason the job exists. A 19 MiB file
proves the mechanism, not the exemption.

### Background isolates log to `logcat` but not to the diagnostics export
**Status: a real gap, deliberately not fixed here.**

`AppLog.install` must be called once per isolate, and until 2026-12-08 only
`main()` called it — so every record from the foreground service's isolate and
the job's isolate was built, redacted by nobody, and dropped. `installAppLog`
now runs in all three entry points, which is what made the job's behaviour
observable at all.

The export is still the UI isolate's. `AppLog`'s ring buffer is per-isolate,
so "Export diagnostics" shows what the UI did and nothing a background
transfer did, which is the half a user is more likely to be asking about.
Closing that needs the background isolates to ship their records across — a
channel the job does not have (ADR 0026) or a table in the database — and is a
different problem from the one that was fixed.

### A job's progress reaches the UI by polling, every 750 ms
**Status: deliberate, and the only option available.**

While a job runs the queue, the UI has no channel to it: the job's engine is
hosted by a `JobService`, and `flutter_foreground_task`'s data channel belongs
to the plugin's own service. The two isolates share a database and nothing
else, and drift does not re-run a stream query for a write made through
another connection — so `JobTransferController` re-reads the queue on a timer.

It is bounded: polling stops as soon as the queue is empty and the job has
gone, and any command restarts it. But while a transfer runs with the app
open, the UI reads the queue table about 80 times a minute, and the rates it
shows are measured from those reads rather than reported by the worker that
moved the bytes. The foreground service, which has a channel, is told instead
and costs nothing.
[ADR 0026](docs/decisions/0026-where-the-queue-is-is-a-typed-question.md).

### Dynamic colour is asked for and not implemented

**Status: pre-existing, found while adopting the palette.**

Section 8's list is "Material 3, dynamic colour, light/dark", and the first
and third are done. The second is not: `AppTheme.light` and `AppTheme.dark`
take an optional `ColorScheme`, and `app.dart` calls both with no argument,
so the platform's palette is never read. Nothing fails -- the app uses the
brand scheme in every case, which looks entirely deliberate.

Wiring it means a plugin (`dynamic_color`) and an `async` read at start-up.
What the theme should then do is already decided and tested
([ADR 0029](docs/decisions/0029-a-palette-of-fills.md),
`test/app/theme_test.dart`): the wallpaper keeps its accents, the design
keeps the windows beneath them, and the status colours do not move.

**Before claiming section 8 is complete.**

### The external-player handoff has never run on a device
**Status: blocked on a device, before any release.**

Everything in section 4.4.2 past the proxy is written and unverified: the
`ACTION_VIEW` intent with its explicit MIME type, the VLC and MX Player
subtitle and resume extras, the `registerForActivityResult` launch, and the
position those players report on exit. The same is true of the
`StreamingService` keep-alive (ADR 0017), the `FlutterFragmentActivity` switch
(ADR 0018), the share sheet and MediaStore publishing.

The manifest is asserted by `test/android/manifest_test.dart`, which is the
part a Dart test can reach. Whether a real VLC answers with `extra_position`,
and whether the freezer leaves the process alone while it does, cannot be
known from here.

Owed, on a physical phone with VLC and MX Player installed: play a file from
the browser, seek, exit, and confirm the resume prompt offers the position the
player reported; confirm the notification's stop button stops the proxy;
confirm a 20-minute playback is not interrupted.

### Performance has only been measured on loopback

`test/integration/m1_bench_test.dart` reports a 10,000-entry folder listed in
69 ms, a name sort in 1.7 ms and a filter in 0.7 ms. Those are real
measurements, but of loopback on a desktop: no Wi-Fi, no phone CPU, no
contended radio.

What they prove is that the client is not itself the bottleneck, which is the
question `EntryView.offloadThreshold` turns on (see ADR 0010). They are not a
claim about what a user sees. Section 10.6's target -- a 1,000-item folder in
under a second on a LAN -- needs a device on a real network to be called met.

Owed: run the browser against a NAS over Wi-Fi from a physical phone and
record the listing time for a 1,000-entry and a 10,000-entry folder.

### No golden-image tests, only widget tests

Section 10.4 asks for "widget/golden tests" of every key screen state. The 97
tests in `test/features/ui/` cover the states -- loading, empty, error,
populated, filtered-with-no-match, enumeration-denied -- by asserting on the
widget tree and on rendered text, including at 200% text scale and in both
locales.

There are no golden *images*. Goldens are host-dependent: committing them from
this Linux box would make the suite fail for anyone running it on macOS, and
the font rendering they would pin is not what ships on Android. They are worth
adding from CI, once there is a CI image to generate them on.

What the widget tests do catch, which is most of what goldens are for: two
layout overflows in M1 (the SMB-version dropdown at 400dp, and the sort menu's
long labels), both only because a test pumped at a narrow surface -- and in M3
two defects no golden would have found, since both screens looked right: a
text-field controller disposed while the dialog's exit animation was still
building it, and a file-operations provider whose future never completed, so
create, rename and delete silently did nothing.

### A release signing key
**Status: deliberate for now.**

`android/app/build.gradle.kts` signs release builds with the debug keys so
that `flutter build apk --release` works during development. A real upload key
and `key.properties` are a release task.

---

## iOS

### The iOS build is written but has never been compiled
**Status: blocked on hardware.**

Development happens on Linux, so there is no macOS or Xcode available. iOS
code is written to the spec, and the shared Dart beneath it -- the streaming
proxy, range handling, path and MIME logic, error mapping -- is unit-tested on
every platform. But the Swift bridge has never been built, and nothing in
section 7 has been run:

- No AVPlayer check against the loopback proxy, including the `bytes=0-1`
  probe that the range parser handles specifically for it.
- No verification that `NSAllowsLocalNetworking` behaves as expected.
- No Files-app `UIDocumentPickerViewController` round trip.
- No check of the local-network permission prompt.

This was agreed at the M0 gate: write iOS per the spec and mark it unverified.
Every iOS claim in this repository should be read as "written to specification,
not yet observed".

### libsmb2 on iOS: resolved, but the framework has not been built here
**Status: the licence question is settled; the build is not.**

This was flagged at the M0 gate as a potential hard blocker: libsmb2 is
LGPL-2.1, and statically linking it into an App Store binary conflicts with
the licence because the user cannot relink.

**It is not a blocker.** `dart_smb2`'s build hook declares every target with
`linkMode: DynamicLoadingBundled()`, and on iOS it extracts a slice of
`libsmb2.xcframework` into `libdart_smb2.framework`. It is a dynamic framework
on iOS exactly as it is a `.so` on Android. `hooks.user_defines` can also
substitute a different build of the library, which is the relinking freedom
the LGPL asks for.

What remains unverified is only that the xcframework actually builds and links
into an iOS app on a Mac -- the same hardware limitation as everything else in
this section.

### Upstream's 32-bit ARM libsmb2 is not 16 KB aligned
**Status: measured, and very likely harmless; needs one confirmation.**

`lib/armeabi-v7a/libdart_smb2.so` has ELF LOAD segments aligned to 0x1000
rather than the 0x4000 that Android 15+ 16 KB-page devices require. The
arm64-v8a and x86_64 builds of the same library are correct, as is every other
native library in the APK.

A 16 KB-page device is 64-bit only and never loads a 32-bit library, so this
should not affect any real device, and `tool/check_16kb_alignment.sh` reports
it as a warning rather than a failure. Two things to confirm before release:
that Play's compliance check also disregards 32-bit ABIs, and whether
armeabi-v7a is worth shipping at all. Dropping it removes the finding at the
cost of 32-bit-only devices running Android 7 to 10.

Worth reporting to `dart_smb2` regardless, since every user of the package
inherits it. [ADR 0005](docs/decisions/0005-16kb-alignment.md).

### The build hook needs the network on a cold build
**Status: deliberate, worth knowing for CI.**

`dart_smb2` does not compile libsmb2. Its hook downloads a prebuilt binary for
the target from a GitHub release and checks it against a pinned SHA-256,
caching by checksum. A first build on a fresh machine therefore needs network
access to `github.com`, and an air-gapped build needs a vendored copy wired up
through `hooks.user_defines.dart_smb2.libsmb2`.

---

## Storage

### The profile database is backed up; the credentials are not

Section 5 requires secure storage to be excluded from Android cloud backup
and from device-to-device transfer, and it is -- see
`dataExtractionRules` and `fullBackupContent` in the manifest, and the
reasoning in those two XML files.

The drift database holding the server profiles is **not** excluded, so it
does ride along in a cloud backup. That is deliberate: a user restoring a
phone keeps their server list, and the table has no password column to leak.
After a restore, a profile comes back usable and passwordless, and the form
asks for the password again rather than claiming one is saved. There is a
test for exactly that state in `server_repository_test.dart`.

The judgement call worth surfacing: the table does contain hostnames,
usernames and domains. Those are not credentials, but a list of internal
hostnames paired with the accounts that reach them is more than nothing, and
it ends up in Google's backup. The spec does not address it either way.
Excluding the database instead would mean a user who replaces a phone
re-enters every server by hand.

If that trade is the wrong way round for the intended users, the fix is one
more `<exclude>` per rules file plus a line in the release notes; it is not a
code change.

## Tooling

### `freezed` cannot generate `fromJson` with the current `json_serializable`

With `freezed` 4.0.3 and `json_serializable` 6.15.2 -- both the latest
published versions -- asking a freezed class for a `fromJson` factory makes
`build_runner` fail:

```
Could not resolve annotation for `int get hashCode`
```

There is no version pair to pin around, since everything involved is already
at its latest. This is upstream.

It costs nothing today: ADR 0008 explains why server profiles persist as a
drift table rather than as JSON, and nothing else in the app is transported as
JSON. A later milestone that needs JSON models will have to either hand-write
the serialisers or wait for the upstream fix.

### M0's code was reformatted by the Dart 3.14 formatter

The SDK upgrade changed the formatter's style (trailing commas, how
arguments wrap). Running `dart format` during M1 therefore restyled most M0
files. Verified to be whitespace and trailing commas only: stripping both
from every changed file leaves the content byte-identical, except for the
three files M1 edited deliberately.

It is noise in the M1 diff, and it is a one-time cost.

## SMB

### Throughput is unmeasured on a real network
**Status: open.**

The M0 spike sustains 2616 MiB/s over loopback, which only establishes that
`dart_smb2` is not the bottleneck. Section 1 asks for at least 30 MB/s
sequential read on 5 GHz Wi-Fi, against a real NAS. That measurement needs
hardware this host does not have and has not been made.

### A `'?'` in a filename cannot be tested against Samba
**Status: untestable, not unhandled.**

`'?'` is a wildcard in SMB and cannot appear in a path. Samba does not refuse
such a name, it 8.3-mangles it: a file seeded as `question?mark.txt` is listed
as something like `Q4QOO2~F.TXT`. So a client never receives a `'?'` to
reject, and the M0 spike's check for it is permanently skipped rather than
passing.

`SmbPath`'s rejection of these names is unit-tested in
`test/smb/smb_path_test.dart` instead. What remains untested is how the app
behaves when a server hands back a *mangled* name, which it will: the name
shown is not the name on disk, and a round-trip through the mangled form is at
the server's discretion.

### `ConnectionReport.signed` reports the request, not the negotiation
**Status: upstream limitation.**

`Smb2Pool` exposes no accessor for the signing state actually negotiated, so
the field reports what the client asked for. This is safe rather than merely
optimistic because the server enforces its own requirement: a
signing-mandatory server refuses an unsigned session outright, which the spike
verifies. But it means the field cannot be used to *detect* a server that
silently accepted an unsigned session when signing was requested.

### No DFS referrals
**Status: deliberate.**

`STATUS_PATH_NOT_COVERED` is mapped to its own failure with a message saying
DFS is not followed, rather than being reported as a missing path. Following a
referral means a second connection to a server the user never named, and that
is a v2 feature.

### SMB1 is refused, not supported
**Status: deliberate, and not negotiable.**

SMB1 is unauthenticated-by-design in its common configurations and has been
off by default on Windows for years. The minimum dialect is 2.0.2. A server
offering only SMB1 gets a clear message saying so.

### Names that SMB cannot express
**Status: deliberate.**

A share backed by a Linux filesystem can hold a filename containing `?`, `*`,
`<`, `>`, `|`, `:` or `"`, which MS-FSCC forbids. SambaGo lists such a file --
hiding it would be worse -- but `SmbPath.parse` refuses it, so opening it
fails with a clear error instead of an obscure protocol-level one. It cannot
be renamed from within the app either, because a rename needs a valid path for
the source.

---

## Streaming

### The proxy does not support HTTP keep-alive
**Status: deliberate, with a measured reason.**

Responses carry `connection: close`. The body is written onto a socket
detached from `HttpResponse`, because that is the only way `dart:io` reveals
that a client has gone away mid-response -- and without that signal, every
seek leaks an SMB read until the app is killed. Writing the status line by
hand is the cost of that signal.

On loopback a new connection costs microseconds, and players open a new
connection per seek regardless. See
[ADR 0004](docs/decisions/0004-streaming-server.md).

### At most 16 ranges per request, and no multipart responses
**Status: deliberate.**

A `Range` header asking for more than 16 ranges is treated as malformed and
the whole file is returned. No real player sends multi-range requests for
video; supporting `multipart/byteranges` would add a response encoder for no
user-visible gain.

### The in-app player has never decoded anything on a device

`MediaKitPlayerBackend` is tested only over its interface: libmpv is not
loaded on a test host, so every player test runs against a fake backend. That
covers the state machine -- a deferred resume, a sticky failure, a dead scrub
bar until the duration is known -- and nothing about decoding.

What is measured is the binary rather than the behaviour: `libmpv.so` is 16 KB
aligned on all three ABIs and its embedded ffmpeg configure string reports
`--disable-gpl --enable-version3`. See
[ADR 0019](docs/decisions/0019-media-kit-for-the-in-app-player.md).

Owed: play an MKV with HEVC video and AC-3 audio, and a file with an embedded
subtitle track, on a physical device.

### The APK is 111 MB, mostly libmpv

Release APK 111 MB, release app bundle 88.8 MB. Uncompressed `libmpv.so` is
24 MB for arm64-v8a, 59 MB for armeabi-v7a and 98 MB for x86_64.

Play serves per-ABI splits from the app bundle, so a phone downloads one
`libmpv.so` rather than three -- the 111 MB figure is the universal APK and
not what a user installs. A bare `flutter build apk --split-per-abi` is
currently **rejected**, because `android/build.gradle.kts` pins `ndk.abiFilters`
and Gradle refuses both at once:

```
Conflicting configuration : 'armeabi-v7a,arm64-v8a,x86_64' in ndk abiFilters
cannot be present when splits abi filters are set
```

That is a release-packaging task rather than a code change. `armeabi-v7a` is
the biggest single contributor and the least valuable ABI; dropping it is the
obvious lever and is deliberately not taken in M4, since ADR 0005 records that
this project already ships a *misaligned* armeabi-v7a libsmb2 and the ABI's
future needs deciding on its own terms.

### HEIC decoding is the platform's, and is not verified

Section 4.4.3 asks the viewer to "decode HEIC where the platform supports
it". `heic`, `heif` and `avif` are in the MIME map and the viewer hands the
file to `Image.file`, so whether they decode is entirely Flutter's and the
platform's business -- Android has supported HEIC since API 28, and iOS
natively.

Not verified here, and not easily verifiable here: a Linux test host's Skia
build need not match a phone's. What *is* certain is the failure mode: the
viewer shows "This image could not be loaded" with a retry, rather than a
black page, because `errorBuilder` is wired. A format the platform cannot
decode is a visible, explained failure and not a silent one.

Owed: open a HEIC taken on an iPhone, from a share, on a physical Android
device.

### Cache eviction depends on access times the platform may not keep

The media cache evicts least-recently-*used* first, which needs the filesystem
to honour access times. A `relatime` mount updates one at most once a day and
a `noatime` mount not at all. The mount options for an app cache directory are
the platform's business and vary by vendor, and this has not been measured on
a device.

`MediaCache.lookup` sets the access time explicitly rather than relying on the
read to do it, which is the best available mitigation. The alternative -- a
sidecar index of access times -- can disagree with the directory it describes
and then evicts the wrong file with confidence. See
[ADR 0020](docs/decisions/0020-the-media-cache-key.md).

### Two foreground notifications when a download and a stream overlap

The transfer queue is `dataSync` and the streaming proxy is `specialUse`
(ADR 0001), and a service declares one type. They are therefore two services
with two notifications.

Deliberate: they are two pieces of work the user can stop independently, and
one notification would have to lie about one of them. It is listed because it
is a visible consequence rather than an invisible one.

### No transcoding
**Status: deliberate, permanently.**

SambaGo serves bytes. A file the device cannot decode will not play, and the
app says so rather than pretending otherwise. Transcoding on a phone is a
different product.

---

## Transfers

### The foreground service has never run on a device
**Status: blocked on hardware. The job path was verified on 2026-12-08; this link of the chain was not.**

The transfer queue, its state machine, the resume rules and the download
engine are covered by unit tests, and the **job** path has now moved bytes on a
device (see the entry at the top of this file and
[`docs/reports/device-verification.md`](docs/reports/device-verification.md)).
That run proved a second Flutter engine can run the queue and that
`updateNotification` revises one notification. It did not touch
`flutter_foreground_task`: the test phone is on Android 16 and takes the job on
every start, so link 2 of
[ADR 0024](docs/decisions/0024-the-transfer-host-chain.md)'s chain was never
exercised. Two of the seven bugs found that day (the missing log sink in
background isolates and the notification permission) also touched this path,
and were fixed without it running.

What a device still has to show for the service, which is what every phone
below API 34 uses:

- The service starts, and the progress notification appears and updates.
- Swiping the app away leaves a download running. Section 4.3's own
  acceptance test: neither the service nor the job has been observed
  surviving it.
- `Service.onTimeout` fires after six hours of `dataSync` in a day, and the
  queue is left with every item `paused`.

See [ADR 0011](docs/decisions/0011-transfer-background-host.md).

### MediaStore publishing has run on one device, on API 36
**Status: partly verified 2026-12-08; the edge cases and the legacy path are not.**

On the Realme RMX5085 (Android 16 / API 36) a ~19 MiB download from the job
path was published through MediaStore (`transfers.destination.mediastore:
published through MediaStore`;
[`docs/reports/device-verification.md`](docs/reports/device-verification.md)).
`MediaStoreWriter.kt` therefore works on the main path. Still unobserved: whether
`IS_PENDING` really hides a part-written file from the media scanner, what
MediaStore renames a collision to, and whether the API 24-28 public-Downloads
path works on an API 24 image. Only API 36 is installed on this host, so the
legacy branch cannot even be launched here. The Dart naming and failure rules
are covered against a fake publisher. See
[ADR 0012](docs/decisions/0012-publishing-downloads.md).

### A download's conflict policy is "keep both", with no dialog
**Status: deliberate for M2.**

A finished download never overwrites a file the user already has: it becomes
`name (1).ext`. Section 4.3 asks for a conflict dialog with overwrite / keep
both / skip and "apply to all" -- but it asks for it under **uploads**, which
are M3. Silently overwriting a download would be a data-loss bug, so the safe
half of the policy is in place now and the choice arrives with M3.

### Folders cannot be downloaded
**Status: deliberate, deferred past M3.**

The download button acts on files. M3 built the *upward* half of section 4.3 --
uploads, conflicts, create / rename / delete -- and a recursive folder download
was left out of it.

What it needs that uploads did not: a walk of the remote tree to enumerate and
size the work before any of it starts (so the notification can show real
progress rather than an unbounded spinner), one queue item per file with a
shared parent so that cancelling the folder cancels its children, and a
decision about what a partial folder download leaves behind. That is a queue
feature, not a transfer feature, and doing it badly would mean a folder that
cannot be cancelled.

Tapping download on a folder says it is not supported rather than doing
nothing.

### An upload interrupted at 90% starts again from zero
**Status: deliberate for M3, with a reason.**

Downloads resume from the last confirmed offset. Uploads do not: there is no
local `.part` to measure, the server-side partial is a hidden temporary whose
random name nothing persists, and appending to bytes we did not write is how a
corrupt file gets a correct length. A user who has seen a download resume will
reasonably expect the same here, which is why it is written down.

[ADR 0014](docs/decisions/0014-uploads-do-not-resume.md) sets out the three
ways to build it and why none of them belonged in M3.

### A `content://` upload costs a second copy on disk
**Status: deliberate.**

Section 3.2 forbids pushing file bytes across a platform channel. A file picked
from another app's provider has no readable path, so `PlatformUploadSource`
asks `saf_stream` to copy it natively into the app's staging directory first
and uploads from there. The copy is native and never enters Dart, but it is
still a copy: uploading a 4 GB video from Google Drive's provider needs 4 GB
free.

The copy is deleted when the upload finishes, fails or is cancelled. A file
picked with a real path -- the common case on Android for local storage -- is
uploaded in place with no copy at all.

### Two database connections, and what that costs
**Status: accepted.**

The UI and the service each open the database file, because they are separate
Flutter engines (ADR 0011). WAL and a 5-second busy timeout make that safe,
but drift re-runs a stream query only for writes through its own instance, so
the UI learns of the service's writes from a revision counter in each progress
event and re-reads. The cost is one extra read of a small table per change;
the alternative was serialising every query across engines.

### The download location has no settings screen
**Status: open. Concurrency, which this entry used to share, is done.**

Section 4.3's "default concurrency 2 (configurable)" is implemented: the
settings screen offers 1 to 4 (`AppSettings.concurrencyChoices`) and the
choice applies from the next transfer. The download-location choice is the part
that is not: `DownloadDestinationResolver.chooseFolder` and `useDownloads` are
implemented and tested, and nothing in `lib/features/settings/ui` calls them.
Downloads go to the phone's Downloads folder until a screen exists.

### The integration tests had never run before M3
**Status: closed. Recorded because the failure mode is worth knowing.**

M2 recorded that its six integration tests were "written and skip cleanly" but
had never executed. The reason turned out not to be the missing container
runtime. `m1_bench_test.dart`, `m2_transfers_test.dart` and the new
`m3_uploads_test.dart` all declared their skip as
`test(..., skip: available ? null : reason)` with `available` set in
`setUpAll` -- and `skip:` is evaluated when the test is *declared*, which
happens before any `setUpAll` runs. The flag was therefore always still
`false`, so every one of those tests skipped whether a server was up or not,
and the suite reported "All tests skipped" either way.

`test/integration/matrix.dart` now provides `matrixTest`, which probes inside
the body. All 35 integration tests ran and passed against the Samba matrix at
the time; there are 61 now.

A skip still read like a pass, so since the December 2026 plan (ticket QA-2)
an absent matrix **fails** the test instead of skipping it. That departs from
the spec's section 10.3 ("Tests skip when it isn't running") on purpose: the opt-out is
`flutter test --exclude-tags integration`, and every file in
`test/integration/` is tagged so that it works. `dart run
tool/check_integration_count.dart` runs the tagged tests and fails if fewer
than the expected 61 passed or any was skipped.

Two real defects were behind that screen, both in M2 code: a download
cancelled from its first progress report was never actually interrupted on
loopback (the 1 MiB fixture arrived inside one chunk, so the test proved
nothing -- the dataset now also seeds a 32 MiB file), and the queue could not
be constructed in a plain `test` at all, because disposing it cancels a
connectivity subscription that reaches for `ServicesBinding.instance`.

## Not in v1

These are scoped out by the spec itself, listed so the boundary is explicit:

- **Background sync or scheduled mirroring** -- transfers are started by the
  user.
- **Multiple simultaneous servers in one browsing session** -- one connection
  at a time, though several can be saved.
- **Chromecast, DLNA or any other sender** -- the proxy serves one local
  player at a time.
- **Printing, or SMB printer shares** -- administrative and printer shares are
  identified and marked, not used.
- **Any analytics or telemetry** -- section 5 forbids it. Diagnostics are
  exported by the user, redacted, on request.

### Spec non-goals under review

Three of the spec's non-goals (section 2 of `flutter-smb-client-prompt.md`)
have been proposed as features in
[`docs/reports/product-review-2026-12.md`](docs/reports/product-review-2026-12.md):
folder sync or backup (the first bullet above covers it), Chromecast and DLNA
(the third), and an iOS Files-app File Provider extension (not listed above;
it is also blocked because no Swift in this project has ever compiled). The
feasibility study ([`docs/plans/feasibility-study-2026-12.md`](docs/plans/feasibility-study-2026-12.md),
C5) rates each NO-GO until the spec is amended. The amendment would be
**ADR 0039, which is proposed in the plan and not yet written**
([`docs/plans/architecture-and-development-plan-2026-12.md`](docs/plans/architecture-and-development-plan-2026-12.md),
section 12), and the choice between keeping them as non-goals and scheduling a
discovery is open decision 5 there. Until that ADR exists, all three remain
exactly as this section says: out of scope.

## mDNS discovery has not run against a real network

`BonsoirServiceBrowser` is the only part of discovery that is not covered by a
test, because it is a platform channel: `bonsoir` talks to Android's
`NsdManager` and to Apple's `NetService`, neither of which exists in a Dart VM
test. What is tested is everything above it -- the dedupe, the search window,
the failure path and the two promises of section 4.1 -- over a fake browser.

So three things are written and unverified:

- that a real NAS advertising `_smb._tcp` appears in the sheet;
- that `bonsoir`'s multicast lock is actually taken (it is taken in
  `BonsoirPlugin.kt`, which the app does not control);
- that `service.resolve` populates `hostAddresses` on Android, where
  `NsdServiceInfo.hostname` is often absent and the address is the fallback.

Needs a device on a network with a NAS on it. Until then the honest statement
is that the logic is tested and the transport is not.

## Video thumbnails are not implemented

Section 4.2 says "Video thumbnails MAY come later", and they have not come.
Extracting a frame needs a decode of the container's first keyframe, which for
a file on a share means fetching until the `moov` atom and then enough of the
first GOP -- several megabytes for a file whose tile is 96 dp. libmpv can do
it and is already linked, but driving it per tile is a different design from
the one here, and a grid of sixty video tiles would be sixty libmpv instances.

Videos get their type icon, which is what the MAY allows.

## The metered-network test is an approximation

`PlatformNetworkCost` treats Wi-Fi and Ethernet as unmetered, because that is
all `connectivity_plus` exposes. It is **wrong** on a phone hotspot, on a
hotel connection with a data cap, and on metered home broadband: Android has
`NET_CAPABILITY_NOT_METERED` for exactly this and the plugin does not surface
it.

The consequence is thumbnails fetched over a tethered connection the user is
paying for. Mitigated, not fixed, by the setting having an explicit "off" as
well as "unmetered only", so a user who knows their Wi-Fi is metered can say
so. A platform channel reading the capability directly would fix it properly.

## The thumbnail decode path has not run on a device

`dart:ui`'s `instantiateCodec` with `targetWidth` is what makes a 40-megapixel
photo yield a 256-pixel tile without materialising the full bitmap. It is
covered by the integration tests under `flutter test`, which runs a real
Flutter engine, so the call itself works -- but the memory behaviour that is
the entire reason for using it has only been reasoned about, not measured.
HEIC is worse: section 10.3's dataset includes it, and whether Android's
decoder handles it through this path is still unverified (see the HEIC note
above).

## The Android 17 local-network flow has not run on Android 17

Section 6.4's flow is implemented and tested in full over a fake gate -- the
rationale, the dedicated error, the re-request path, and the SDK/target gate --
and `ACCESS_LOCAL_NETWORK` is declared and verified present in the built APK.
What has not happened, and needs an Android 17 image with `targetSdk 37`:

- that the permission string is the one the platform actually uses. It is taken
  from Android's documentation; a wrong string yields DENIED from
  `checkSelfPermission`, which the SDK gate means is never reached today.
- that the system dialog appears, and that granting it is observed on resume.
- that an SMB connection genuinely fails without it, which is the premise of
  the whole flow.
- that the loopback proxy keeps working, which is reasoned about and pinned by
  a source test but not measured on the platform.

Until then the honest statement is that the flow is built and the platform
behaviour is assumed. See
[docs/decisions/0021-the-local-network-permission-before-it-exists.md](docs/decisions/0021-the-local-network-permission-before-it-exists.md).

## Nothing on iOS has been compiled, let alone run

Section 7 is now implemented: the Info.plist carries all seven keys it names
(`NSLocalNetworkUsageDescription`, `NSBonjourServices`, ATS
`NSAllowsLocalNetworking`, `UIFileSharingEnabled`,
`LSSupportsOpeningDocumentsInPlace`, plus
`BGTaskSchedulerPermittedIdentifiers` and `UIBackgroundModes` for the
background task), and `BackgroundTaskHostImpl.swift` implements
`beginBackgroundTask` and, on iOS 26+, `BGContinuedProcessingTask`.

**None of it has been through a Swift compiler.** There is no macOS machine in
this project's environment, so `xcodebuild` has never run. The plist is
validated -- `plistlib` parses it and every key reads back -- and the Swift is
written against the generated Pigeon protocol, whose signatures were checked by
hand against `BackgroundTask.g.swift`. That is not the same as compiling.

Specifically unverified:

- that `BackgroundTaskHostImpl.swift` compiles, and that the file is in the
  Xcode project's build phase at all. A file added on disk is not added to
  `project.pbxproj`, and this one was not: **it has to be added in Xcode
  before it does anything.**
- that `BGContinuedProcessingTaskRequest` has the initialiser and `strategy`
  property used here. The API is iOS 26 and was written from documentation.
- that the grace period, the expiry handler and the system progress UI behave
  as section 7 describes.
- that the local-network prompt appears, and that the guidance shown when a
  connection to a private address fails is the right guidance.

The Dart side of all this *is* tested: 14 tests cover taking the reprieve,
releasing it, and checkpointing when it expires, and two mutations of the queue
fail 1 and 2 tests. What is untested is everything below the channel.

## No screen reader has ever read this app aloud

Section 8's accessibility requirements are implemented and audited: 56 tests
check 48 dp touch targets (and iOS's 44), WCAG AA contrast on every colour
pair the theme paints text in, a semantic label on everything tappable, and
that no screen overflows at 200 % text on a 320 by 568 phone. The audit found
and fixed two real defects -- an unlabelled password-visibility toggle, and a
photo viewer whose tappable image had no label at all.

What it cannot check is section 8's "complete TalkBack/VoiceOver traversal".
A widget test can assert that a control is *in* the semantics tree with a
label; it cannot hear the order the labels are read in, whether the reading is
intelligible, or whether a swipe gesture reaches every control. Specifically
unverified:

- traversal order on every screen, under TalkBack and under VoiceOver.
- that the labels read well aloud rather than merely existing. "Photo:
  IMG_4821.HEIC" is a guess at what is useful, not a tested one.
- the three screens whose own tests carry the audit (transfers, the player and
  the image viewer) at 200 % text on a real device, where a silently clipped
  line is visible and in a widget test is not -- see the note at the top of
  `test/features/accessibility/accessibility_test.dart`.
- reduced-motion and bold-text system settings, which are not covered at all.

## The user-initiated data transfer job has run once, on one device

Section 6.2's stretch is implemented and, since 2026-12-08, observed:
`TransferJobService` hosts its own Flutter engine, `TransferJobHostImpl`
schedules the job with `setUserInitiated(true)`, `RUN_USER_INITIATED_JOBS` is in
the manifest, and on a Realme RMX5085 (Android 16 / API 36) the job was
granted, started a second Flutter engine, ran `startTransferJob`, moved a file
and ended itself ten seconds after the queue drained. That run also found seven
silent bugs, all fixed; see
[`docs/reports/device-verification.md`](docs/reports/device-verification.md)
and the entry at the top of this file. The question this entry used to carry,
whether `updateNotification` revises the job's notification or posts a second
one, is settled: it revises it
([ADR 0028](docs/decisions/0028-a-jobs-notification-is-one-notification.md)).

What has still not happened is anything that stresses the job. Unverified:

- that the quota exemption behaves as documented over a transfer longer than
  six hours, which is the only reason any of this exists. A 19 MiB transfer
  proves the mechanism, not the exemption.
- a reschedule after `onStopJob`, and a transfer interrupted mid-flight.
- the job on any Android 14 to 15 device, and on a phone that is not a
  Realme: one device took the job on every start.
- the job surviving the app being swiped away or killed.

If the job path misbehaves on a device, the fallback is one line: the
`TransferJobHostAdapter` that `TransfersCoordinator` builds takes
`gate: const NoTransferJobGate()` instead of `PlatformTransferJobGate()`, and
every transfer goes back through the foreground service, which has its own
unverified entry above.

## Linux runs, with no password storage unless a keyring is running

The Linux desktop build works: it browses, downloads, uploads and plays, over
the same `libsmb2` the integration suite has been using all along (`dart_smb2`
ships `libsmb2_linux-x86_64.so` as a native asset, so nothing is compiled from
source).

Two things needed fixing to get there, both recorded in
[ADR 0025](docs/decisions/0025-linux-desktop.md):

- **CMake 4 broke Flutter's own Linux template.**
  `CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT` was removed in CMake 4.0, so
  the bundle prefix was never applied and the build tried to install into
  `/usr/local`. `linux/CMakeLists.txt` now checks the value as well as the
  flag.
- **No keyring meant a hard crash.** `flutter_secure_storage_linux` throws
  `LibsecretError` from C++ when there is no Secret Service, and an uncaught
  C++ exception reaches `std::terminate` and aborts the process. No Dart
  `try`/`catch` can intercept it, so the app now asks the session bus first
  and uses a store that saves nothing when the answer is no.

What that leaves unsupported on Linux:

- **Saved passwords, when no keyring is running.** Servers still save and
  guest shares still work, but an authenticated share asks for the password
  each time. Section 5 says credentials live in the platform's secure storage
  and nowhere else, so with no secure storage the app keeps nothing rather
  than writing a plaintext file on the systems least able to protect it.
  Install or enable one (GNOME Keyring, or KWallet with its Secret Service
  compatibility — on a KDE session check `Enabled` in `~/.config/kwalletrc`)
  and saving resumes with no further change.
- **Background transfers surviving the window closing.** There is no
  foreground service and no user-initiated job on Linux, so the queue runs in
  the app's own isolate and stops when the app does. Resumable, like every
  other interruption.
- **Share-sheet intake, SAF destinations and open-with-default-app**, which
  are Android APIs with no Linux equivalent wired up. The share intake is
  already guarded; downloads go to a plain directory.
- **The whole desktop story is otherwise untested.** There are no Linux
  widget tests beyond the shared suite, no packaging (no .desktop file, no
  Flatpak), and window sizing, keyboard navigation and HiDPI have had no
  attention at all.


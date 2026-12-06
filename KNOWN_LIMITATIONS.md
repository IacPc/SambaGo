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

If the declaration is rejected, the fallback is to accept the `dataSync` cap
and tell the user plainly when playback stops. See
[ADR 0001](docs/decisions/0001-foreground-service-types.md).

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

Section 10.4 asks for "widget/golden tests" of every key screen state. The 44
tests in `test/features/ui/` cover the states -- loading, empty, error,
populated, filtered-with-no-match, enumeration-denied -- by asserting on the
widget tree and on rendered text, including at 200% text scale and in both
locales.

There are no golden *images*. Goldens are host-dependent: committing them from
this Linux box would make the suite fail for anyone running it on macOS, and
the font rendering they would pin is not what ships on Android. They are worth
adding from CI, once there is a CI image to generate them on.

What the widget tests do catch, which is most of what goldens are for: two
layout overflows found this milestone (the SMB-version dropdown at 400dp, and
the sort menu's long labels), both only because a test pumped at a narrow
surface.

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

### No transcoding
**Status: deliberate, permanently.**

SambaGo serves bytes. A file the device cannot decode will not play, and the
app says so rather than pretending otherwise. Transcoding on a phone is a
different product.

---

## Not in v1

These are scoped out by the spec itself, listed so the boundary is explicit:

- **Write access through SAF for arbitrary trees** -- downloads go to a chosen
  directory or MediaStore, not an arbitrary user-granted tree.
- **Background sync or scheduled mirroring** -- transfers are started by the
  user.
- **Multiple simultaneous servers in one browsing session** -- one connection
  at a time, though several can be saved.
- **An in-app player** -- M4. Until then, playback uses the device's own
  player via the loopback proxy, which is the path section 4.4.2 specifies
  anyway.
- **Printing, or SMB printer shares** -- administrative and printer shares are
  identified and marked, not used.
- **Any analytics or telemetry** -- section 5 forbids it. Diagnostics are
  exported by the user, redacted, on request.

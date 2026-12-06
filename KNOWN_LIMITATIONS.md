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

### libsmb2 must be dynamically linked on iOS
**Status: unconfirmed risk.**

libsmb2 is LGPL-2.1. Dynamic linking satisfies the licence; static linking into
an App Store binary does not, because the user cannot relink. On Android this
is settled -- it ships as a `.so`. On iOS it depends on what `dart_smb2`
produces, which cannot be checked without a Mac.

If it turns out to be a static archive, iOS distribution needs either a
dynamic framework build of libsmb2 or a different library. This was flagged at
the M0 gate as a potential hard blocker.

---

## SMB

### The `dart_smb2` verdict is provisional
**Status: blocked on the test server.**

M0's exit criteria include validating `dart_smb2` against a real Samba matrix:
signing, encryption, guest, 5 GiB offsets, Unicode, throughput. The harness
exists (`tool/m0_spike.dart`) and the matrix exists (`test_server/`), but the
Docker daemon on this host needs root to start, so it has not run.

Until it does, the library choice in
[ADR 0002](docs/decisions/0002-smb-library.md) is a structural decision only.
The structure is what makes that tolerable: one file imports `dart_smb2`.

### Custom ports depend on libsmb2 parsing `host:port`
**Status: unconfirmed risk.**

`Smb2Pool.connect` has no port parameter, so the repository appends `:port` to
the host string. Whether that works is a property of libsmb2's URL parser.
[ADR 0003](docs/decisions/0003-custom-ports.md) sets out what happens if it
does not: the port field is removed rather than left to mislead.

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

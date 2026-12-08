# 21. The local-network permission, written before it exists

Date: 2026-12-08

## Status

Accepted. Revisit when `permission_handler` ships a constant for
`ACCESS_LOCAL_NETWORK`, or when `targetSdk` is raised to 37.

## Context

Section 6.4: "Apps targeting API 37 need the runtime permission
`ACCESS_LOCAL_NETWORK` (in the NEARBY_DEVICES group) to reach LAN hosts; on
Android 16 it was opt-in only. Implement the flow now, gated on SDK/target
checks."

Implementing it now means implementing against a platform that does not exist:

- `Manifest.permission.ACCESS_LOCAL_NETWORK` is in no released SDK, so the
  constant does not compile;
- `Build.VERSION_CODES` has no name for API 37;
- `permission_handler` 13.0.2, which the app already uses for notifications,
  has no `Permission` for it either;
- there is no Android 17 device or emulator image to test on.

The app targets 36 and compiles against 37 (see ADR 0003), so the permission is
inert today on every device. That is the thing that makes this risky: a mistake
here is invisible until the `targetSdk` bump, and at that point it would stop
every connection in the app.

## Decision

A dedicated Pigeon channel, `pigeons/local_network.dart`, with the permission
name as a string literal and API 37 as an integer literal, both in one small
Kotlin file that is easy to delete.

Four choices inside it are worth recording.

**`NOT_REQUIRED` is a state of its own, and it means "proceed".** It is what
every device today reports, and what iOS and desktop report. Collapsing it into
`GRANTED` would work, but it would also mean that a future bug in the SDK gate
looked exactly like success. Collapsing it into `DENIED` would block every
connection everywhere. A test asserts that `allows(notRequired)` is true, and
making it false fails two tests.

**The gate reads `targetSdkVersion` from the running package rather than
hard-coding it.** The flow therefore switches itself on when `targetSdk` is
raised to 37, with no second change needed in Kotlin. Writing the flow early is
only worth something if it is still correct when it starts to matter.

**`DENIED` and `PERMANENTLY_DENIED` are distinct.** They need different words
and a different button: one leads to a request, the other to Settings.
`shouldShowRequestPermissionRationale` returns false both before the first ask
and after a permanent denial, which is why the Kotlin side tracks whether a
request was actually made before calling a denial permanent.

**The request does not await the system dialog.** Pigeon's generated signature
is synchronous and the Android permission result arrives on a callback.
Rather than add a second generated API for one boolean, `request()` fires the
dialog and returns the state as of now; `refresh()` on app resume is what
observes the grant. This has a real benefit: resume also covers a user who
turned the permission on in Settings, which no callback would see. One path
instead of two.

## Consequences

The flow is testable in full today, over a fake gate: the rationale before the
first connection, the dedicated error instead of a connection failure, and the
re-request path. 32 tests cover it, and three mutations of the gate fail 2, 5
and 1 test.

The permission is declared in the manifest and verified present in the built
APK with `aapt2 dump permissions`.

Section 6.4 also asks to "confirm the loopback proxy is unaffected". It is, and
for a reason rather than by measurement: `ACCESS_LOCAL_NETWORK` governs traffic
to other hosts, and a packet to `127.0.0.1` never leaves the device. The claim
is pinned by a test that reads the source: the one `HttpServer.bind` in
`local_media_server.dart` binds `InternetAddress.loopbackIPv4`, and nothing in
the streaming path mentions the gate. A streaming path that consulted it would
break playback of an already-downloaded file for want of a LAN permission.

**What is not verified, and cannot be here:**

- that the permission string is the one Android 17 actually uses. It is taken
  from Android's documentation for the NEARBY_DEVICES group; if it is wrong,
  `checkSelfPermission` returns DENIED for an unknown permission, and the SDK
  gate means that is never reached on any current device.
- that the system dialog appears and grants. Needs an Android 17 image.
- that an SMB connection actually fails without the permission. Needs the same.

Section 6.4's "test with `targetSdk 37` on an Android 17 image" is therefore
outstanding, and is in KNOWN_LIMITATIONS.md.

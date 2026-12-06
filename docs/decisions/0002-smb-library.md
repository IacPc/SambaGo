# 2. dart_smb2 as the SMB client

Date: 2026-12-06
Status: Accepted for the code structure; the go/no-go verdict is pending the
M0 spike run against a real server (see "Validation" below).

## Context

Section 2 of the spec requires SMB 2.0.2 through 3.1.1, mandatory-signing
support, SMB3 encryption, NTLMv2, Kerberos where available, large directory
enumeration, sparse and large files, and a refusal to speak SMB1. Section 1
asks for at least 30 MB/s sequential read on 5 GHz Wi-Fi.

The realistic options in the Dart and Flutter ecosystem are thin:

| Option | What it is | Why it was or was not chosen |
| --- | --- | --- |
| `dart_smb2` 0.5.2 | Dart FFI binding to libsmb2, with a worker-isolate pool and request pipelining | **Chosen.** Real SMB2/3 implementation, maintained, and the only option that covers signing and encryption. |
| A pure-Dart SMB implementation | Written from scratch | Months of work to reach correctness on signing, encryption and NTLMv2, with a large security surface. Out of scope for a v1. |
| `jcifs`/`SMBJ` via a platform channel | Mature Java libraries | Android only; iOS would need a second implementation. Also puts every byte through a method channel, which is the wrong shape for streaming. |
| Platform SMB APIs | `SMBClient` on iOS, SAF on Android | SAF cannot express the operations in section 4.3, and no public Android API speaks SMB. |

## Decision

Use `dart_smb2` 0.5.2, confined to a single file.

`lib/smb/dart_smb2_repository.dart` is the only file in the app that imports
it. Everything else goes through `SmbRepository`, an abstract interface with an
in-memory `FakeSmbRepository` beside it. That boundary is what makes this
decision reversible: replacing the library means rewriting one file.

The library's API was verified **by reading the package's own source**, not its
README, as section 0 requires. What that established:

- `Smb2Pool.connect` takes no port parameter, which is what ADR 0003 is about.
- `Smb2Exception` carries both a coarse `Smb2ErrorType` and, often, the actual
  `ntStatus` string. The repository prefers `ntStatus`, because it is what
  distinguishes "signing required" from a generic access failure.
- `Smb2CancelToken` is the library's own cancellation type; the app has its own
  `CancelToken` and bridges between them, disposing the bridge so listeners do
  not accumulate across a long session.
- Handles from `openFileWithSize` are released when the Dart object is
  collected, which is not a schedule the app can rely on. Every handle is
  closed in a `finally`.
- `mkdir`, `rename`, `deleteFile` and `rmdir` are **not** retried after a
  reconnect. A network error therefore leaves the outcome genuinely unknown,
  so the repository re-checks the target before reporting (section 3.4).

## Validation

Section 11 makes M0 conditional on this library actually working. The checks
live in `tool/m0_spike.dart` and run against the Docker matrix in
`test_server/`: dialect negotiation, mandatory signing, SMB3 encryption, guest
access and guest refusal, a 10,000-entry directory, 64-bit offsets against a
5 GiB sparse file, Unicode and awkward names, each error mapping, a 4 MiB
write/read round-trip verified byte for byte, concurrent reads, and
throughput.

**Status: not yet run.** The Docker daemon on the development host requires
root to start, so the matrix has not been up. Until `dart run
tool/m0_spike.dart` reports zero failures, this ADR is a structural decision
only and the go/no-go is open. The structure above is what makes that
acceptable: if the spike fails, one file changes.

## Consequences

- **The iOS LGPL question raised at the M0 gate is settled.** The build hook
  declares every target's asset with `linkMode: DynamicLoadingBundled()`, and
  on iOS it extracts a slice of `libsmb2.xcframework` into
  `libdart_smb2.framework`. It is a dynamic framework on iOS exactly as it is
  a `.so` on Android, so LGPL-2.1 distribution through the App Store is not in
  conflict. `hooks.user_defines` can also substitute another build of the
  library, which is the relinking freedom the LGPL asks for.
- **But the licence brings an obligation Flutter does not discharge for us.**
  The package's NOTICE is explicit that Flutter's own licence page lists
  neither libsmb2 nor OpenSSL, and that an app shipping them must add the
  LGPL-2.1 text, OpenSSL's Apache-2.0 text and the notice itself, pointing at
  the corresponding source. `lib/core/licenses.dart` registers all three with
  `LicenseRegistry.addLicense` at startup.
- From `libsmb2-r11` each binary statically links OpenSSL's libcrypto, which
  is what performs SMB3 signing and encryption. Apache-2.0, so no copyleft
  reach, but it is a second licence to declare and it makes the binary larger.
- **The hook needs network access on a cold build.** It downloads the binary
  from a GitHub release and caches it by checksum. A CI runner or an offline
  build therefore needs either a warm pub cache or a vendored copy wired up
  through `hooks.user_defines`.
- `dart_smb2` is a pure Dart package using build hooks and code assets, not a
  Flutter plugin. It therefore needs Flutter 3.47 or later, which is why the
  project required an SDK upgrade before any code could compile.
- Kerberos is whatever libsmb2 provides; section 2 asks for it "where
  available" and no more.

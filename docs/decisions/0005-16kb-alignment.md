# 5. 16 KB page alignment is verified by a script, not assumed

Date: 2026-12-06
Status: Accepted; the verdict for this build is in docs/reports/M0.md

## Context

Android 15 introduced devices with 16 KB memory pages, and from November 2025
Play requires new apps and updates targeting Android 15+ to support them. A
shared library whose ELF LOAD segments are aligned to the old 4 KB default
will not load on such a device: the app crashes at startup, on exactly the
hardware that is becoming standard.

SambaGo ships native code it did not compile. `dart_smb2` bundles libsmb2
binaries, so the alignment is a property of **someone else's build flags**.
Section 11 therefore makes an explicit 16 KB check part of the M0 exit
criteria, rather than something to discover in a Play pre-launch report.

## Decision

Pin NDK r28.2.13676358 explicitly in `android/app/build.gradle.kts`, set
`useLegacyPackaging = false` so `.so` entries are stored uncompressed, and
verify with `tool/check_16kb_alignment.sh` rather than trusting either.

The script makes three independent checks, because they fail in different
ways:

1. **`zipalign -v -c -P 16 4`** -- the `.so` must begin on a 16 KB boundary
   *inside the APK*, so the platform can map it directly from the archive.
2. **ELF `p_align` of every LOAD segment >= 0x4000** -- a library compiled
   with the old default aligns to 0x1000 and is rejected even when its offset
   in the zip happens to be right. This is the check that actually catches a
   badly built third-party binary, and it is the one that matters here.
3. **Every `.so` entry is `Stored`, not deflated** -- a compressed library
   cannot be mapped and has to be extracted at install time.

Checks 1 and 3 are about our packaging, which we control. Check 2 is about
upstream's compiler flags, which we do not.

## If upstream's binaries are not aligned

`dart_smb2`'s build hook does **not** compile libsmb2. It downloads a prebuilt
binary for the target from the `libsmb2-r16` GitHub release, verifies it
against a pinned SHA-256, and bundles it as the code asset
`package:dart_smb2/libsmb2`. There is therefore no compiler or linker flag
this project can pass: the alignment of that binary is fixed before we ever
see it.

What the hook does offer is substitution. `hooks.user_defines` in our own
`pubspec.yaml` points it at a local copy instead of the download:

```yaml
hooks:
  user_defines:
    dart_smb2:
      libsmb2: third_party/libsmb2
```

A directory holds files named like the release assets
(`libsmb2_android-arm64-v8a.so`, `libsmb2_ios.xcframework.zip`, ...), each
target taking its own, and a local file is bundled as-is with no checksum.
The constraint is that it must be a build of **libsmb2-scripts at the pinned
release**; with upstream libsmb2 or any other revision, connecting fails with
an `Smb2Exception` of type `notSupported`.

So the remediation, if check 2 below fails, is:

1. Build the pinned libsmb2-scripts revision with NDK r28 (which aligns to
   16 KB by default) or with `-Wl,-z,max-page-size=16384`, and point
   `user_defines` at the result. This keeps the dependency unforked.
2. Report it upstream, since every `dart_smb2` user has the same problem, and
   drop the local binaries once a release ships aligned.

Option 1 is a build-infrastructure task with a known shape, not a redesign.
That is why this check belongs in M0: finding out now costs an afternoon,
finding out at release costs a release.

## Consequences

- The script runs on a **release** APK, because that is what ships; a debug
  APK can differ in packaging.
- It is a shell script rather than a Dart test because it drives `zipalign`
  and `readelf` from the Android SDK and NDK, and because it needs to be
  runnable in CI without a Flutter test harness.
- The script exits non-zero on failure, so CI can gate on it.
- Section 11 also asks for a smoke run on an android-36 16 KB-page emulator.
  That is a device check the script cannot replace, and it is tracked
  separately in the M0 report.

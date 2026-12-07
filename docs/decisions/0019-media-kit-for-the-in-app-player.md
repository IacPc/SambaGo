# 19. `media_kit` for the in-app player, behind an interface

Date: 2026-12-07
Status: Accepted. Measured on 2026-12-07; see "Measured" below.

## Context

Section 4.4.4 asks for an in-app player as the fallback for when no external
player is installed, "behind a `PlayerBackend` interface", and names `media_kit`
first with `video_player` as the alternative.

The two are not equivalent for this app's content. `video_player` is ExoPlayer
on Android, whose codec support is whatever the device's hardware decoders
offer: MKV with HEVC, AC-3 or DTS is common on a NAS and routinely fails there,
device by device. `media_kit` is libmpv, which carries its own decoders.

`media_kit` also costs. Section 4.4.4 therefore makes adoption conditional on
three checks, and ADR 0005 already established that native code this project
did not compile has to be *measured*, not assumed.

## Decision

Adopt `media_kit` (with `media_kit_video` and `media_kit_libs_video`), behind
`PlayerBackend`.

The interface is what makes the choice reversible, and it is not decorative:
every test of the player screen runs over a fake backend, because libmpv is not
loaded on a test host. `media_kit_video`'s `VideoController` needs the concrete
`Player`, so `MediaKitPlayerBackend` exposes it and the screen reaches for it
behind an `is` check. Putting a widget or a controller on the interface would
drag `media_kit` into every implementation of it, which is the opposite of what
the interface is for.

`MediaKit.ensureInitialized()` is called in `main`, not on the first play: it
must run before any `Player` is constructed, the player is reachable from
several places, and getting the order wrong throws from native code with no
useful Dart stack.

## Measured

On a real release APK, 2026-12-07:

**16 KB page alignment** -- `tool/check_16kb_alignment.sh` reports `libmpv.so`
at `0x4000` on all three ABIs, and every entry 16 KB-aligned inside the archive:

```
lib/arm64-v8a/libmpv.so        0x4000  PASS
lib/armeabi-v7a/libmpv.so      0x4000  PASS
lib/x86_64/libmpv.so           0x4000  PASS
```

This matters more than it looks: ADR 0005 records that upstream's
*armeabi-v7a libsmb2* is **not** aligned. So "a bundled binary is aligned" is
not a safe assumption in this project, and libmpv passing is a fact about this
version of this package rather than a property of packages in general.

**Licence** -- the shipped binary's own embedded ffmpeg configure string
contains `--disable-gpl --enable-version3`, read out of the `.so`. So the build
is LGPLv3, dynamically loaded, and attribution belongs in the licences screen
(M5) rather than making the app itself copyleft.

**Size** -- release APK 111 MB, release app bundle 88.8 MB. Uncompressed
`libmpv.so` is 24 MB for arm64-v8a, 59 MB for armeabi-v7a and 98 MB for
x86_64.

## Consequences

- MKV, HEVC, AC-3 and DTS play on devices whose own decoders would refuse them,
  which is the reason to pay the size.
- The APK is large. Play serves per-ABI splits from the app bundle, so a phone
  downloads one `libmpv.so`, not three. `--split-per-abi` on a bare APK build
  is currently rejected because `android/build.gradle.kts` pins `abiFilters`;
  that is a release-packaging task, recorded in `KNOWN_LIMITATIONS.md`.
- `armeabi-v7a` is the biggest single contributor at 59 MB and the least
  valuable ABI. Dropping it is the obvious lever. Not taken here: it is a
  release decision with a device-support consequence, not a code change, and
  ADR 0005 shows this project already ships a *misaligned* armeabi-v7a library,
  so the ABI's future needs deciding on its own terms rather than as a side
  effect of M4.
- A file the device and libmpv both refuse still will not play. The player says
  so and suggests an external one, which section 4.4.3 requires; it does not
  pretend.
- `PlayerState.error` carries libmpv's own message, which routinely contains
  the proxy URL and so the session token. It is logged redacted and **never**
  put on screen (section 5). There is a test for that.

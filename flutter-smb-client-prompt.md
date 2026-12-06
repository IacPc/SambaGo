# Build prompt: Flutter SMB (Samba) client — browse, transfer, stream

## 0. Role and working rules

You are a senior Flutter/Dart engineer who also writes production Kotlin and Swift, and who has shipped SMB/CIFS clients and media-streaming apps. Build the mobile app specified below.

Working rules:

- **MUST / SHOULD / MAY** are used as in RFC 2119. MUST items are required for "done"; SHOULD items are expected unless you record why not; MAY items are optional.
- **Verify, don't invent.** Before using any package or platform API, read its current documentation (pub.dev page + changelog, developer.android.com, developer.apple.com). Pin versions in `pubspec.yaml`. If you cannot verify something, say so explicitly instead of guessing.
- **Complete code only.** No `TODO: implement`, no "left as an exercise". Anything deliberately out of scope goes into `KNOWN_LIMITATIONS.md` with a reason.
- **Milestone discipline (§11).** Do not start a milestone until the previous one builds, `flutter analyze` is clean and all tests pass.
- **Decisions are written down.** When the spec is ambiguous or conflicts with platform reality, pick the safest option, implement it, and record it as a short ADR in `docs/decisions/NNN-title.md`. Anything that needs a human decision (store policy, licensing, UX trade-offs) is listed at the end of the milestone report.
- **Never** log credentials, streaming tokens, or full remote paths at info level.

## 1. Project parameters (edit before starting)

- App name / bundle id: `SambaGo` / `com.example.sambago` (placeholders)
- Platforms: Android (primary), iOS (secondary — see §7 for what iOS can and cannot do)
- Android: `minSdk 24`, `targetSdk 36` (current Google Play requirement for new apps and updates), latest `compileSdk`; code paths prepared for `targetSdk 37` (§6.4)
- iOS: deployment target 13.0, or the highest minimum required by the chosen packages
- Flutter: latest stable that satisfies every package constraint (dart_smb2 needs Dart ≥ 3.10)
- Stack: Riverpod (state/DI), go_router, freezed + json_serializable, drift (local DB), Pigeon (platform channels)
- UI languages: English + Italian (ARB / intl)
- Distribution: Google Play + App Store (this affects §5, §6.2 and licensing)

## 2. Product summary and non-goals

Users connect to SMB2/SMB3 shares (Windows, Samba on Linux, NAS such as Synology/QNAP/TrueNAS, routers with USB storage), browse them, download and upload files, and open videos and images in the device's default media app (Android) or in-app / "Open in…" (iOS).

Non-goals for v1 (put a clear error or note in the UI where relevant): SMB1/CIFS, Kerberos/Active Directory auth, DFS namespaces, SMB over QUIC, folder sync/backup, Chromecast/DLNA, in-place editing of remote files, an iOS Files-app File Provider extension.

## 3. Architecture

### 3.1 Layout (feature-first)

```
lib/
  app/          bootstrap, router, theme, l10n
  core/         Result/Failure types, logging with redaction, MIME map, formatters
  smb/          SmbRepository (interface), DartSmb2Repository, FakeSmbRepository, SmbPath, error mapping
  transfers/    TransferQueue state machine, persistence, workers
  streaming/    LocalMediaServer, RangeParser, TokenRegistry, ChunkCache, SubtitleFinder
  platform/     Pigeon APIs: Android intents, MediaStore, background host; iOS open-in, background task
  features/     servers/, browser/, transfers_ui/, player/, viewer/, settings/
android/…/kotlin  foreground services, intent launcher, MediaStore writer
ios/Runner/…      open-in, background task bridge
```

### 3.2 Platform channels

Use Pigeon for type-safe channels. **Never push file bytes across a platform channel**: pass paths/URIs and let native code copy file-to-stream natively.

### 3.3 Background host (key decision)

Long-lived work — the transfer queue and the local streaming server — MUST NOT depend on the Activity/FlutterView being alive.

- Android: run it in a Dart isolate owned by a foreground service (e.g. `flutter_foreground_task`'s TaskHandler, or a FlutterEngine started by your own Service). The UI talks to it through ports/messages. It must survive the user switching to the video player and the Activity being destroyed.
- iOS: runs in the main isolate (§7).
- Hide this behind a `BackgroundHost` interface so feature code is platform-agnostic.
- The background isolate opens its own SMB pool and reads credentials from secure storage itself; the UI never passes passwords over ports.

### 3.4 SMB library

- **Primary: `dart_smb2`** (FFI on libsmb2). Features to use: SMB 2.0.2–3.1.1, NTLM + guest, signing, SMB3 encryption, share enumeration (`Smb2Pool.listSharesOn`), byte-range reads, `streamFile`, `streamWrite`, `downloadToFile` with progress, cancel tokens, a worker-isolate pool (default 4 workers) with auto-reconnect. Check the current API for directory watch and server-side copy before using them.
- **Library behaviours to design around** (re-verify in the current docs):
  - After a reconnect, only idempotent calls are retried automatically. `mkdir`, `rmdir`, `deleteFile` and `rename` are not → after a connection error during one of these, `stat` the target to find out what actually happened before reporting success/failure.
  - `writeFile` copies data into a native buffer in the calling isolate → use `streamWrite` for anything large.
  - Handles not closed explicitly are only freed on GC → always close in `finally`.
  - It is a young 0.x package → treat it as a risk and validate it in M0 (§11).
- **Fallback if M0 fails:** native implementations behind the same interface via Pigeon — Android `smbj` (Java, Apache-2.0), iOS `AMSMB2` (Swift wrapper of libsmb2). Only the `SmbRepository` implementation changes.
- **`SmbRepository` interface** (adapt names; everything accepts a cancel token and returns typed failures):
  `testConnection`, `listShares`, `listDirectory(path)`, `stat(path)`, `openRead(path, offset, length) → Stream<List<int>>`, `download(remote, localFile, onProgress, cancel)`, `upload(localFile, remote, onProgress, cancel, conflictPolicy)`, `mkdir`, `rename`, `delete`, `disconnect`.
- **Performance:** SMB throughput comes from pipelining (several reads in flight) and large multi-credit reads. Never loop over small sequential reads. Use the library's streaming APIs, tune the chunk size (1–4 MiB), and for large downloads consider N parallel range reads spread across pool workers. Measure (§10.6).
- **Connection policy:** one pool per (server, share); lazy connect; idle disconnect after a configurable time; reconnect on network change (`connectivity_plus`) and on app resume; per-request timeout.
- **Paths:** an `SmbPath` value object; backslash on the wire; reject `..`; compare names tolerant of Unicode NFC/NFD differences (macOS servers use NFD).

### 3.5 Licensing

`dart_smb2` is BSD-3, but the bundled libsmb2 is LGPL-2.1. Register its license/NOTICE with `LicenseRegistry` so it appears in the in-app licenses screen, and confirm it is dynamically linked on iOS (App Store + LGPL). Do the same check for every native binary you ship (e.g. libmpv/ffmpeg if you use media_kit): use LGPL builds, never GPL builds. Record the result in an ADR.

## 4. Functional requirements

### 4.1 Server management

- MUST: create / edit / delete / reorder saved servers. Fields: display name, host (IPv4, IPv6, hostname, `.local`), port (default 445, custom allowed), domain/workgroup, username, password, guest toggle, optional default share, security options (minimum dialect: "SMB 2.0.2+" default or "SMB 3 only"; signing on by default; optional SMB3 encryption).
- MUST: passwords only in `flutter_secure_storage` (Keychain / Android Keystore). Exclude that storage from Android Auto Backup and device-to-device transfer (`dataExtractionRules` + `fullBackupContent`): Keystore keys are not backed up, so restored ciphertext can't be decrypted. If decryption fails, wipe the entry and ask for the password again; never crash.
- MUST: "Test connection" reports the failing step (DNS → TCP → dialect negotiation → authentication → tree connect) with an actionable message.
- MUST: map common failures to clear messages, including the Windows 11 24H2 defaults: SMB signing required (Pro/Enterprise/Education) and guest access disabled (Pro). E.g. `STATUS_INVALID_SIGNATURE`, guest refused, `STATUS_ACCESS_DENIED`, `STATUS_LOGON_FAILURE`, `STATUS_BAD_NETWORK_NAME`, DFS referral, timeouts, host unreachable.
- SHOULD: LAN discovery via mDNS `_smb._tcp` (e.g. `bonsoir`), with a Wi-Fi multicast lock on Android. Manual entry always works; discovery never auto-connects.
- Acceptance: wrong password, wrong share, unreachable host and guest-refused each produce a distinct message; credentials survive app restart; uninstall/restore does not crash the app.

### 4.2 Browsing

- MUST: server → shares (`listSharesOn`; show disk shares, hide `$` shares behind a toggle; if enumeration is denied, let the user type the share name) → folders.
- MUST: per entry show type icon, name, size, modified date. Folders first; sort by name/date/size/type, ascending/descending; filter by name; show/hide hidden files; list/grid toggle; pull-to-refresh; breadcrumb bar; keep scroll position when going back.
- MUST: Android predictive back (`PopScope`, never `WillPopScope`; `android:enableOnBackInvokedCallback="true"`) and edge-to-edge layouts (system bar insets handled on every screen).
- MUST: folders with 10,000+ entries stay smooth: lazy slivers, parsing/sorting off the UI isolate above a threshold, per-path listing cache with TTL, invalidated after any mutation.
- SHOULD: image thumbnails. First read the first 64–128 KiB and extract the embedded EXIF thumbnail if present; otherwise, for files under a size cap, fetch and decode at thumbnail size (`ResizeImage` / `cacheWidth`). Disk LRU cache keyed by (server, path, size, mtime); at most 2–3 concurrent fetches; cancel when the tile scrolls off-screen; disabled on metered networks by default. Video thumbnails MAY come later.
- SHOULD: multi-select; create folder, rename, delete (with confirmation); properties sheet.
- MAY: live refresh via change notifications if the library supports them.

### 4.3 Transfers (downloads and uploads share one queue)

- MUST: a persistent queue (drift) that survives process death. Item = {direction, server, remote path, local path/URI, size, mtime, bytesDone, state, error}. States: queued → running → paused / waiting-for-network / failed / completed / cancelled.
- MUST: default concurrency 2 (configurable); per-item progress, speed (smoothed), ETA; pause / resume / cancel / retry; batch actions; a compact progress indicator in the app bar.
- Downloads, MUST:
  - Write to an app-private `.part` file. Resume with offset reads when remote size + mtime are unchanged, otherwise restart. Verify the final size.
  - Android: publish into Downloads via MediaStore (API 29+), with native file-to-stream copy (own Kotlin or a maintained plugin such as `media_store_plus`), or into a user-chosen SAF folder (persist the URI permission). API 24–28: public Downloads with `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`).
  - iOS: the app's Documents folder, visible in the Files app (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`).
- Uploads, MUST:
  - Pick files with the system picker (`file_picker`). SHOULD: receive files from the system share sheet.
  - Conflict dialog: overwrite / keep both (`name (1).ext`) / skip, with "apply to all".
  - Upload to a hidden temporary name, then rename. Use `streamWrite`. Progress = bytes written (wrap the stream if the library has no write callback). Cancel deletes the partial file. MAY preserve mtime (set it after the handle is closed).
- MUST (Android): hold a partial WakeLock and a WifiLock only while transfers or streams are active, and release them as soon as they're idle (check the current `WifiManager` lock-mode docs for which mode to use).
- Background behaviour: Android §6.2, iOS §7.
- Acceptance: kill the app mid-download → relaunch → it resumes from the offset; airplane mode mid-transfer → "waiting for network", then resumes automatically; a 5 GB file round-trips byte-identical (64-bit offsets); swiping the app away doesn't stop transfers on Android.

### 4.4 Streaming and opening media (core feature)

#### 4.4.1 Local media server (pure Dart, shared by both platforms)

- Bind `HttpServer` to `InternetAddress.loopbackIPv4` only (never `anyIPv4`), port 0 (random), `autoCompress = false`.
- URL format: `http://127.0.0.1:<port>/<token>/<id>/<url-encoded original filename>`. `token` = 128-bit random, regenerated whenever the server starts; `id` maps to (server, share, path, size, mtime) in a registry. Keep the filename with its extension last, because some players sniff the extension. Unknown token or id → 404. Never log the token. Any app on the device can reach loopback, so the token is the access control.
- HTTP semantics (RFC 9110):
  - GET and HEAD; `Accept-Ranges: bytes`.
  - Single ranges `a-b`, `a-`, `-n` → `206` + `Content-Range: bytes a-b/total` + exact `Content-Length`.
  - Unsatisfiable → `416` + `Content-Range: bytes */total`.
  - Multi-range requests → serve the first range as `206`, or `200` full (pick one, document it).
  - Strong `ETag` (from size + mtime + path), `Last-Modified`, `If-Range` honoured; `Content-Type` from the MIME map; `Content-Disposition: inline; filename*=UTF-8''…`; keep-alive supported.
- Player compatibility requirements:
  - AVPlayer starts with `Range: bytes=0-1` and requires a `206` with exactly those 2 bytes (a `200` makes it fail). It then issues many overlapping, frequently cancelled ranges and may jump to the end of the file (MP4 `moov` atom).
  - ffmpeg-based players (VLC, mpv, media_kit) usually start with `bytes=0-` and then seek.
  - Players open concurrent connections. When a client closes the socket, the SMB read for that request MUST be cancelled promptly; otherwise rapid seeking piles up reads and playback stalls.
- Data path: ranged reads through `SmbRepository` with bounded buffering (respect backpressure; memory must not grow with file size or seek count); chunks of 512 KiB–2 MiB; a small per-file read-ahead/LRU chunk cache (8–32 MiB) to absorb repeated and overlapping ranges and the head/tail probes.
- Resilience: if the SMB connection drops mid-response, reconnect and retry the read transparently within a deadline (~10 s) before failing the HTTP response.
- Lifecycle: start on demand; stop after N minutes with no active connections. On Android it lives in the background host (§3.3) under a foreground service whose notification reads "Streaming <name> · Stop".
- Subtitles: when opening a video, look for sidecar files in the same folder — same basename with `.srt .ass .ssa .vtt .sub/.idx`, including language-tagged variants (`movie.it.srt`, `movie.eng.srt`) — and register them on the server too.

#### 4.4.2 Android: open in the default player

- `ACTION_VIEW` with `setDataAndType(proxyUrl, explicitMime)` — e.g. `video/mp4`, `video/x-matroska`, `video/webm`, `video/quicktime`, `video/mp2t`, `audio/flac`; unknown → `video/*`.
- Do NOT wrap the default action in `Intent.createChooser` (that bypasses the user's default app). Offer a separate "Open with…" action that does use the chooser.
- Start the streaming foreground service before `startActivity`, while the app is still in the foreground (background FGS starts are restricted).
- Best-effort extras (other apps ignore unknown extras; verify each against the player's current docs):
  - all: `title`
  - VLC: `subtitles_location` (proxy URL of the sidecar), `position` (ms), `from_start`
  - MX Player: `subs`, `subs.name`, `subs.filename`, `subs.enable`, `position`, `return_result`
  - mpv-android: `subs`, `subs.enable`, `position`
- SHOULD: resume position. Launch through the Activity Result API. VLC returns the action `org.videolan.vlc.player.result` with the position; MX Player returns it when `return_result` is true. Persist per file and pass it back next time.
- No app can handle the intent → catch `ActivityNotFoundException` and offer the in-app player. If you pre-check with `resolveActivity`/`queryIntentActivities`, declare matching `<queries>` (Android 11+ package visibility).
- Rejected approaches (don't implement):
  - Passing `smb://user:pass@…` URLs to external players: it leaks credentials to another app, and support is inconsistent.
  - `StorageManager.openProxyFileDescriptor` content:// streaming in v1. It is a legitimate Android-native seekable alternative, but its synchronous `onRead` on a Handler thread, bridged to async Dart/FFI, is deadlock-prone. Revisit only if a target app refuses http URLs.

#### 4.4.3 Images and other files

- Gallery apps generally don't accept http URLs. Download to the cache (cancellable progress, near-instant for small files), then open:
  - Android: `ACTION_VIEW` with a FileProvider `content://` URI, `FLAG_GRANT_READ_URI_PERMISSION` and the correct MIME (e.g. `open_filex` or own Kotlin).
  - iOS: Quick Look or the share sheet.
- SHOULD: built-in viewer — swipe through the images in the current folder, pinch-zoom, prefetch neighbours, honour EXIF orientation, decode HEIC where the platform supports it.
- Other file types: same download-then-open flow by MIME type, plus a "Share" action.
- Cache: LRU with a size cap (default 500 MB, configurable) and "Clear cache" in settings.

#### 4.4.4 In-app player (Android option, iOS default)

- Behind a `PlayerBackend` interface. Preferred: `media_kit` (libmpv — MKV, HEVC, AC-3/DTS, external subtitles). Before adopting it, check its maintenance status, that its Android `.so` files are 16 KB-aligned, and that the bundled builds are LGPL. Alternative: `video_player` (ExoPlayer/AVPlayer; note AVPlayer cannot play MKV).
- Plays the same proxy URL, loads sidecar subtitles as external tracks, remembers the position.

## 5. Security and privacy

- Credentials: Keychain/Keystore only. Never in logs, preferences, crash reports, URLs or intents.
- Loopback server: token URLs, loopback-only bind, 404 on a bad token, token rotation on every start, auto-stop when idle.
- Android `network_security_config`: cleartext allowed ONLY for `127.0.0.1` and `localhost` (needed by the in-app player in our own process). Everything else stays at defaults.
- iOS ATS: `NSAllowsLocalNetworking = YES`; never `NSAllowsArbitraryLoads`.
- SMB: signing on by default; encryption option; SMB1 refused; one-time warning when connecting as guest.
- No analytics or trackers by default; store privacy forms declare no data collected.
- Logging: redaction helpers; a debug-only verbose SMB/HTTP trace; "Export diagnostics" produces a redacted log.

## 6. Android requirements

### 6.1 Build

- `targetSdk 36`. Edge-to-edge can't be opted out of when targeting 36 on Android 16, so handle insets everywhere. Predictive back as in §4.2.
- 16 KB page size: every native library you ship (libsmb2, libmpv/ffmpeg, any other `.so`) MUST be 16 KB-aligned. Check with APK Analyzer or `zipalign -v -c -P 16 4 app-release.apk`, and run on a 16 KB emulator image. Google Play blocks updates that don't comply (currently documented deadline: 1 Feb 2027 — re-check).

### 6.2 Background work

- Context: since Android 14 the cached-apps freezer freezes cached processes about 10 s after they become cached. Without a foreground service, the proxy and the transfers stop as soon as the user switches to VLC.
- Transfers: a `dataSync` foreground service (`FOREGROUND_SERVICE_DATA_SYNC`) with a progress notification.
  - When targeting 35+, `dataSync` may run at most 6 h per 24 h in the background → implement `Service.onTimeout(int, int)`: checkpoint the queue, stop within seconds, and mark items "paused – open the app to continue".
  - SHOULD (stretch, API 34+): migrate to user-initiated data transfer jobs (`JobInfo.Builder.setUserInitiated(true)`, `RUN_USER_INITIATED_JOBS`, mandatory notification). This is Android's recommended path for user-started transfers and is exempt from regular job quotas. There is no Jetpack wrapper, so it's custom Kotlin.
- Streaming: a separate foreground service for the proxy.
  - Don't use `dataSync` here: the 6 h cap would cut a long viewing session.
  - Choose `specialUse` (with a `PROPERTY_SPECIAL_USE_FGS_SUBTYPE` explaining "loopback HTTP proxy that streams a user-selected LAN video to the user's chosen player app") or `mediaPlayback`.
  - Write an ADR and flag it for human review: Google Play requires a Play Console declaration (with a demo video) for each foreground service type.
- Foreground services start only from a user action while in the foreground. Request `POST_NOTIFICATIONS` (13+) at the first transfer/stream with a rationale. If it's denied the service still runs, but tell the user the progress notification will be hidden.

### 6.3 Manifest checklist

`INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE` (discovery), `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `FOREGROUND_SERVICE_SPECIAL_USE` (or `_MEDIA_PLAYBACK`), `POST_NOTIFICATIONS`, `WRITE_EXTERNAL_STORAGE` with `maxSdkVersion="28"`, later `RUN_USER_INITIATED_JOBS` and `ACCESS_LOCAL_NETWORK` (§6.4). Plus: FileProvider, `<queries>` if pre-checking intents, `network_security_config`, backup/data-extraction rules excluding secure storage, `enableOnBackInvokedCallback`.

### 6.4 Android 17 readiness

Apps targeting API 37 need the runtime permission `ACCESS_LOCAL_NETWORK` (in the NEARBY_DEVICES group) to reach LAN hosts; on Android 16 it was opt-in only. Implement the flow now, gated on SDK/target checks: rationale screen before the first connection, a dedicated "local network permission denied" error, and a re-request path. Declare the permission, test with `targetSdk 37` on an Android 17 image, and confirm the loopback proxy is unaffected.

## 7. iOS requirements

- Info.plist: `NSLocalNetworkUsageDescription` (mandatory — recent iOS versions don't show the prompt without it), `NSBonjourServices` = [`_smb._tcp`] if discovery is enabled, ATS `NSAllowsLocalNetworking`, `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`.
- Local network permission: the prompt appears at the first LAN connection attempt, and there is no reliable API to query the status. When a connection to a private address fails with "no route / offline"-type errors, show guidance to Settings › Privacy & Security › Local Network.
- Media: iOS has no system-wide "default player" for http URLs, and a backgrounded app is suspended, which kills the proxy. So: in-app player by default, plus "Open in…" (share sheet / `UIDocumentInteractionController`) after downloading. Don't hand a live proxy URL to another app.
- Background transfers: `beginBackgroundTask` for a short grace period; on iOS 26+, `BGContinuedProcessingTask` for user-initiated transfers (with system progress UI). Treat it as best effort: it can expire, so checkpoint and resume on the next foreground. Below iOS 26, transfers pause when the app is suspended and resume on return.
- SMB sockets die during suspension → reconnect on resume (the pool handles it; surface the state in the UI).

## 8. UX requirements

- Material 3, dynamic colour, light/dark; responsive layouts (MAY: two-pane on tablets/foldables).
- Every screen has loading (skeleton), empty, error (retry + details) and offline states.
- Settings: default open action (external app / in-app), cache size, transfer concurrency, show hidden files, thumbnails on/off (off on metered networks by default), SMB defaults, licenses, about, export diagnostics.
- Accessibility: semantic labels, 48 dp touch targets, text scaling to 200 %, complete TalkBack/VoiceOver traversal, sufficient contrast.
- i18n: every string in ARB (en, it), plurals, locale-aware sizes and dates.

## 9. Code quality

- `very_good_analysis` (or the strictest `flutter_lints`), zero warnings.
- Immutable models; sealed `Result`/`Failure` types; exceptions never cross layer boundaries.
- DI through Riverpod; no singletons with hidden state.
- dartdoc on public APIs; `README.md`; ADRs in `docs/decisions/`; `KNOWN_LIMITATIONS.md`.
- MAY: GitHub Actions running analyze, tests, unsigned Android/iOS builds and a 16 KB alignment check.

## 10. Testing and verification

### 10.1 Unit tests

Range parser (`bytes=0-1`, `-n`, `a-`, `a>b`, beyond EOF, multi-range, garbage), If-Range/ETag, MIME map, `SmbPath` (Unicode, separators, `..`), conflict naming, transfer state machine (including resume decisions), every error mapping, subtitle matching.

### 10.2 Streaming server tests (against `FakeSmbRepository`)

Full GET, HEAD, ranges, 416, bad token, 10 concurrent range requests, client abort cancels the underlying read (assert that the fake saw the cancel), slow consumer keeps memory bounded, SMB failure mid-stream recovers via reconnect.

### 10.3 Integration tests (real Samba in Docker)

- Ship a `docker-compose.yml` using a maintained image (e.g. the official `quay.io/samba.org/samba-server` or `crazymax/samba`). Tests skip when it isn't running.
- Shares: `public` (guest), `private` (user/password), `signed` (`server signing = mandatory`), `encrypted` (`smb encrypt = required`).
- Dataset: Unicode names (accents, emoji, NFD), names containing spaces `#` `%` `?`, a 10,000-file folder, a 5 GB sparse file, MP4 with `moov` at the end and a faststart MP4, MKV with an `.srt` sidecar, JPEG with an EXIF thumbnail, HEIC.
- Publish on host port 1445 (445 is often taken or privileged). The Android emulator reaches the host at `10.0.2.2:1445`; the iOS simulator at `127.0.0.1:1445`.

### 10.4 UI tests

Widget/golden tests for every key screen state. MAY: end-to-end tests with `patrol` (handles native permission dialogs).

### 10.5 Manual QA matrix (checklist in README)

- Servers: Windows 11 24H2 Pro share (signing required, guest blocked), Synology/QNAP/TrueNAS, Linux Samba 4.x, macOS file sharing.
- Players: VLC, MX Player, mpv-android, the device default, the in-app player.
- Scenarios: seek-heavy playback, 4K HEVC, airplane mode mid-transfer, Wi-Fi ↔ mobile switch, rotation during a transfer, swiping the app away during a transfer, low storage, 16 KB emulator, Android 17 image with `targetSdk 37`, iOS with local network denied.

### 10.6 Performance budget (report measured numbers each milestone)

- 1,000-item folder listed in under 1 s on LAN.
- External player shows the first frame in under 2 s; seeks take under 2 s on Wi-Fi 5.
- 1 GB download/upload throughput over Wi-Fi (server on gigabit Ethernet), compared with a desktop copy of the same file as a reference.
- App memory stays flat during a 10-minute 4K stream with frequent seeks.

## 11. Milestones

- **M0 — Spike and decisions.**
  - Project skeleton.
  - `dart_smb2` against the Docker matrix: signing, encryption, guest, 5 GB offsets, Unicode, throughput.
  - A minimal loopback range server streaming a file to VLC and MX Player (Android) and AVPlayer (iOS simulator).
  - 16 KB alignment check of every `.so`.
  - Foreground service type decision.
  - Output: ADRs and a go/no-go on `dart_smb2` (fallback per §3.4).
- **M1 — Servers and read-only browsing:** secure storage, error mapping, l10n, theming, edge-to-edge, predictive back.
- **M2 — Transfer queue and downloads:** background host and foreground service, notifications, resume, MediaStore / Documents.
- **M3 — Uploads,** conflict handling, file operations.
- **M4 — Streaming hardening:** Android external-player handoff (subtitles, resume), in-app player, image viewer and open-with-default-app, media cache.
- **M5 — Polish:** discovery, thumbnails, Android 17 local-network flow, iOS background task, accessibility pass, licenses screen, diagnostics, README and QA checklist. Stretch: UIDT migration.

Each milestone report contains: summary; files added/changed; exact commands to run and verify; test results; measured performance numbers; deviations with ADR links; open questions for the human.

## 12. Global definition of done

- `flutter analyze`: 0 issues. All tests green. Release builds succeed for Android and iOS.
- Every MUST is implemented, or listed in `KNOWN_LIMITATIONS.md` with the reason.
- An automated test proves that no credentials or tokens reach the logs.
- 16 KB alignment check passes.
- README complete (setup, build, Docker test server, architecture, per-platform limitations).

## 13. Your first reply

1. Restate the scope in at most 10 bullets, plus your assumptions.
2. A package table: name, version verified on pub.dev, purpose, license, native code (yes/no, 16 KB status).
3. Ranked risks and how M0 retires each one.
4. Questions that block M0 (or "none"). Then start M0.

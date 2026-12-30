# Feasibility study: the December 2026 product review

**From:** Lead Engineering  **To:** Product Engineering
**Date:** 2026-12-30  **Branch:** `feature/product-review-2026-12`
**Answers:** `docs/reports/product-review-2026-12.md`
**Companion:** `docs/plans/architecture-and-development-plan-2026-12.md`

Evidence rule used throughout: a claim is *verified* when I read the code, ADR or package source named next to it. Anything else is marked **[unverified]**. Nothing was run on a device or a NAS for this study. The dart_smb2 facts come from `~/.pub-cache/hosted/pub.dev/dart_smb2-0.5.2/` (source and CHANGELOG), not from its README.

Effort is in **engineer-weeks (ew)**: one engineer, including tests, l10n (en and it), the accessibility test, and the device-verification gate where the row needs one. It replaces the S/M/L guess in the report.

## 1. Corrections to the product report

| # | Report says | What the code says | Effect |
|---|---|---|---|
| C1 | F1: "The `recursive` flag already exists in `smb_repository.dart`." | It exists only on `mkdir` and `delete` (`smb_repository.dart:420-445`). `SmbRepository` has no walk, no copy and no tree download. | F1 has no head start in the abstraction. The head start is in dart_smb2 (see C3). |
| C2 | F2: "SMB can do server-side copy, so a same-server copy need not cross the phone." | True for **one share**, not one server. dart_smb2's `Smb2Pool` is bound to a single share (`Smb2Pool.connect(share:)`, used at `dart_smb2_repository.dart:123`) and `copy`/`copyTree` take two paths inside it. Copy between two shares, or two servers, has no server-side path in this API. | "Same-server first" becomes "same-share first". |
| C3 | Q1 treats copy, walk and rename-across-directory as open questions. | All three exist in 0.5.2: `copy`, `copyTree` (server-side FSCTL_SRV_COPYCHUNK_WRITE, 16 MiB a request, falls back through the phone when the server refuses), `streamDirectory(recursive:)`, and `rename` (move, same share). See section 4, Q1. | F1 and F2 are mostly a wrapping and queueing problem, not a protocol one. |
| C4 | F4: "Select-all is not confirmed in the code I read." | It exists: `browser_screen.dart:178-180` and `selection_controller.dart:64`. Missing: invert, range select, drag-select. | F4 shrinks from S to XS. |
| C5 | Section 3.1/3.3/3.5 propose T3 (folder sync, camera upload), M4 (cast) and iOS Files provider as candidates. | The spec lists all three as **non-goals for v1** (`flutter-smb-client-prompt.md:31`), and `KNOWN_LIMITATIONS.md:601-614` repeats it. | They are not "go/no-go on engineering"; each needs a spec amendment first (proposed ADR 0039). |
| C6 | Section 2: "mDNS discovery (suggests, never connects)" as a strength; N5 says mDNS misses Windows hosts. | Discovery has **never run on a real network** (`KNOWN_LIMITATIONS.md:616-630`). The premise of N5 is untested. | N5 must start with a device measurement. |
| C7 | Wave 1 "about 6 to 8 weeks". | The Wave 1 rows sum to about 20 ew on my estimates (section 3). With three engineers and a shared foundation that is 8 to 10 calendar weeks. | Plan accordingly. |
| C8 | P3 Wake-on-LAN is S. | A magic packet needs the NIC's MAC address. `ServerRows` stores none (`app_database.dart:22-71`), and Android 10+ does not let an app read the ARP table **[unverified on target devices]**. It needs a schema column, a form field and a "learn MAC" story. | S becomes S-M (1.5 ew). |
| C9 | M3 video thumbnails: effort M. | `KNOWN_LIMITATIONS.md:635-644` records why it was not done: libmpv per tile means sixty instances for a grid. It is a design problem, not an implementation one. | Spike first. |
| C10 | Section 3.6 lists the share sheet and MediaStore as never run on a device. | The 2026-12-08 session ran the job and MediaStore publishing end to end (`docs/reports/device-verification.md`). Several `KNOWN_LIMITATIONS.md` headings are stale (lines 475, 494, 747: "never run / never scheduled"). The share sheet, the external-player handoff, the in-app player and iOS remain unrun. | Docs hygiene ticket (DOC-1); gates are narrower than the report says. |
| C11 | Report path `download_entry_action.dart:27`. | The file is `lib/features/transfers_ui/ui/download_entry_action.dart`, and the snackbar is at line 27. The browser menu also disables the item (`browser_screen.dart:390`). | Cosmetic. |

Checked and correct: uploads do not resume (ADR 0014); downloads verify size before publishing and validate size, mtime and part-file length on resume (`download_worker.dart:139,204-226`); the UI polls every 750 ms (`KNOWN_LIMITATIONS.md`, ADR 0026); dynamic colour is asked for by the spec and absent (`KNOWN_LIMITATIONS.md` "Dynamic colour"); the in-app player has a slider and a subtitle label only (`player_screen.dart:205,250`); the image viewer swipes through a folder (`image_gallery.dart`). The README claim that folders were deferred to M3 I did **not** check; the matching `KNOWN_LIMITATIONS.md:514-531` entry I did.

## 2. Verdicts

Verdicts: **GO**, **GO-WC** (go with changes), **SPIKE** (timeboxed investigation before commitment), **NO-GO** (not now, reason given). Wave is my recommendation, see section 5.

| # | Item | Verdict | ew | Wave | Hard dependency | Main risk |
|---|---|---|---|---|---|---|
| F1 | Folder download and upload | GO-WC | 5.0 (dl 3.5, ul 1.5) | 1 | Operation model (ADR 0030/0031); migration tests | 10k-row queue UI and polling cost; destination API has no sub-folder |
| F2 | Copy and move | GO-WC | 4.5 (move 0.5, same-share copy 1.5, cross-share/server 2.5) | 1 same-share; 2 cross | F1 foundation | Cross-share copy goes through the phone and needs a stream pipe |
| F3 | Recursive search | GO-WC | 2.5 | 2 | `walk` in `SmbRepository` | Unbounded NAS trees; battery |
| F4 | Select all, invert, range, drag | GO | 0.3 | 1 | none | none |
| F5a | Upload resume | SPIKE | 1.0 spike, 2.5 build | 3 | ADR 0014 amendment | Trusting bytes we did not write |
| F5b | Integrity check | GO-WC | 1.0 | 3 | none | Reads the file back; opt-in only |
| N1 | Favourites | GO | 1.5 | 1 | schema v6 | Identity when a server is deleted |
| N2 | Recents and continue watching | GO | 1.5 | 1 | schema v6, `ResumeRows` | Privacy: needs a clear-history path |
| N3 | Adaptive two-pane | GO | 2.5 | 3 | none | Linux and tablets only verifiable by screenshots |
| N4 | Dynamic colour | GO-WC | 0.5 | 1 | new dependency, exact pin | Package not verified against the pinned SDK |
| N5a | Subnet scan on request, QR/link profile import-export | GO-WC | 3.0 | 2 | none | Local-network permission flow on Android 17 (unrun) |
| N5b | NetBIOS or WS-Discovery | SPIKE | 1.0 spike | 2 | N5a measurement | UDP broadcast under the Android local-network rule |
| M1 | Playlist and autoplay | GO-WC | 3.0 | 2 | PlayerBackend change (ADR 0036/0037) | External players only get one URL |
| M2 | In-app player controls | GO-WC | 7.0 (tracks and speed 1.5, gestures 1.0, subtitle style 0.5, PiP 1.5, background audio 2.5) | 2 | M1; first on-device decode | Player has never decoded on a device; new foreground type |
| M3 | Video thumbnails | SPIKE | 1.0 spike, 3.0 build | 2 | none | Sixty libmpv instances; bytes read per tile |
| M4 | Cast | NO-GO | 0 | none | Spec amendment | Proxy is loopback-only by design (ADR 0004) |
| T1a | Wi-Fi only, concurrency, reorder | GO | 2.0 | 1 | Settings screen | Metered-detection is an approximation (`KNOWN_LIMITATIONS.md:646`) |
| T1b | Bandwidth cap | GO-WC | 1.0 | 2 | worker change | Throttling an FFI read loop |
| T1c | Schedule, charging-only | NO-GO | 0 | none | WorkManager-style scheduling, none in tree | Scope; defer |
| T2 | Offline files | GO-WC | 3.5 | 3 | F1, schema v7 | Freshness semantics, storage accounting |
| T3 | Folder sync, camera upload | NO-GO | 0 now; 6+ later | none | Spec amendment, product decision | Conflicts, deletes, battery |
| T4a | Transfer details and history | GO | 1.5 | 2 | operation model | none |
| T4b | Push-based progress | SPIKE | 1.0 spike, 1.5 build | 1 | none | Needs a Kotlin bridge between two engines |
| T4c | Background isolate logs in the export | GO | 1.0 | 2 | none | Log volume in the DB |
| P1a | Android DocumentsProvider, read-only | SPIKE then GO-WC | 2.0 spike, 5.0 build | 3 | T4b, P4, F1/F2 model | Engine cold start per call, `ProxyFileDescriptor` |
| P1b | DocumentsProvider write support | GO-WC | 3.0 | 3 (late) | P1a | Concurrency with the transfer queue |
| P1c | iOS Files provider | NO-GO | 0 | none | Spec non-goal; iOS has never compiled | Extension is a separate process |
| P2 | Shortcuts, tile, widget | GO-WC | shortcuts 1.0; tile 1.0; widget 2.0 | 2 (shortcuts); tile and widget 3 | N1 | Widget needs native UI, not Flutter |
| P3 | Wake-on-LAN | GO-WC | 1.5 | 1 | schema v6 | MAC discovery |
| P4 | App lock | GO-WC | 2.0 | 2 (before P1) | new dependency | Lock vs background work vs provider |
| P5 | Share out | GO | 1.0 | 2 | none | An SMB path is not shareable without credentials |
| Q | Device and quality gates (section 3.6) | GO | 3.0 (Wave 1 share) | 1, ongoing | a phone, a NAS | Needs hardware, not code |

## 3. Reasoning by row

### F1 Folder download and upload (GO-WC)

What exists: `streamDirectory(path, recursive: true)` lists a tree with worker isolates, cancellable, with loop protection by file id and a 256-level depth cap (`pool/trees.dart:402`, doc comment above it). It skips symlinks.
What the app has: one `TransferItem` per file, with `serverId`, `share`, `remotePath`, `localTarget` and a 4-state-plus machine (`transfer_item.dart`). `TransferQueue._defaultWorkerFactory` switches only on direction (`transfer_queue.dart:759`).
What is missing, verified:
- `SmbRepository` has no walk (`smb_repository.dart`). `FakeSmbRepository` (596 lines) must grow the same method or every test over the fake breaks.
- `DownloadDestination.publish({partFile, fileName})` has no relative-directory parameter (`download_destination.dart`). A folder tree needs `relativeDir`. For MediaStore it maps to `RELATIVE_PATH`; for a SAF tree it needs `createDirectory` **[unverified in `MediaStoreWriter.kt`; not read]**.
- `TransferRows` has no parent. `KNOWN_LIMITATIONS.md:514-531` already lists the three needs: enumerate before starting, shared parent so cancel cancels children, and a decision about partial results.
- `watchAll` and the 750 ms poll re-read the whole table (ADR 0026). At 10,000 child rows this is the failure mode, not a detail.
- Schema migrations have **no tests** (a search of `test/` for `schemaVersion` and `migrat` found nothing). A third migration on a table users already have rows in should not ship without one.
Decision: parent `operation_rows` plus leaf transfer items (architecture doc, section 2). Upload of a folder is cheaper than download because `mkdir(recursive:)` exists (`dart_smb2_repository.dart:729`) and `UploadWorker` already handles conflict policy. The picker side (`file_picker` 13.5.0 folder pick, Android SAF tree traversal) is the unknown: **[unverified]**.

### F2 Copy and move (GO-WC)

- **Move inside a share:** `SmbRepository.rename` already takes two arbitrary paths (`smb_repository.dart:431-437`) and `dart_smb2_repository.dart:759` forwards them to `pool.rename`, which the library documents as "Renames or moves". The only change is the UI and an existence check for the target; `FileOperations.rename` today builds the target from the same folder (`file_operations.dart:90-130`). 0.5 ew.
- **Copy inside a share:** `pool.copy` and `pool.copyTree` do server-side copy and fall back through the phone once a server refuses, remembering the refusal (`pool/server_copy.dart`, `_serverCopyRefused`). Needs `SmbRepository.copy`. As a queue item it runs on the same worker/lifecycle as transfers because a 50 GB copy still takes minutes and must survive the UI. 1.5 ew.
- **Copy or move across shares or servers:** no server-side path. Implement as `openRead` of the source piped into a write on the target. The interface has `openRead` but the write side takes a **local file** (`upload(localPath, ...)`, `smb_repository.dart:411`). Two options: temp-file staging (simple, doubles disk use, there is already a staging directory for uploads, ADR 0015) or add `streamWrite` to the interface (dart_smb2 has `Smb2Pool.streamWrite`, `pool/transfers.dart:228`). Recommendation: add `streamWrite`; staging a 20 GB file on a phone is the wrong default. Move across shares is copy then delete and must never delete before the copy is verified. 2.5 ew.
- `KNOWN_LIMITATIONS.md:601` lists "multiple simultaneous servers in one browsing session" as not in v1, but `SmbSessionManager` already holds one repository per `poolKey` (`smb_session_manager.dart:71`), and the transfer queue opens sessions by `(serverId, share)` (`transfer_sessions.dart:32`). So a two-server operation is possible in the data layer; the UI to pick a destination across servers is new and is what the "limitation" really constrains.

### F3 Search (GO-WC)

`streamDirectory` is a stream that lists further only when the listener asks (`trees.dart` doc: "lists further only when the listener asks for more"), and cancellation is honoured. That is exactly the shape needed. It does not need the transfer engine. Bound and placement are in Q2.

### F5 Upload resume and integrity

ADR 0014 left option 3 open. dart_smb2 offers the parts: `openFileWrite(path, temporary:)`, `writeToHandle`, `writeFileRange` (`pool/calls.dart:170-260`). A resumable protocol would be: write to a deterministic temp name derived from the item id (not random), store the committed offset in the row, on resume `stat` the temp and compare to the stored offset and mtime, and refuse to append if they disagree. What I cannot tell from here is whether `uploadFile`'s random temp name is part of its atomic-rename guarantee **[unverified: I read only the doc comment]**. Hence SPIKE. Integrity: hashing means reading the whole file back; offer it as a per-item opt-in only. Size is already verified before publishing a download.

### N1, N2

`ResumeRows` is keyed `(serverId, share, path)` with no foreign key on purpose (`app_database.dart:180-208`), so recents can reuse that identity. Favourites should **not** reuse "no foreign key" blindly: a favourite of a deleted server is junk, so use the same FK-cascade as `TransferRows`. Details in the architecture doc, section 5.

### N4

The theme already takes an optional `ColorScheme` (`KNOWN_LIMITATIONS.md` "Dynamic colour"; `AppTheme.light`/`dark`; test in `test/app/theme_test.dart`). Needs `dynamic_color`, an async read at startup, and an exact pin per the pubspec rule. I did not find `dynamic_color` in the local pub cache, so its compatibility with the pinned SDK is **[unverified]**. Alternative if it is not compatible: a tiny Pigeon call reading `Resources` system colours on API 31+.

### M1 Playlist and autoplay

- The in-app backend is `MediaKitPlayerBackend` and media_kit 1.2.6 has a full playlist API: `add`, `remove`, `next`, `previous`, `jump`, `move`, `setPlaylistMode`, `setShuffle` (`media_kit-1.2.6/lib/src/player/player.dart:192-251`). Verified.
- `PlayerBackend` (`player_backend.dart`) has `open(Uri)` for one URL and nothing else.
- **Constraint the report missed:** every URL the proxy serves is `/<token>/<id>/<filename>`, and the server stops itself after 5 idle minutes (`local_media_server.dart:60` `idleTimeout`). Publishing 40 episodes up front would register 40 resources; publishing lazily needs a "next" call back into `StreamingSession.publish` at track change. The architecture doc handles this with a `MediaSource` resolver rather than a list of URLs.
- **External players:** the default Android path hands one URL to VLC or MX Player via `ACTION_VIEW`. Autoplay-next there depends on those players' own playlist intents **[unverified]**. So M1 on Android with an external default is "none unless the user picks the in-app player". That is a product decision to surface, not an engineering gap.

### M2

All of tracks, rate, PiP and background audio are new surface. Background audio is the expensive one: a `mediaPlayback` foreground-service type is a **third** service type next to `dataSync` and `specialUse` (ADR 0001, ADR 0017), needs a Play Console declaration (`docs/release/play-console-declarations.md`), and an `audio_service`-style media session. The in-app player has **never decoded on a device** (`KNOWN_LIMITATIONS.md:386`), so M2's first ticket is that device check, not code.

### M4 Cast: NO-GO

ADR 0004 and spec section 5 make the proxy loopback-only with a per-start random token. A Chromecast or DLNA renderer is a different host on the LAN and cannot reach `127.0.0.1`. Casting means binding to the LAN, which reverses the central security decision, plus a cast SDK. Spec non-goal. Revisit only as its own product decision.

### T1

Concurrency exists as a constructor argument (`transfer_queue.dart:118`, default 2) and is not user-settable (`KNOWN_LIMITATIONS.md:568`). Network-aware parking exists: `_onConnectivityChanged`, `_parkForNetwork`, `waitingForNetwork` state (`transfer_queue.dart:642-690`). Wi-Fi-only is a policy check at that point, not a new mechanism. Bandwidth cap needs a throttle between the SMB read and the part-file write **[unverified where `DownloadWorker` consumes `openRead` vs `downloadToFile`; I read lines 1-80 and the restart logic only]**. Schedule and charging-only need exact-alarm or WorkManager machinery that is not in the tree. No-go for now.

### T2

Builds on F1 (an offline folder is a recursive operation with a freshness policy) and on the download destination. Freshness is the `RestartReason.sizeChanged` and `modifiedTimeChanged` logic already in `download_worker.dart:204-213`, re-applied to a finished file. Needs `offline_rows` and a storage accounting screen.

### T3: NO-GO for engineering now

Spec non-goal. The schema question is answered in Q4: it would be a *different* model (a rule and a manifest of known remote/local state), not rows in `transfer_rows`. Do not start without a written conflict and deletion policy.

### T4

- **Push-based progress (spike).** Verified: no `android:process` appears anywhere in `AndroidManifest.xml`, so the Activity, the job service, the foreground service and the application share one process. ADR 0026 said there is no channel, which is true of `flutter_foreground_task`'s channel; it does not rule out an in-process Kotlin singleton that both engines talk to through Pigeon (`SambaGoApplication.registerAppChannels` already registers app channels on every engine, `SambaGoApplication.kt:39`). Spike: a `QueueRevisionBridge` that the job engine pokes and the UI engine listens to. This also gives the DocumentsProvider an engine-to-engine path.
- **Logs from background isolates:** a bounded `log_rows` table the isolates write to and the export reads. 1.0 ew.
- **History:** `clearFinished` exists (`transfer_repository.dart:48`); history is mostly UI plus keeping terminal rows with their `failure*` columns, which are already stored (`app_database.dart:148-154`).

### P1 DocumentsProvider

See architecture doc, section 6, for the model. Feasibility verdict: **Android is feasible and is the right long-term bet, but not in Wave 1 or 2.** The provider runs in the app process, so credentials do not cross a process boundary (answer to Q3). The costs are an engine cold start per process start and `openProxyFileDescriptor` for random-access reads (which ADR 0004 explicitly deferred). iOS: NO-GO. The spec excludes it, an iOS File Provider is a separate extension process with its own sandbox, and the project has never compiled any Swift (`KNOWN_LIMITATIONS.md:690`).

### P2 to P5

- P2 shortcuts: static or dynamic shortcuts are a manifest and a small Kotlin class; tile and widget need native code and cold-start of Dart. The widget is not a Flutter widget. Value is low until N1 exists.
- P4: no `local_auth` in `pubspec.yaml`. The lock must decide what it covers: the UI only (transfers continue, as a user would expect) or also the DocumentsProvider (it must, or the lock is theatre). Hence P4 before P1.
- P5: an `smb://host/share/path` string without credentials is what a user can copy; sending a file out already works via the media cache plus `share_plus`/`open_filex` **[unverified: audit not performed]**.

### Section 3.6 gates

Not features, but they set the cost of everything above. In particular: seven silent failures in one device session (`docs/reports/device-verification.md`); the pattern in ADR 0026 (a string compare that was permanently false while tests were green); and `skip:` read at declaration time silently skipping integration tests for three milestones (memory note). So every ticket in the plan carries a device gate, and every new integration test must fail loudly when its server is absent.

## 4. Answers to the seven questions

**Q1. What does dart_smb2 0.5.2 expose?** (Verified in source.)

| Need | API | Notes |
|---|---|---|
| Server-side copy of a file | `Smb2Pool.copy(source, destination, overwrite:, onProgress:, cancelToken:)` (`pool/transfers.dart:506`) | FSCTL_SRV_COPYCHUNK_WRITE via `copyChunks` (`client/pool_io.dart:49`), 16 MiB a request (`pool/server_copy.dart:11`). If the server refuses (not supported, or not allowed on the share) it falls back to copying through the phone and remembers the refusal for that pool. Temp-file then rename, removed on failure or cancel. Errors with `isADirectory` for a folder. |
| Server-side copy of a tree | `copyTree(source, destination, overwrite:, onProgress:)` (`pool/trees.dart:259`) | Lists first so progress has a total, merges directories, copies files in parallel up to the pool's transfer workers, skips symlinks, on failure starts nothing further and **leaves what was copied**. |
| Walk | `streamDirectory(path, recursive: true)` (`trees.dart:402`) | Lazy, cancellable, loop-safe by file id, depth cap 256 (`notSupported` beyond). |
| Rename or move | `rename(old, new, overwrite:)` (`pool/calls.dart:68`) | Same share only. Not retried after a network failure (the app already confirms by `exists` at `dart_smb2_repository.dart:766-790`). |
| Recursive delete | `rmdir(path, recursive: true)` | Already used. Refuses trees with same-directory symlinks (`trees.dart:85` doc). |
| Directory change watch | `watch(...)` (`pool/watch_stream.dart:43`) | Would give live refresh of the browser. Not needed by any row; noted. |

Not exposed: copy between shares or servers; a cross-tree copychunk. Copy of 0 bytes or of a sparse file is **[unverified]**. The app's seam hides all of this; none of it is on `SmbRepository` yet. **Is a cap needed?** For same-share copy no. For cross-share copy (through the phone) the cost is the file's size in both directions, so show the size before starting and require confirmation above a threshold (proposal: 1 GiB, a setting).

**Q2. Bound and placement for a recursive search walk.**
Proposed defaults, all constants in one config object: 20,000 entries visited, 45 s wall clock, depth 12, **zero file bytes read** (names and metadata from the listing only; content search is out of scope). Stop with a "partial results, N folders not searched" banner and offer "continue". Placement: **the UI isolate, consuming `streamDirectory`**. The listing already runs on the pool's worker isolates, so the UI isolate only receives entries; matching is a cheap string test on already-decoded names (`EntryView` sorts 10,000 entries in 1.7 ms per `KNOWN_LIMITATIONS.md` Performance). It must not run in the transfer-job engine: search is not durable work, and a job that "ends itself when the queue drains" (ADR 0026, `emptyGrace`) is the wrong host. Hold a cancel button and a foreground-only rule; stop on `AppLifecycleState.paused`. Per-share cache of the last walk is a later optimisation. Cost on a 100,000-file share is the real unknown **[unmeasured; needs the device gate]**.

**Q3. Can a DocumentsProvider reach SMB and credentials without waking the whole engine?**
- A `DocumentsProvider` is a `ContentProvider`; Android creates it when the process starts, before any Activity. No `android:process` is set for any component (verified), so it would run in the one app process. Credentials are read from `flutter_secure_storage` by Dart code (ADR 0009, `lib/core/credential_store.dart`); the provider never needs a password in Kotlin if Dart does the SMB work.
- It **does** need a Flutter engine: SMB lives in Dart over FFI. The job service already shows how: build a `FlutterEngine`, register app channels (`SambaGoApplication.registerAppChannels`), run an entry point that builds a runtime from scratch (`TransferRuntimeBuilder.build`). Cold start is hundreds of milliseconds to seconds **[unmeasured]** and memory is a second engine's worth.
- **Native SMB (smbj on Android) is rejected:** it would duplicate the SMB stack and a second credential reader behind the seam ADR 0002 was designed to keep single, and it adds a Java dependency and licence set. The seam allows it; I recommend against it.
- "Credentials never leave the app" holds: the provider shares the app's UID and process; other apps receive document metadata and file bytes only, through `ParcelFileDescriptor`. What changes is *who can ask for bytes*: any app the user lets pick a document gets a URI grant, so the lock (P4) and an explicit per-server "expose in other apps" toggle (default off) are conditions.
- Random access for large files needs `StorageManager.openProxyFileDescriptor` with a `ProxyFileDescriptorCallback`: `onRead(offset, size, data)` calls into Dart per read. ADR 0004 noted this as the road not taken for streaming. That is the technical heart of the spike.

**Q4. Does `transfer_rows` generalise to sync? How do we get push-based progress?**
- Sync jobs: no. A sync job is a *rule* plus a *manifest* of last-seen remote and local state; it produces transfers, it is not one. Keep `transfer_rows` for leaf byte-moves and add `operation_rows` (needed for F1 anyway). A future sync feature adds `sync_rule_rows` and `sync_manifest_rows` that **create operations**; nothing in the operation model needs to change for that, which is the test of a good generalisation.
- Push-based progress: see T4 above. Verified premise: one process. Spike: in-process Kotlin bridge with a Pigeon `FlutterApi` on the UI engine and a `HostApi` on the job engine, carrying only an integer revision (as ADR 0011 already does for the foreground service). If the spike fails, fall back to `PRAGMA data_version` polling at 2 s, which is cheaper than re-reading the table **[unverified that drift exposes it cheaply]**.

**Q5. `PlayerBackend` with queue and track APIs, or media_kit owns the playlist?**
Keep `PlayerBackend` as the abstraction and extend it (ADR 0019 chose it so every player test runs on a fake because libmpv is not loadable on a test host). media_kit's playlist stays **inside** `MediaKitPlayerBackend` as an implementation detail; the interface exposes a backend-neutral `PlaybackQueue` and `TrackInfo`. Reasons: (1) the fake backend needs to model next/previous or no test of autoplay is possible; (2) URLs are tokenised and expire with the proxy idle timeout, so the *app* must own the list of what to play and resolve each item lazily; (3) resume positions are per file in `ResumeRows`, which only the app knows. API sketch in the architecture doc, section 4.

**Q6. iOS scope while it is uncompiled?**
Do not gate Android features on iOS. Do gate **iOS claims**. Rule: every ticket is delivered cross-platform-clean in Dart (no `dart:io`-only assumptions where iOS differs) with the native part written Android-first; iOS native parts are written only when a macOS build exists to compile them. Items that need native code and are **Android-only by decision**: P1, P2, background audio, PiP. Items that are pure Dart and ship on both: F1-F4, N1, N2, N3, T1a, M1 (in-app). F1's destination on iOS is the app Documents folder (`UIFileSharingEnabled`, `KNOWN_LIMITATIONS.md:690`), written but uncompiled. An "iOS compile and smoke test" ticket should be scheduled once, as the first thing done when a Mac is available, before any new Swift.

**Q7. Licensing?**
- Nothing in the roadmap adds an LGPL component. media_kit stays as is (LGPLv3 ffmpeg, dynamic, ADR 0019; attribution in `lib/core/licenses.dart`).
- WoL is a UDP packet from `dart:io`; no library. NetBIOS name query is also hand-written UDP. WS-Discovery is SOAP over UDP, hand-written or a package **[none evaluated]**.
- Cast SDKs are the only licence-sensitive item (Google Cast SDK is proprietary, Play-restricted terms) and are out via M4 no-go.
- New dependencies to evaluate with the same exact-pin and licence-screen rule (`pubspec.yaml` header; `test/core/licenses_test.dart`): `dynamic_color` (N4), `local_auth` (P4), a media-session package (M2). I did not review their licences.

## 5. Revised roadmap and the P1 question

The report's waves hold, with four changes.

1. **Wave 0 (about 3 ew, before anything else):** DOC-1 stale docs, MIG-1 migration test harness, QA-1 device runbook and a physical phone plus NAS, T4b spike. These are the "why did seven things fail silently" insurance.
2. **Wave 1** loses P3 and N4 to the tail (cheap, independent) and gains the F1/F2 foundation as its critical path. About 19 ew.
3. **Wave 2** gains P4 (app lock) as a prerequisite for Wave 3's P1, and keeps M1/M2/M3/F3/N5.
4. **Wave 3: P1 stays late, and splits.** Spike P1a early (during Wave 2) because it is cheap (2 ew) and decides the engine model; build read-only after P4 and T4b land. T2 and F5 follow. T3 and M4 are removed from the roadmap pending spec amendments.

**Does P1's cost change the picture?** It confirms the order rather than changing it: P1 depends on the operation model (copy/move/delete from other apps map to the same `SmbRepository` calls), on the push-based channel (T4b), and on the lock (P4). Starting it first would build it on three foundations that do not exist yet. Recommend: **spike in Wave 2, build in Wave 3, Android only.**

| Wave | Contents | ew |
|---|---|---|
| 0 | DOC-1, MIG-1, QA-1, T4b spike | 3 |
| 1 | F1, F2 (same-share), F4, N1, N2, T1a, N4, P3 | about 19 |
| 2 | F3, F2 cross-share, M1, M2, M3, N5, P2 shortcuts, P4, P5, T1b, T4a, T4c, P1a spike | about 28 |
| 3 | P1a/b, T2, F5, N3, P2 tile and widget | about 20 |
| Total | | about 70 ew |

## 6. Unverified, collected

- `MediaStoreWriter.kt` support for nested relative directories (F1).
- `file_picker` 13.5.0 folder-pick behaviour on SAF trees (F1 upload).
- How `DownloadWorker` consumes the stream, for a bandwidth cap (T1b).
- Whether `uploadFile`'s temp-name is load-bearing (F5a).
- Cost of an engine cold start and of `openProxyFileDescriptor` reads (P1).
- `dynamic_color`, `local_auth` and media-session package compatibility and licences.
- Whether external players (VLC, MX Player) honour playlist intents (M1).
- Real-network behaviour of mDNS and the 10,000-entry listing (C6, section 3.6).
- README's statement about M3 and folders. (Checked under DOC-1: the README made no such statement; the deferral is in `KNOWN_LIMITATIONS.md`.)
- `TransferQueue._buildSnapshot` cost at 10,000 rows (read only the call site, `transfer_queue.dart:696-709`).

# Architecture and development plan, December 2026

**Audience:** the development team  **Owner:** Lead Engineering  **Date:** 2026-12-30
**Read with:** `docs/plans/feasibility-study-2026-12.md` (verdicts, evidence, corrections to the product report).
**Status of claims:** grounded in code I read; **[unverified]** marks the rest. No source under `lib/`, `android/`, `ios/` or `test/` was changed to produce this plan.

## 1. Principles carried over from the repo

1. One seam to SMB: `SmbRepository` (`lib/smb/smb_repository.dart`). No dart_smb2 type crosses it; no method throws; every slow call takes a `CancelToken`.
2. The queue outlives the UI. Work that must survive a kill is a database row first, then started (ADR 0027), and runs in whichever host the chain picks (ADR 0024, `BackgroundHostPlacement`, ADR 0026). Never branch on `describe`.
3. Credentials are read by the isolate that needs them, never passed over a port (spec 3.3, ADR 0009, ADR 0011).
4. Persisted enums are stored by wire name and parsed with a `fromWire` that returns `null` for unknown values (see `TransferDirection`, `TransferState`, `ConflictPolicy`).
5. Anything that fails silently on a device must have a log line or a state that makes it visible (`docs/reports/device-verification.md`).
6. Exact dependency pins, licence screen entry for native code (`pubspec.yaml` header, `lib/core/licenses.dart`).

## 2. Recursive operations (F1, F2, F3)

### 2.1 Model

Three different needs, three different lifetimes. They share one primitive, the **walk**.

| Need | Durable | Runs in | Unit of work |
|---|---|---|---|
| Folder download, folder upload, copy, move | yes | transfer host (job, service or local isolate) | an **operation** with child **transfer items** |
| Search | no | UI isolate, foreground only | a cancellable stream |
| Offline folder (T2, later) | yes | transfer host | an operation with a freshness policy |

```
SmbRepository.walk()  ----feeds---->  TreeEnumerator  ----inserts---->  transfer_rows (leaf items)
        |                                  (host isolate, restartable)         ^
        |                                                                      | grouped by operation_id
        +----feeds---->  SearchController (UI isolate, bounded)       operation_rows (parent, derived progress)
```

**Decision (ADR 0030):** the parent is a new table `operation_rows`, not a row of `transfer_rows`. Reasons: (a) `TransferItem` is a state machine whose every field means "one file" (`totalBytes`, `bytesDone`, `localTarget`, `remoteModified`; `transfer_item.dart`); a folder row would leave most of them meaningless. (b) The 750 ms poll and `watchAll` re-read all rows (ADR 0026); the UI must list operations, not 10,000 leaves. (c) Cancel, pause and "retry failed" are operation-level verbs implemented as one SQL update on `operation_id`.

Leaves keep working exactly as today: `DownloadWorker`/`UploadWorker` and their resume and conflict rules are unchanged, which is the main risk reduction.

### 2.2 Interface changes in `SmbRepository` (ADR 0031)

Additive; `FakeSmbRepository` implements each, and the contract test in `test/smb/` (or equivalent) runs over both fake and `DartSmb2Repository`.

```dart
/// Lazily lists a tree. Cancels with [cancel]. Bounded by [maxDepth].
Stream<SmbWalkEntry> walk(SmbPath root, {bool recursive = true, int maxDepth = 64, CancelToken? cancel});

/// Same-share copy. Server-side when the server allows it; reports which.
Future<Result<CopyReceipt>> copy(SmbPath from, SmbPath to,
    {ConflictPolicy conflict = ConflictPolicy.fail, ProgressCallback? onProgress, CancelToken? cancel});

/// Streams bytes to [remote]; for cross-share and cross-server copy.
Future<Result<UploadReceipt>> writeStream(Stream<Uint8List> bytes, SmbPath remote,
    {int? length, ConflictPolicy conflict = ConflictPolicy.fail, ProgressCallback? onProgress, CancelToken? cancel});
```

Mapping in `DartSmb2Repository` (all verified in dart_smb2 0.5.2): `walk` to `Smb2Pool.streamDirectory(recursive: true)`; `copy` to `Smb2Pool.copy`; `writeStream` to `Smb2Pool.streamWrite`; `copyTree` is deliberately **not** exposed, because the app wants one queue item per file for resume and progress (a failed `copyTree` "leaves what was copied" and has no per-file resume). `CopyReceipt` carries `serverSide: bool` so the UI and logs can say what happened. `rename` is reused for same-share move.

Rules the implementation must keep (from existing code): wrap in `_guard` so no exception escapes; confirm a mutation after a network failure before reporting (`dart_smb2_repository.dart:766-790`); never log paths at info level.

### 2.3 The enumerator

`TreeEnumerator` (new, `lib/features/transfers/application/tree_enumerator.dart`):
1. Operation row is created in state `enumerating`, durable first (ADR 0027), then the host is started.
2. The queue picks `enumerating` operations on a dedicated slot that does not count against `TransferQueue.concurrency`, one at a time.
3. It consumes `walk()` and inserts leaf rows in batches of 500 inside one drift transaction per batch. A **unique index on `(operation_id, relative_path)`** makes insertion idempotent, so the enumerator is restartable after a kill: on recovery, any operation still `enumerating` is re-walked and duplicates are ignored (extends `recoverInterrupted`, `transfer_repository.dart:188`).
4. It records directory skeletons too (`kind = 'directory'` leaves for empty folders) so an empty folder survives a download or copy.
5. When the walk ends it writes `total_files`, `total_bytes` and moves the operation to `running`. Until then the UI shows "preparing, N files found" (an indeterminate bar; the numbers come from the operation row).
6. Symlinks: dart_smb2 skips them (`trees.dart` doc). Surface "N links skipped" in the operation summary. Names SMB cannot express are already modelled (`KNOWN_LIMITATIONS.md` "Names that SMB cannot express", `SmbPath` returning `Err`); the enumerator records them as skipped, not failed.

### 2.4 Operation lifecycle

`OperationState`: `enumerating, running, paused, completed, completedWithErrors, failed, cancelled`. Derived, not stored, where possible: `running`/`paused` come from the children; the table stores only `enumerating`, `cancelled` and the totals. Rules:
- **Cancel** is one `UPDATE transfer_rows SET state='cancelled' WHERE operation_id=? AND state IN (...)` plus a cancel on any active token. Children already completed stay. Partial result policy (decision needed from Product, default proposed): **keep what was copied, report it**, never auto-delete.
- **Move** (cross-share) is copy then delete of the source, performed **per file after that file's copy is verified**, and the source directory is removed last and only if every child completed. A move that partially fails must leave every file reachable in at least one place.
- **Conflicts** (`ConflictPolicy`): the operation stores one policy, default `fail` for the first run; the existing conflict dialog's "apply to all" writes the policy to the operation and re-queues failed children, which is the semantics `TransfersScreen` already implements per item (`TransferItem.needsConflictChoice`).
- **Failure of a child** does not stop siblings; the operation ends `completedWithErrors` with a "retry failed" action. (This differs from `copyTree`, which stops starting new files on first failure; that is why the app owns the loop.)
- Notification: ADR 0028 requires one notification per job. The aggregate for the notification and snapshot is computed by SQL (`SUM(bytes_done)`, `COUNT(*)` grouped by `operation_id`), not by loading rows; `TransferQueue._buildSnapshot` (`transfer_queue.dart:709`) must change to read aggregates. **[unverified: I did not read its body; the ticket starts by profiling it at 10,000 rows.]**

### 2.5 Destination for folder downloads

`DownloadDestination.publish({partFile, fileName})` (`download_destination.dart`) gains `relativeDir` (list of safe segments). `DirectoryDestination` joins it; the MediaStore and SAF destinations map it to `RELATIVE_PATH` or `createDirectory`. **[unverified for `MediaStoreWriter.kt` and the SAF path; a spike inside ticket F1-3.]** Keep-both naming (ADR 0012) applies per file in the target directory. Segments are normalised by `SmbPath` rules and a leading `..` or separator is rejected: a hostile server must not be able to write outside the chosen folder. This needs its own security test.

### 2.6 Search

`SearchController` (new, `lib/features/browser/application/search_controller.dart`), Riverpod notifier, UI isolate:
- Input: root `SmbPath`, query, filters (kind from `MimeMap.kindOf`, modified-since, size), `SearchBudget`.
- `SearchBudget` defaults (ADR 0034): 20,000 entries, 45 s, depth 12, no content reads. All in one const class, overridable in tests.
- Output: `Stream<SearchProgress>` with matches, visited count, directories pending, and a terminal reason (`complete`, `budget`, `cancelled`, `error`).
- Cancel on user action, on route pop, and on `AppLifecycleState.paused`. It never starts the foreground service and never runs in the job engine.
- Results list reuses `EntryView` sort/filter (`entry_view.dart`) with an extra column "folder". Selecting a result opens its parent with the entry highlighted.

## 3. Queue generalisation (T1, T2, T4; ADR 0032)

### 3.1 Schema (see section 5 for migration steps)

`transfer_rows` additions: `operation_id` (nullable FK to `operation_rows`, cascade), `relative_path` (text, nullable), `kind` (`file`|`directory`, default `file`). `TransferDirection` gains `copy` (same-share, server-side) and `relay` (cross-share or cross-server, through the phone); old builds read unknown values as `null`, so downgrade is **not supported** and the release notes say so.

### 3.2 Worker selection

`TransferQueue._defaultWorkerFactory` (`transfer_queue.dart:759`) is the only place direction selects a worker. Add `CopyWorker` (calls `SmbRepository.copy`, progress from the callback) and `RelayWorker` (reads `openRead` from one session, `writeStream` to another, using `TransferQueueWorkerRequest.session` plus a second session for the target; the request gains `targetSession`). `TransferSessions.sessionFor(serverId, share)` (`transfer_sessions.dart:32`) already gives either.

### 3.3 Policies (T1)

`TransferPolicy` is a value read by the queue at `_pump` time, stored in `shared_preferences` (as other settings are, **[unverified: confirm the settings store in `lib/features/settings`]**) and mirrored into the host at start, because the job and service engines build their own runtime (`TransferRuntimeBuilder.build`).
- `wifiOnly`: in `_pump`, do not start an item when the connectivity result is metered or cellular; park it in the existing `waitingForNetwork` state. Reuses `_parkForNetwork` and `_resumeAfterNetwork` (`transfer_queue.dart:665-695`). The metered signal is an approximation already documented (`KNOWN_LIMITATIONS.md:646`), and the UI copy must say so.
- `concurrency`: passed to `TransferQueue(concurrency:)`; setting range 1 to 4.
- Reorder: `queue_position` already exists (`app_database.dart:157`); add a drag handle and `TransferRepository.move(id, toPosition)`.
- `bandwidthCap` (Wave 2): a `Throttle` wrapped around the byte stream in the workers. Needs the workers to consume a `Stream<Uint8List>`; the download side is **[unverified]**.
- Schedule and charging-only: not planned (feasibility study, T1c).

### 3.4 Push-based progress (T4b; ADR 0033)

Spike result decides. Preferred design: an in-process Kotlin `QueueRevisionBridge` singleton. The job/service engine calls `HostApi.revision(n)`; the bridge forwards to every attached UI engine's `FlutterApi.onRevision(n)`; `JobTransferController` replaces its 750 ms timer with that signal plus one catch-up read at attach. Verified premise: no `android:process` in the manifest; app channels are registered on every engine by `SambaGoApplication.registerAppChannels` (`SambaGoApplication.kt:39`). New Pigeon definition in `pigeons/` (existing files: `transfer_job.dart`, `playback.dart`, `media_store.dart`, `background_task.dart`, `local_network.dart`). Fallback: poll at 2 s using `PRAGMA data_version`. Acceptance includes a device check that the UI updates with the app foregrounded while the job runs, and that nothing polls when nothing runs.

### 3.5 Offline files (T2; ADR 0041)

`offline_rows(id, server_id, share, remote_path, kind, policy, last_checked_at, last_synced_at, bytes)` plus an operation for each refresh. Freshness reuses the `RestartReason` size/mtime comparison (`download_worker.dart:204-213`). Storage: app-private directory under the support directory, **not** the published Downloads location, so it can be evicted; a storage screen shows usage. Not started before F1 is on a device.

## 4. Playback queue and `PlayerBackend` (M1, M2; ADRs 0036, 0037)

### 4.1 What exists

`PlayerBackend` has `states`, `state`, `open(Uri, {startAt, subtitleUrl, subtitleName})`, `play`, `pause`, `seek`, `stop`, `dispose` (`player_backend.dart`). `PlayerState` has phase, position, duration, error. `MediaKitPlayerBackend` wraps one `Player` and exposes it so the screen can build a `VideoController`. `PlaybackTarget` holds one URL (`playback_target.dart`). `StreamingSession.publish` registers one file with `LocalMediaServer`, which stops after `idleTimeout` of 5 minutes (`local_media_server.dart:60`).

### 4.2 Design

The app owns the list; the backend plays one item at a time and reports `ended`. media_kit's own playlist is **not** used for sequencing. Reason: tokens and the idle timeout (verified) make pre-registered URLs fragile, and resume positions live in `ResumeRows`. media_kit's playlist methods exist (`player.dart:192-251`) and remain an option for gapless audio later.

```dart
@immutable
final class QueueItem { SmbPath path; SmbEntry entry; String serverId; String share; }

abstract interface class PlaybackQueue {
  List<QueueItem> get items;
  int get index;
  Stream<QueueState> get states;
  Future<void> next(); Future<void> previous(); Future<void> jump(int i);
  void setMode(RepeatMode m, {bool shuffle}); // later
}

// PlayerBackend additions (all with safe defaults so existing fakes compile)
Future<List<TrackInfo>> get audioTracks;  Future<void> selectAudio(TrackInfo? t);
Future<List<TrackInfo>> get subtitleTracks; Future<void> selectSubtitle(TrackInfo? t);
Future<void> setRate(double r);
Stream<void> get completed;                // item finished naturally
```

`PlaybackController` (new, `lib/features/playback/application/playback_controller.dart`): holds the `PlaybackQueue`; on `completed` or `next()` calls `StreamingSession.publish` for the next item (resolving the `SmbRepository` through `SmbSessionManager`), then `backend.open(url, startAt: resume)`. It pre-publishes the following item when the current one passes 90 percent, so the gap is one `open`, and it writes `ResumeRows` as `ResumePositions.write` does today (with the existing 15 s and 10 s thresholds).

Sources of a queue: (a) folder listing, filtered to playable by `MimeMap.kindOf` in listing order, exactly as `ImageGallery.fromListing` does for images (`image_gallery.dart`); (b) a "continue watching" row (N2); (c) later, a manual queue.

**External players:** the Android default path remains one URL per intent. Autoplay therefore exists only in the in-app player; a setting "In-app player for folders" is a product decision to raise. Nothing in this design changes the external handoff (ADR 0004, spec 4.4.2).

### 4.3 Background audio (M2; ADR 0042)

Adds a third foreground-service type, `mediaPlayback`, and a media session notification. It is separate from `StreamingService` (`specialUse`, ADR 0017) on the same reasoning as ADR 0017: one service, one declared type. Needs a Play Console declaration alongside `docs/release/play-console-declarations.md`. Android-only; iOS would need `UIBackgroundModes: audio` and has never compiled. A media-session package is to be chosen with the ADR (**not evaluated**).

### 4.4 Gate

Before any code in this section: **PLAY-0**, the in-app player decoding an HEVC/AC-3 MKV and an embedded subtitle on a real phone (`KNOWN_LIMITATIONS.md:386-399`). If that fails the plan changes.

## 5. Favourites and recents (N1, N2; ADR 0035)

### 5.1 Tables

```dart
class FavouriteRows extends Table {
  TextColumn get id => text()();                              // random, like ServerRows.id
  TextColumn get serverId => text().references(ServerRows, #id, onDelete: KeyAction.cascade)();
  TextColumn get share => text()();
  TextColumn get path => text()();                            // within share, no leading separator; '' = share root
  TextColumn get label => text().withDefault(const Constant(''))();
  IntColumn  get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  @override Set<Column<Object>> get primaryKey => {id};
  // unique (server_id, share, path)
}

class RecentRows extends Table {                              // folders and files opened
  TextColumn get serverId => text().references(ServerRows, #id, onDelete: KeyAction.cascade)();
  TextColumn get share => text()();
  TextColumn get path => text()();
  TextColumn get kind => text()();                            // 'folder' | 'file'
  DateTimeColumn get openedAt => dateTime()();
  @override Set<Column<Object>> get primaryKey => {serverId, share, path};
}
```

Design notes:
- Identity is `(serverId, share, path)`, the same as `ResumeRows` (`app_database.dart:190-208`). Because that table intentionally has no foreign key, "continue watching" is a **join** of `ResumeRows` with file metadata; it needs no new table. A resume row whose server was deleted is filtered out by joining `ServerRows`.
- Favourites and recents **do** use the cascade, unlike `ResumeRows`, because a bookmark to a deleted server is not useful state; `PRAGMA foreign_keys = ON` is already set in `beforeOpen`.
- Renames: a favourite or recent whose target was renamed through the app is updated by `FileOperations.rename`/move (`file_operations.dart`); renamed elsewhere, it fails to open and the screen offers "remove". No background validation.
- Recents are capped (default 50, pruned on write) and have a "clear" in settings alongside "clear watch history". Privacy copy states they are local only.
- WoL: `ServerRows` gains `macAddress` (nullable text).

### 5.2 Migration

Current `schemaVersion` is 4 (`app_database.dart:234`), with `from < N` blocks. Plan, one bump per release unit so a failed migration is attributable:

| Version | Content | Code |
|---|---|---|
| 5 | `operation_rows`; `transfer_rows` + `operation_id`, `relative_path`, `kind`; unique index `(operation_id, relative_path)` | `createTable`, `addColumn` x3, `createIndex` |
| 6 | `favourite_rows`, `recent_rows`; `server_rows.mac_address` | `createTable` x2, `addColumn` |
| 7 | `offline_rows`; `log_rows` | `createTable` x2 |

All additive with defaults or nulls, as 2 to 4 were. Nothing rewrites existing rows. **Precondition (MIG-1):** the repo has no migration tests (no hit for `schemaVersion` or migration in `test/`). Add drift's schema dump (`drift_dev schema dump` into `drift_schemas/`) and generated `SchemaVerifier` tests for 1 to 4 and every new step before the first bump. Also test a database written by the UI isolate and opened by a job isolate on the new version (two connections, WAL; ADR 0011).

## 6. DocumentsProvider and process model (P1; ADR 0038)

### 6.1 Facts

- All Android components share one process (no `android:process`).
- SMB is Dart over FFI; credentials are read by Dart from `flutter_secure_storage` (`credential_store.dart`).
- A second headless Flutter engine already exists as a pattern: `TransferJobService` builds a `FlutterEngine` and `SambaGoApplication.registerAppChannels` registers the app's Pigeon channels on every engine; `TransferRuntimeBuilder.build()` builds the DB, server repository, credential store and sessions from scratch.
- Streaming today uses a loopback HTTP proxy, not `openProxyFileDescriptor` (ADR 0004).

### 6.2 Design

```
Other app / DocumentsUI
        | (Binder, MANAGE_DOCUMENTS)
SambaGoDocumentsProvider (Kotlin, app process)
        | Pigeon HostApi (queryRoots, queryChildren, stat, openRead(offset,size), create, rename, delete)
Provider engine (headless FlutterEngine, entry point `documentsProviderMain`)
        |
ProviderRuntime (Dart): ServerRepository, CredentialStore, SmbSessionManager   <- same builder as TransferRuntimeBuilder
        |
SmbRepository (dart_smb2)
```

- **Document ids:** `serverId|share|path`, URL-safe encoded. A root per server marked "expose" (new `ServerRows.exposeInDocuments`, default false). The root document lists shares.
- **Reads:** `openDocument` returns `StorageManager.openProxyFileDescriptor` with a `ProxyFileDescriptorCallback`; `onRead(offset, size, data)` makes a Pigeon call into Dart `SmbRepository.openRead(offset, length)`. Prefetch with a 1 MiB read-ahead per open descriptor. `onGetSize` from `stat`. Cancellation: `onRelease` cancels the token.
- **Listing:** `queryChildDocuments` blocks on Dart. Use `ContentResolver.notifyChange` after mutations; for slow listings return a cursor with `EXTRA_LOADING` and call back when done.
- **Writes (P1b):** `createDocument`, `renameDocument`, `deleteDocument` map to `SmbRepository.mkdir/upload/rename/delete`. Writes through a descriptor stage to a temp file and are committed on close, as `upload` already requires a local path (`smb_repository.dart:411`).
- **Engine lifetime:** started on first call, shut down after 60 s idle, always on its own isolate group. It must not share the transfer isolate: two isolates over one SMB session pool is the "two queues over one database" error of ADR 0011. Each runtime opens its own sessions (the cost is a second SMB login; accepted).
- **Credentials:** never in Kotlin. The Kotlin provider carries document ids and bytes only. Other apps get a URI grant to one document; the provider re-checks `exposeInDocuments` and the app lock on **every** call.
- **Lock (P4):** when the app lock is engaged the provider returns `AuthenticationRequiredException` with a `PendingIntent` to the unlock screen. Hence P4 before P1.
- **Do not use native SMB (smbj).** Rejected in the feasibility study (Q3).

### 6.3 Recommendation

1. Spike P1a in Wave 2 (2 ew, timeboxed): measure cold start of the provider engine to first listing, throughput of `openProxyFileDescriptor` against a 1 GB file, and memory with the app otherwise cold. Go criteria: first listing under 3 s on a mid-range phone, sequential read at least 50 percent of the existing proxy's throughput **[the proxy figure is itself unmeasured on a real network; measure both in the same session]**.
2. Build read-only in Wave 3 after T4b and P4. Add write support last.
3. iOS: not planned. Spec non-goal; see ADR 0039.
4. If the spike fails the criteria, the fallback is to keep "Open with" and the share sheet, and close P1; nothing else in the plan depends on it.

## 7. Module and file-level change list

| Area | New files | Changed files |
|---|---|---|
| SMB seam | `lib/smb/smb_walk.dart` (`SmbWalkEntry`), `lib/smb/copy_receipt.dart` | `smb_repository.dart` (walk, copy, writeStream), `dart_smb2_repository.dart`, `fake_smb_repository.dart` |
| DB | none | `core/db/app_database.dart` (+`.g.dart`), `drift_schemas/` (new dir), `test/core/db/migration_test.dart` (new) |
| Operations | `features/transfers/domain/operation.dart`, `data/operation_repository.dart`, `application/tree_enumerator.dart`, `application/copy_worker.dart`, `application/relay_worker.dart`, `application/operation_controller.dart` | `transfer_item.dart` (+kind, relative path, directions), `transfer_repository.dart` (by-operation queries, aggregates, recovery), `transfer_queue.dart` (enumerator slot, worker factory, snapshot aggregates), `transfer_messages.dart`, `transfer_runtime.dart`, `transfer_sessions.dart`, `download_worker.dart` and `upload_worker.dart` (relative dir), `download_destination.dart` (+`relativeDir`) |
| Transfers UI | `transfers_ui/ui/operation_tile.dart`, `operation_detail_screen.dart`, `transfers_ui/application/start_folder_download.dart`, `start_copy.dart`, `start_folder_upload.dart` | `download_entry_action.dart` (remove the "unsupported" branch), `transfers_screen.dart`, `transfer_tile.dart`, `start_upload.dart` |
| Browser | `browser/application/search_controller.dart`, `browser/ui/search_screen.dart`, `browser/ui/destination_picker.dart` | `browser_screen.dart` (menu: copy, move; invert, range select), `selection_controller.dart`, `file_operations.dart` (move/copy entry points), `file_operation_actions.dart`, `browser_toolbar.dart` |
| Favourites/recents | `features/favourites/{domain,data,application,ui}/...` | `servers_screen.dart` (home section), `router.dart`, `open_entry_action.dart` (record recents) |
| Playback | `playback/application/playback_controller.dart`, `playback_queue.dart`, `playback/domain/track_info.dart`, `playback/ui/track_sheet.dart` | `player_backend.dart`, `player_screen.dart`, `streaming_session.dart` (pre-publish), `open_entry_action.dart` (build a queue), fake backends in `test/` |
| Policies | `transfers/domain/transfer_policy.dart`, `settings/...` | `settings_screen.dart`, `transfer_queue.dart`, `transfer_runtime.dart` |
| Push progress | `pigeons/queue_bridge.dart`, `android/.../QueueRevisionBridge.kt` | `transfer_job_isolate.dart`, `transfer_job_host.dart` (`JobTransferController`), `SambaGoApplication.kt` |
| Provider (later) | `android/.../SambaGoDocumentsProvider.kt`, `pigeons/documents.dart`, `lib/features/documents/provider_runtime.dart` | `AndroidManifest.xml`, `server_form_screen.dart` (expose toggle) |
| Theme | none | `app/app.dart`, `app/theme.dart` (dynamic scheme), `pubspec.yaml` |
| Other | `features/wol/wake_on_lan.dart`, `features/lock/...` | `server_form_screen.dart`, `server_repository.dart`, `pubspec.yaml` |
| l10n and a11y | none | `lib/l10n/arb/*` (en, it), `test/features/accessibility/*` |
| Docs | `docs/decisions/0030..0044`, `docs/reports/device-<feature>.md` per feature | `KNOWN_LIMITATIONS.md`, `README.md`, spec section 2 non-goals |

## 8. Waves and dependencies

```
Wave 0:  DOC-1  MIG-1  QA-1  T4b-spike
            \      |      \       |
Wave 1:      F1-1 -> F1-2 -> F1-3 -> F1-4 -> F1-5
                       \-> F2-1 -> F2-2
             F4-1   N1-1   N2-1   T1-1   N4-1   P3-1
Wave 2:  F2-3 (relay)   F3-1   M1-*   M2-*   M3-spike   N5-*   P4-*   P5   T1-2   T4-*   P2-1   P1-spike
Wave 3:  P1-* (needs T4b, P4)   T2-* (needs F1)   F5-* (needs spike)   N3   P2-2
```

Critical path: MIG-1 -> F1-1 (walk in the seam) -> F1-2 (operation schema) -> F1-3 (enumerator and queue) -> F1-4 (UI) -> F1-5 (device gate). Everything operation-shaped (F2, T2, search results actions, P1) sits behind it.

## 9. Tickets

Estimate in engineer-weeks. **DoD** below always includes the global definition of done (section 11). Each ticket names its test strategy tier: **U** unit (fake repository), **I** integration against the Samba container (`test_server/`, rootless podman per project memory), **D** on-device.

### Wave 0

| ID | Title | ew | Acceptance criteria | Tests |
|---|---|---|---|---|
| DOC-1 | Reconcile stale docs | 0.3 | `KNOWN_LIMITATIONS.md` entries at lines 475, 494, 747 reflect `device-verification.md`; the README folder-download claim matches reality; spec non-goal list reviewed against ADR 0039 | none |
| MIG-1 | Migration test harness | 1.0 | `drift_schemas/` dumps for v1-v4 committed; a test migrates v1->v4 and v3->v4 with data in each table and asserts rows survive; test fails if `schemaVersion` bumps without a dump | U |
| QA-1 | Device runbook and fixture NAS | 1.0 | `docs/reports/device-runbook.md` lists, per feature, the exact steps and the log lines that prove each (modelled on `device-verification.md`); a Samba share with 10,000 files in 500 folders and one 4 GB file exists and is described; one Android 14+ phone named as the gate device | D |
| QA-2 | Integration tests cannot skip silently | 0.5 | Integration tests fail, not skip, when the server is absent; CI prints the count of integration tests that ran and fails below the expected number | U |
| T4B-S | Spike: push progress bridge | 1.0 | A throwaway branch where the UI engine updates from a job-engine revision without a timer; written result in `docs/reports/`; decision recorded as ADR 0033 | D |

### Wave 1

| ID | Title | ew | Acceptance criteria | Tests |
|---|---|---|---|---|
| F1-1 | `walk` in `SmbRepository` | 1.0 | Interface, fake and dart_smb2 implementations; cancel stops listing promptly; depth cap returns a typed failure; symlink and unrepresentable names reported as skipped, not as errors; no path in info logs | U, I (Samba tree with a symlink loop) |
| F1-2 | Operation schema and repository (schema v5) | 1.0 | Migration passes MIG-1 tests; `OperationRepository` with aggregates in SQL; recovery re-queues children and re-enumerates `enumerating` operations; unique index prevents duplicate children | U |
| F1-3 | Enumerator, queue slot, folder-download worker path | 2.0 | Folder download of the 10,000-file fixture completes; process kill mid-enumeration and mid-transfer both recover with no duplicate and no missing file (compare tree hashes); `relativeDir` honoured; path-traversal names rejected; one notification (ADR 0028) | U, I, D |
| F1-4 | Folder download and upload UI | 1.0 | Menu item enabled for folders (`browser_screen.dart:390`); the "unsupported" snackbar and l10n string removed; operation tile with counts, bytes, cancel, pause, retry failed; TalkBack labels; folder upload from picker | U (widget), a11y test |
| F1-5 | Folder device gate | 0.5 | `docs/reports/device-folder-transfer.md`: a 10,000-file download survives swiping the app away and a kill, on the gate phone, through the job and through the service; UI never janks in a recorded 60 s sample | D |
| F2-1 | Move in share (UI and rename reuse) | 0.5 | Move a file and a folder to another directory of the same share; target conflict handled; browser cache invalidated for both parents (`cache.invalidateWithParent`) | U, I |
| F2-2 | Same-share copy via `CopyWorker` | 1.5 | Copy of a 2 GB file is server-side when the server allows it (`CopyReceipt.serverSide` true, no phone traffic: assert bytes read on the device ~0) and falls back when refused; cancel removes the temp; folder copy is an operation | U, I (Samba supports copychunk; also a share that refuses), D |
| F4-1 | Invert, range and drag select | 0.3 | Behaviours added to `SelectionController`; select-all already exists and keeps its test | U |
| N1-1 | Favourites | 1.5 | Add and remove from the folder menu; home section above servers; two taps from launch to a favourite; deleting a server removes its favourites; schema v6 migration tested | U, D |
| N2-1 | Recents and continue watching | 1.5 | Recent folders and files list; continue-watching joins `ResumeRows`; "clear history" clears both; cap 50 | U |
| T1-1 | Policies: Wi-Fi only, concurrency, reorder | 2.0 | Setting persists and reaches the job and service engines (assert in a runtime test, since each builds its own, per ADR 0011); a queued item parks as `waitingForNetwork` on cellular and resumes on Wi-Fi; drag reorder persists | U, D |
| N4-1 | Dynamic colour | 0.5 | Exact-pinned package or a Pigeon fallback; `app.dart` passes schemes; `test/app/theme_test.dart` still passes and gains a dynamic case; status colours unchanged (ADR 0029); `KNOWN_LIMITATIONS.md` entry removed | U, D (Android 12+) |
| P3-1 | Wake-on-LAN | 1.5 | MAC field on the server form (schema v6), magic packet to broadcast and to the host; documented as best-effort; "wake and connect" action | U (packet bytes), D |

### Wave 2

| ID | Title | ew | Acceptance criteria | Tests |
|---|---|---|---|---|
| F2-3 | Cross-share and cross-server copy and move (`RelayWorker`, `writeStream`) | 2.5 | Size confirmation above threshold; never deletes a source before the target is verified by size; interrupted relay restarts the file; both sessions' credentials read by the host itself | U, I (two shares), D |
| F3-1 | Search | 2.5 | `SearchBudget` honoured, partial banner; cancel within 1 s; no work after route pop or `paused`; results show folder | U, I (large tree), D (memory on 100k files) |
| M1-1 | `PlayerBackend` queue API and fakes | 1.0 | Interface additions with defaults; fake updated; `MediaKitPlayerBackend` implements rate and tracks | U |
| M1-2 | `PlaybackController` and autoplay | 2.0 | Next episode starts within 2 s of the end on the gate phone; token for the next file published lazily; resume rows written; stops at the last item | U, D (needs PLAY-0) |
| PLAY-0 | In-app player decodes on a device | 0.5 | HEVC/AC-3 MKV and embedded subtitles play; recorded in `docs/reports/` | D |
| M2-1 | Track pickers, speed, gestures, subtitle style | 3.0 | Each control reachable by TalkBack; choice persisted per file where meaningful | U, D |
| M2-2 | PiP | 1.5 | Enters PiP from the player on Android 8+ and returns without losing position | D |
| M2-3 | Background audio and media session | 2.5 | Third service type declared; audio continues with screen off for 20 minutes; Play declaration drafted | D |
| M3-S | Video thumbnail spike | 1.0 | Measured bytes and CPU per tile for one design (single shared decoder, bounded queue); go/no-go written | D |
| N5-1 | Subnet scan on request; QR and link import/export | 3.0 | Export contains **no password** by default; import validates and never auto-connects; scan limited to the local /24 and rate-limited | U, D |
| N5-2 | NetBIOS/WS-Discovery spike | 1.0 | Measured on a Windows host that mDNS misses | D |
| P4-1 | App lock | 2.0 | Biometric or device credential; per-app (per-server later); background transfers continue while locked; lock state readable by the provider runtime | U, D |
| P2-1 | Launcher shortcuts | 1.0 | Static shortcuts to Servers and Transfers; dynamic shortcuts to favourites | D |
| P5-1 | Share-out audit | 1.0 | "Copy path" omits credentials; open-in and share reuse the cache; audit written | U |
| T1-2 | Bandwidth cap | 1.0 | Cap enforced within 10 percent over a 1 GB transfer | I |
| T4-1 | History and details | 1.5 | Terminal operations kept with failures per child | U |
| T4-2 | Background logs in the export | 1.0 | Job and service records appear in the export, redacted (`logging_redaction_test.dart` extended) | U, D |
| T4-3 | Push progress build | 1.5 | Per T4B-S result; no timer when idle | U, D |
| P1-S | DocumentsProvider spike | 2.0 | Criteria in section 6.3 | D |

### Wave 3

| ID | Title | ew | Acceptance criteria | Tests |
|---|---|---|---|---|
| P1-1 | Provider read-only | 5.0 | Server appears in the system picker only when toggled; browse and open from another app; lock respected; no credential in any log or Intent | U, D, security test |
| P1-2 | Provider writes | 3.0 | Create, rename, delete, write; coexists with a running transfer without database lock errors | D |
| T2-1 | Offline files | 3.5 | Folder marked offline refreshes by size/mtime; evictable; storage screen | U, D |
| F5-1 | Upload resume | 2.5 | Only if F5-S passes; 4 GB upload killed at 90 percent resumes; never appends to a temp whose size or mtime differs | I, D |
| F5-S | Upload resume spike | 1.0 | Written result against ADR 0014's three options | I |
| N3-1 | Adaptive layout | 2.5 | Two-pane at 840 dp and up; golden-style widget tests at 3 widths; Linux build checked | U |
| P2-2 | Quick Settings tile and widget | 3.0 | Cold start under 2 s to a useful state | D |

## 10. Test strategy

1. **Tiering.** Every ticket lists U, I, D. A feature with a background component (F1, F2, T1, T2, P1) is not done without D.
2. **Integration tests must not skip silently.** Memory records that `skip:` was evaluated at declaration time and silently skipped every integration test for three milestones. Rule: integration tests assert the server is reachable and **fail** with a clear message when it is not; CI prints the number of integration tests that actually ran, and a threshold check fails the build below the expected count. Ticket QA-2 (0.5 ew, add to Wave 0) implements the count.
3. **Mutation checks.** The repo already uses mutation testing to prove tests catch regressions (ADR 0024, ADR 0022). For each queue change, at least two mutations (for example "enumerator inserts duplicates", "cancel skips children") must fail a test.
4. **Fake fidelity.** `FakeSmbRepository` must reproduce: copy refusal, symlink skip, depth cap, mid-walk cancel, names SMB cannot express. Without those, the fake agrees with the code and not with SMB, which is how the unit suite stayed green through seven silent failures.
5. **Coordinator-level tests must use the real host's typed placement**, not a fake whose `describe` is the string the code wants (the ADR 0026 failure).
6. **Migration tests** per section 5.2.
7. **Security tests:** path traversal in relative names, a hostile listing (huge, deep, looping), exported profile contains no password, provider re-checks the toggle and lock, no credential in logs (extend `credential_leak_test.dart`).
8. **Accessibility:** extend `test/features/accessibility/` for every new screen; TalkBack walk-through is the D tier for UI tickets (no screen reader has ever read the app, `KNOWN_LIMITATIONS.md:723`).
9. **Performance:** 10,000-file operation and 100,000-entry search measured on the gate phone over Wi-Fi, recorded with the numbers (the loopback bench `test/integration/m1_bench_test.dart` is not evidence for a phone).

### On-device verification gates

A gate is a file `docs/reports/device-<feature>.md` with the device, Android version, server, the log lines that prove each claim (as in `device-verification.md`), and an explicit list of what is **still unverified**. Gates:

| Gate | After | Must show |
|---|---|---|
| G0 | QA-1 | Baseline: current job transfer, mDNS discovery on a real network, 1,000 and 10,000 folder listing over Wi-Fi |
| G1 | F1-5 | Folder tree survives app swipe-away and a kill; no duplicate or missing file; UI responsive |
| G2 | F2-2 / F2-3 | Server-side copy actually server-side (device traffic near zero) and the refused-server fallback |
| G3 | T1-1 | Policy reaches background engines; Wi-Fi-only parks on cellular |
| G4 | PLAY-0, M1-2 | In-app decode, next-episode, resume |
| G5 | M2-3 | 20-minute background audio with screen off |
| G6 | P1-S, P1-1 | Provider cold start, first listing, large-file read; lock |
| G7 | per release | TalkBack walk-through of each new screen |

Silent-failure checklist reviewed in every gate: is there a log line from every isolate involved; is the notification permission requested; is the Pigeon channel registered on this engine; is a typed placement used rather than a string; did the item reach a terminal state in the database.

## 11. Definition of done

A ticket is done when all of these hold:
1. Acceptance criteria met, with the tests named in the ticket.
2. `flutter analyze` clean under the repo's `analysis_options.yaml`; formatting per Dart 3.14.
3. l10n strings present in `en` and `it`, generated files regenerated, accessibility tests extended.
4. No credential, token or full remote path in any log at info level; the redaction tests still pass.
5. Persisted enums use wire names; schema changes have a migration, a dump and a migration test.
6. New dependency: exact pin, licence reviewed, entry in the licences screen if native, size impact recorded.
7. Background features: a gate report in `docs/reports/` showing the on-device run, with unverified items listed. A background feature with no gate report is not done, whatever the unit suite says.
8. `KNOWN_LIMITATIONS.md` updated: removed if fixed, added if a boundary was chosen.
9. ADR written for each decision listed against the ticket, status "Accepted" only after review.
10. iOS: if the change has a native part, either it is written and listed in the "never compiled" section of `KNOWN_LIMITATIONS.md`, or the feature is documented as Android-only.

## 12. ADRs reserved (0030 upward)

| No. | Title | Needed by |
|---|---|---|
| 0030 | A recursive operation is a parent row with leaf transfers | F1, F2, T2 |
| 0031 | `SmbRepository` gains walk, copy and writeStream; `copyTree` is not exposed | F1, F2 |
| 0032 | Queue generalisation: kinds, operation aggregates and policies as data | F2, T1 |
| 0033 | Progress between engines is pushed, not polled (amends ADR 0026) | T4 |
| 0034 | Search is a bounded, cancellable, foreground walk | F3 |
| 0035 | Favourites and recents: identity, cascade and caps | N1, N2 |
| 0036 | `PlayerBackend` gains a queue contract; the app owns sequencing | M1 |
| 0037 | Playback tokens are published lazily and pre-published at 90 percent | M1 |
| 0038 | DocumentsProvider runs on its own engine in the app process; no native SMB | P1 |
| 0039 | Spec amendment: status of folder sync, cast and the iOS provider as non-goals | T3, M4, P1c |
| 0040 | A background feature is not done without a device gate report | all |
| 0041 | Offline files model and storage location | T2 |
| 0042 | Background audio is a third foreground-service type | M2 |
| 0043 | App lock scope: UI, transfers and provider | P4 |
| 0044 | Upload resume protocol (only if F5-S passes; amends ADR 0014) | F5 |

## 13. Risks and mitigations

| # | Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|---|
| R1 | A 10,000-row operation makes the poll, `watchAll` or `_buildSnapshot` the bottleneck | high | high | Aggregates in SQL; list operations only; profile in F1-2 before UI work; T4b push progress |
| R2 | Another silent failure class in the new background paths | high | high | Gates, silent-failure checklist, typed placement, per-isolate logging (`installAppLog` in every entry point), mutation tests |
| R3 | Migration corrupts existing queue or servers | low | severe | MIG-1 first; additive only; no destructive step; release notes say no downgrade |
| R4 | Server-side copy refused or unavailable on some NAS | medium | medium | dart_smb2 falls back through the phone; surface `serverSide`; the cost warning on large files |
| R5 | Cross-share move loses data on partial failure | low | severe | Per-file verify-then-delete; source folder removed last; test with injected failure at each step |
| R6 | A hostile or odd server breaks the walk (loops, deep trees, names) | medium | medium | Depth and entry caps; skip-and-report; path-traversal rejection; hostile-listing tests |
| R7 | Autoplay confuses users on Android with external players | medium | low | Product decision on in-app default for folders; copy that explains |
| R8 | In-app player fails to decode on devices (never run) | unknown | high for M1/M2 | PLAY-0 gate before any M1/M2 build |
| R9 | DocumentsProvider cold start or throughput unacceptable | medium | high for P1 | Spike with explicit criteria; fallback is to close P1 |
| R10 | Provider widens the attack surface | medium | high | Per-server opt-in, lock integration, re-check on every call, no credentials in Kotlin, security tests |
| R11 | New dependencies (`dynamic_color`, `local_auth`, media session) incompatible with pinned SDK or licences | medium | medium | Evaluate in the ticket; Pigeon fallback for dynamic colour |
| R12 | iOS native work accumulates unverified | high | medium | Android-first rule; one iOS compile ticket when a Mac exists; no new Swift without it |
| R13 | Estimates are for one engineer with a phone and a NAS; neither is guaranteed | medium | medium | QA-1 is first and names the hardware; hold Wave 1 sign-off on G1 |
| R14 | Integration tests silently skipped again | medium | high | QA-2 count check; tests fail when the server is absent |

## 14. Open decisions for Product

1. Partial result of a cancelled or failed folder operation: keep (proposed) or clean up.
2. Cross-share copy confirmation threshold (proposed 1 GiB).
3. In-app player as the default for folders on Android (autoplay depends on it).
4. Whether Recents and favourites sync or export with server profiles (proposed: no; local only).
5. Spec amendment path for T3, M4, P1c (ADR 0039): keep as non-goals (proposed) or schedule a discovery.

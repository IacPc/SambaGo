# 12. Publishing a finished download: MediaStore, SAF, and two fallbacks

Date: 2026-12-07
Status: Accepted

## Context

A download lands in an app-private `.part` file. Section 4.3 then wants it
somewhere the user can find, and gives a different answer per platform and per
API level:

> Android: publish into Downloads via MediaStore (API 29+), with native
> file-to-stream copy (own Kotlin or a maintained plugin such as
> `media_store_plus`), or into a user-chosen SAF folder (persist the URI
> permission). API 24–28: public Downloads with `WRITE_EXTERNAL_STORAGE`
> (`maxSdkVersion="28"`).
> iOS: the app's Documents folder, visible in the Files app.

Section 3.2 adds the constraint that makes this a native problem at all:
"**Never push file bytes across a platform channel**: pass paths/URIs and let
native code copy file-to-stream natively." A 5 GB download cannot be marshalled
through a channel, and should not be at any size.

## Decision

**`DownloadDestination` is the interface**; four implementations, chosen per
transfer by `DownloadDestinationResolver`:

| situation | destination |
| --- | --- |
| Android, API 29+, default | `MediaStoreDestination` |
| Android, user picked a folder | `SafDestination` |
| Android, API 24–28 | `DirectoryDestination` over public Downloads |
| iOS, desktop, tests | `DirectoryDestination` over app Documents |

**MediaStore is this app's own Kotlin, not `media_store_plus`.** Pigeon
(`pigeons/media_store.dart` → `MediaStoreWriter.kt`), which section 3.2 asks
for by name. The work is one `insert`, one `openOutputStream`, one
`copyTo` and one `update` — about 80 lines — and owning it means owning the
three details that matter: `IS_PENDING` while the bytes are in flight, so a
media scanner never indexes a half-written video; reading the display name
*back*, because MediaStore renames a colliding file and the app has to be able
to show the name that is really on disk; and deleting the source only after
the row is committed.

**SAF needs no Kotlin at all.** `saf_stream.pasteLocalFile` is already a
native local-path-to-stream copy, and `saf_util.pickDirectory(
persistablePermission: true)` persists the URI permission section 4.3
requires. `overwrite: false` makes SAF choose a free name itself.

**Resolution is per transfer, never cached.** The user can change the setting,
and a persisted SAF permission can be revoked — or the card removed — while a
download is running. `_DeferredDestination` resolves at publish time, which is
once per transfer and after every byte has already moved.

**A revoked folder falls back to Downloads rather than failing.** By the time
this is discovered the file is complete; failing would throw away a finished
download. The *setting* is deliberately left alone, so the settings screen can
still name the folder the user chose and say it is unreachable.

**Downloads are "keep both", never "overwrite".** `uniqueName` asks the
destination and counts `name (1).ext`, `name (2).ext`. A download that
silently replaced a file the user already had would be a data-loss bug, and
conflict *dialogs* are M3's job, for uploads. MediaStore's own de-duplication
is not relied on because it produces `film (1)` with the extension moved or
lost.

**A failed publish leaves the `.part` file in place.** Section 4.3 wants a
retry not to re-fetch every byte, so `MediaStoreWriter` deletes the
half-written MediaStore row and rethrows without touching the source.

**`PublishedFile.isPath` says whether the location is a path or a URI.** On
Android it is usually a `content://` URI, and `File(location)` on one of those
is a bug that type does not otherwise prevent.

## Consequences

- `kotlinx-coroutines-android` becomes a dependency of the Android app. It is
  not a choice: Pigeon generates `suspend fun` for an `@async` host method and
  dispatches it with `CoroutineScope(Dispatchers.Main).launch`. The
  implementation wraps the copy in `withContext(Dispatchers.IO)`, because that
  dispatcher is the main thread and the copy can be gigabytes.
- The copy buffer is 1 MiB rather than `copyTo`'s 8 KiB default. The sink is a
  content provider, so every write is a binder-mediated call, and 8 KiB chunks
  would make about 130,000 of them per gigabyte.
- A `content://` URI is what a completed item records, which M4's
  "open with the default app" will want anyway. For the legacy and iOS paths
  it is a filesystem path, and `isPath` is how a caller tells.
- Where the resolver has nowhere good to go — API 24–28 with external storage
  unmounted — it publishes into app-private storage and logs a warning.
  Somewhere beats failing a complete transfer, and the item records where.
- The 16 KB alignment rule (ADR 0005) is unaffected: no new native library is
  shipped, only Kotlin that compiles into the APK's dex.
- **Not verified on a device.** The Kotlin compiles and the Dart side is
  tested against a fake publisher, but MediaStore's real behaviour — the
  rename on collision, `IS_PENDING` visibility, the legacy path on an API 24
  image — has not been run. `KNOWN_LIMITATIONS.md` records it.

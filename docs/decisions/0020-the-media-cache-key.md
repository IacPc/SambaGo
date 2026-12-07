# 20. The media cache is keyed by identity and evicted by last use

Date: 2026-12-07
Status: Accepted

## Context

Section 4.4.3 needs files on local disk for two reasons: a gallery or document
app will not take an `http` URL, so "open with the default app" has to fetch
first; and the built-in image viewer wants a neighbour already there when the
user swipes. The section specifies "LRU with a size cap (default 500 MB,
configurable) and 'Clear cache' in settings."

Two things in that are easy to get subtly wrong.

The first is the **key**. A cache keyed by path alone serves yesterday's image
for a file the user edited on the server this morning -- which looks like the
server being wrong, not the cache.

The second is **what LRU means**. Eviction by last *write* is simpler to
implement and wrong: a wallpaper opened every day would be evicted before a PDF
downloaded once and never looked at again.

## Decision

The key is `poolKey` + path + size + mtime, hashed, with the original extension
kept on the end. This is the same notion of identity the proxy's token registry
uses, so a file that is a hit for one is a hit for the other.

- **`poolKey`** so two servers holding the same path are different files.
- **size and mtime** so a file changed on the server is a *miss*, not a stale
  hit. This is the whole point.
- **the extension** because the receiving app sniffs it; a key with no
  extension opens in nothing.
- **hashed**, because a remote path can be longer than the 255 bytes every
  filesystem Android and iOS ship allows in one component.

Eviction is by `stat.accessed`, and `lookup` deliberately touches the file it
returns -- `setLastAccessed` rather than a rewrite, so the bytes are not copied
to move a timestamp.

A fetch goes to `<key>.part` and is renamed on completion. `.part` files are
never evicted and never served: a `.part` belongs to whoever is writing it, and
evicting it would make their fetch fail halfway with a file-not-found.

A cached file shorter than the size the server reports is **discarded rather
than served**, which is what a process killed mid-fetch leaves behind.

The directory is under `getApplicationCacheDirectory`, not app support: these
files are all reconstructible from the server, and the platform is entitled to
delete them when storage runs low.

## Consequences

- A file edited on the server is refetched, and the old entry is evicted in the
  ordinary way rather than needing an invalidation pass.
- A single file larger than the whole cap is still removed, so one oversized
  entry cannot pin the cache above its cap for ever.
- The cap is enforced on top of the platform's own clearing, because the
  platform's is all-or-nothing and gives no warning.
- Eviction order depends on the filesystem honouring access times. A
  `relatime` mount updates one at most once a day, and a `noatime` mount not
  at all, which would degrade LRU toward arbitrary. **This has not been
  measured on a device** -- the mount options for an app's cache directory are
  the platform's business and vary by vendor. It is recorded as a risk rather
  than worked around: the alternative is a sidecar index of access times, which
  can disagree with the directory it describes and then evicts the wrong file
  with confidence. `lookup` calling `setLastAccessed` explicitly is what gives
  the cache its best chance on a `relatime` mount, since an explicit set is
  honoured where an implicit read-update is not.
- "Clear cache" belongs in settings, which does not exist until M5. It is on
  the home screen's overflow menu instead: a 500 MB cache with no way to empty
  it is a user-visible gap, while the menu it eventually moves to is not.

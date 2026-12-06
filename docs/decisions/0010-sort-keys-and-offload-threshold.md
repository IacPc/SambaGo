# 10. Sort keys are precomputed, and the offload threshold is measured

Date: 2026-12-06
Status: Accepted

## Context

Section 4.2 requires a 10,000-entry folder to stay smooth, and says parsing
and sorting move off the UI isolate "above a threshold". M1 implemented both:
`EntryView.apply` filters and sorts, and `EntryView.applyAsync` hands the
work to `compute()` above `offloadThreshold`, which was set to 2,000 on the
reasoning that an isolate hop is not free and a few hundred entries sort
within a frame.

That reasoning was sound. The number was guessed, and the sort underneath it
was quietly quadratic in cost per entry.

`test/integration/m1_bench_test.dart` measured the real thing against the
loopback Samba server's 10,000-entry folder, and the numbers were bad:

| operation | before |
| --- | --- |
| list 10,000 entries over SMB | 69 ms |
| sort by name | **420 ms** |
| sort by type | **786 ms** |
| filter | 20 ms |

Sorting cost six to eleven times as much as fetching the data over the
network. Two causes, both in the comparator:

1. `_compareNames` called `_foldForSearch` on both of its arguments. Folding
   a name is a Unicode NFC normalisation plus a case fold. A comparison sort
   of 10,000 entries makes about 133,000 comparisons, so the fold ran roughly
   266,000 times instead of 10,000.
2. `_compareTypes` read `SmbEntry.mediaKind`, which is a getter that
   re-parses the extension on every read, and the `type` arm called
   `_compareTypes` **twice** per comparison to test it and then use it.

A third cost sat below both: `SmbPath.normalizeName` called `unorm.nfc`
unconditionally, including for the ASCII names that are nearly all of them.

## Decision

**Precompute each entry's sort keys, lazily, once.** `EntryView.apply` wraps
each surviving entry in a private `_Keyed` holding `late final` fields for
the folded name, the extension and the media kind. The first comparison that
needs a key computes it; the rest reuse it; a sort that never consults a key
never computes it.

`late` rather than eager matters: eagerly folding every name made sorting by
date *slower* (2.1 ms to 23 ms), because a date sort compares no names at
all.

**Skip normalisation for ASCII.** `SmbPath.normalizeName` now scans code
units and returns the string unchanged when every one is below `0x80`. ASCII
has no combining marks and no decomposable code points, so an ASCII string
is already its own NFC form -- this is an exact shortcut, not an
approximation. It speeds up name sorting, filtering, `sameName`, path
equality, path hashing and the listing-cache keys at once.

**Derive the threshold from the measurement.** With the comparator fixed,
`offloadThreshold` rises from 2,000 to **8,000**, because 16.7 ms (one 60 Hz
frame) divided by the slowest measured per-entry sort cost (~2 µs, sorting
by type) is about 8,000 entries.

| operation | before | after |
| --- | --- | --- |
| sort 10,000 by name | 420 ms | **1.7 ms** |
| sort 10,000 by type | 786 ms | **19.9 ms** |
| sort 10,000 by date | 2.2 ms | 1.4 ms |
| filter 10,000 | 20.4 ms | **0.7 ms** |
| sort 7,999 inline (the new ceiling) | -- | 1.20 ms |
| filter 7,999 inline | -- | 0.52 ms |

## Consequences

- The old threshold had become actively harmful: the benchmark measures the
  isolate hop at **2.4 ms to move 1.7 ms of work**, 2.4x. Between 2,000 and
  8,000 entries the app was making the user wait longer in order to avoid
  jank that was no longer there.
- A comparator rewrite is a change to the order of every list in the app, so
  the benchmark asserts the new order is **identical** to a naive
  recompute-per-comparison reference over all 10,000 real entries, for all
  four sort fields in both directions. All eight pass. The 20 unit tests in
  `entry_view_test.dart` still pass unchanged.
- `_Keyed` makes the sort allocate one small object per entry. At 10,000
  entries that is cheaper than the work it removes by two orders of
  magnitude, and it is the standard decorate-sort-undecorate trade.
- `SmbEntry.mediaKind` remains a recomputing getter. Caching it on the entry
  would help any other hot caller, and there is currently only one; the cache
  belongs next to the loop that needs it rather than on a value type.
- These numbers come from loopback, which is faster than any real LAN and
  faster than phone hardware. They bound the client's own cost, which is the
  question the threshold turns on; they are not a claim about end-to-end
  latency on a device. `KNOWN_LIMITATIONS.md` records that the on-device
  measurement is still owed.

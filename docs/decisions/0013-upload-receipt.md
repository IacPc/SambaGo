# 13. `upload` returns a receipt, not a path

Date: 2026-12-07
Status: Accepted

## Context

Section 4.3 requires four conflict policies for an upload:

> Conflict dialog: overwrite / keep both / skip, with "apply to all".

Before M3 the SMB seam read:

```dart
Future<Result<SmbPath>> upload(String localPath, SmbPath remote, {...});
```

That signature cannot express three of the four outcomes. With
`ConflictPolicy.skip` the method returns the path it was asked about — exactly
what it returns on a clean write — so the caller cannot tell "the file is
already there and I left it alone" from "I have just written it". The two have
to be told apart, because:

- a skip must not be counted in bytes transferred, and the item's
  `bytesDone` must not jump to the file's size;
- the UI says something different for each ("Skipped" against "Uploaded");
- a skip of a zero-byte file and a *write* of a zero-byte file are otherwise
  indistinguishable, since both move no bytes.

`overwrite` has the same problem in a milder form: the caller cannot report
"replaced the existing file" unless it probes the server itself first, which
is a second round trip for information the write already had.

## Decision

`upload` returns a `Result<UploadReceipt>`:

```dart
final class UploadReceipt {
  final SmbPath path;    // where the bytes actually went
  final bool skipped;    // nothing was written
  final bool replaced;   // something was there and is not any more
}
```

`path` carries the `keepBoth` answer too — `clip (1).mp4` rather than the
`clip.mp4` that was asked for — so the queue can update the item's name and the
transfers screen can show where the file really landed.

The real repository decides `replaced` from an `exists` call made *before* the
policy is applied, which it was already making to apply the policy at all. No
extra round trip.

`UploadWorker` narrows the receipt to a `UploadResolution` —
`wroteNew`, `overwrote`, `keptBoth`, `skipped` — which is what the UI and the
report strings are written against.

## Consequences

- Every implementation of `SmbRepository` had to change, which is two: the
  `dart_smb2` one and the in-memory fake. The fake had been a lax stub that
  ignored the local file and three of the four policies; it now reads the real
  bytes and implements all four, because a test against a dishonest fake
  proves nothing. That is most of the value of this change.
- `test/integration/m3_uploads_test.dart` asserts the receipt against a real
  Samba server for each policy: that `overwrote` really replaced 32 bytes with
  64 KiB, that `skipped` left the 32 bytes alone, and that `keptBoth` produced
  `clip (1).bin` beside an untouched `clip.bin`.
- A caller that only wants the path writes `receipt.path`, so the common case
  did not get harder.

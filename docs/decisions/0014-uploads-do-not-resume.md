# 14. Uploads do not resume; downloads do

Date: 2026-12-07
Status: Accepted

## Context

Section 4.3 asks for resume:

> Resume: on reconnect/relaunch, continue from the last confirmed offset.

M2 gave downloads exactly that, via a `.part` file whose length is the last
confirmed offset. M3 adds uploads, and the obvious move is to do the same
thing in the other direction.

It does not work, for two reasons.

**There is no `.part` file to measure.** The resumable state of a download is
local and ours: we own the partial file and can `stat` it. The resumable state
of an upload is on the server, and what is on the server is a *hidden
temporary* that `dart_smb2`'s `uploadFile` creates and renames into place. Its
name contains a random component precisely so that two uploads of the same
file cannot collide. Nothing persists that name across a process death, so
after a relaunch there is no way to find the partial, let alone trust it.

**A partial on the server cannot be trusted anyway.** A `.part` on our own
disk was written by us and by nothing else. A temporary on a share can have
been touched by another client, another device of the same user, or a server
that cleans up stale files on a timer. Appending to it on faith is how a
corrupt file gets written with a correct length — the one failure a size check
cannot catch, which is why M2's download resume verifies content rather than
length (see `test/integration/m2_transfers_test.dart`).

Writing an upload resume would therefore mean one of:

1. tracking the temporary's name in our own database and appending to it on
   relaunch, trusting bytes we did not write;
2. hashing what is on the server before appending, which reads the whole
   partial back — as expensive as re-uploading it and slower on an asymmetric
   link;
3. our own chunked protocol over SMB, with a manifest file beside the data.

## Decision

Uploads restart from zero. `UploadWorker` documents this in the class comment,
and `TransferItem.isResumable` is unchanged, so a stopped upload still appears
as resumable *work* in the queue — it is simply re-run rather than continued.

Option 3 is not ruled out for ever; it is ruled out for M3, where the spec's
MUST is that uploads work and that conflicts are handled.

## Consequences

- A 4 GB upload interrupted at 90% costs the whole 4 GB again. Recorded in
  `KNOWN_LIMITATIONS.md`, because a user who has met M2's download resume will
  reasonably expect the same of an upload.
- The queue is simpler in the direction that matters least: an upload that
  fails has no local state to clean up beyond its staged copy.
- Nothing is written that would have to be unwritten if option 3 is built
  later: the `.part` machinery stays download-only, so there is no
  half-resumable upload path to maintain in the meantime.

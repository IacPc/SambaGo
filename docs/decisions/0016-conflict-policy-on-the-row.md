# 16. The conflict policy lives on the transfer row

Date: 2026-12-07
Status: Accepted

## Context

Section 4.3's conflict dialog has to work when the queue is not in the UI's
isolate — which, on Android, is the normal case: the queue runs inside the
foreground service's own Flutter engine (ADR 0011). So an upload can stop on a
collision while there is no UI at all, and the answer can arrive hours later
from a process that did not start the upload.

The dialog therefore cannot be a `Completer` the worker awaits. Something has
to hold "this upload is waiting to be told what to do" across a process death.

## Decision

`ConflictPolicy` is a column on the transfer row (`transferRows.conflict`,
schema v3, defaulting to `'fail'`), and a collision is an ordinary failure:
the item goes to `failed` with `SmbFailureKind.alreadyExists`.

`TransferItem.needsConflictChoice` is then derivable from state alone:

```dart
bool get needsConflictChoice =>
    direction == TransferDirection.upload &&
    state == TransferState.failed &&
    failure?.kind == SmbFailureKind.alreadyExists;
```

Answering is `resolveConflict(id, policy)`: write the new policy to the row and
transition it back to `queued`, which clears the failure. The queue picks it up
the way it picks up any retry. "Apply to all" is the UI applying the same call
to every item whose `needsConflictChoice` is true — no new mechanism.

The policy is carried over the service's data channel as a string
(`ConflictPolicy.wireName`), with `fromWire` falling back to `fail` for a value
it does not know, so a future policy name cannot make an older build overwrite
somebody's file.

## Consequences

- A collision survives the app being killed, and the user is asked the next
  time they open the transfers screen rather than never.
- An unanswered collision is visible in the queue as a failed item with a
  "Choose" button, which is also what it is: work that cannot proceed without
  a decision.
- Storing the policy means a `keepBoth` answer is remembered if the item has to
  be retried again later for an unrelated reason (the server went away
  mid-upload), rather than reverting to `fail` and asking twice.
- The schema migration is additive with a default, so a v2 database opens
  without rewriting rows.
- `fail` is the default rather than `overwrite`, which is the only safe choice
  for an enqueue path that forgot to pass one.

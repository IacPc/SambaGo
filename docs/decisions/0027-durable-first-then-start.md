# 27. Durable first, then start — and a job waits before it gives up

Date: 2026-12-08

## Status

Accepted. Replaces the "start, *then* command" rule that `TransferHost`'s doc
comment carried since M2.

## Context

`StartDownload` and `StartUpload` existed to enforce an ordering rule, and the
rule was written down on `TransferHost`:

> The ordering rule those use cases exist to enforce (start, *then* command) is
> exactly what these two members express.

and justified in `StartDownload`:

> the command has to go to whichever controller that start produced — sending
> it to the local queue first would run the transfer in the wrong isolate

The justification is false. `TransferQueue._pump` begins with
`if (!_started || _pumping) return;`, so commanding an unstarted queue writes
the database and runs nothing. The local queue is started only by
`InProcessBackgroundHost`, which is the placement where running the transfer
locally is the correct answer.

The rule's cost was a lost download, on a device, watched happening:

```
10:17:39.777  transfers.host.job: transfer job scheduled
10:17:40.695  transfers.job.isolate: transfer job isolate started
10:17:40.702  transfers.job.isolate: queue is empty; ending the job
10:17:42.240  transfers.coordinator: transfers running via local
```

`ensureRunning` schedules the job and returns; the enqueue happens after it.
The platform started the job immediately, its isolate read an empty queue,
ended, and the row was written 1.5 seconds later with nobody left to run it.
The item sat `queued` for ever.

The race was always there. It had been won by luck, because `ensureRunning`
returned in milliseconds — until a `POST_NOTIFICATIONS` prompt was added to
that path and put a human's reaction time inside it. The prompt did not cause
the bug; it stopped the bug hiding.

## Decision

**Durable first, then start, then say so.** Three steps, in this order:

1. The item is enqueued through `TransferHost.durable` — the local controller,
   which writes this isolate's database. No host is needed and none is
   consulted.
2. `ensureRunning` starts a host. Whatever isolate ends up with the queue
   pumps the database when it starts, so it *finds* the work rather than
   being handed it.
3. `controller.refresh()` tells a host that was already running to go and
   look. A queue pumps when it starts, when a worker finishes, and when it is
   told to; a host that came up before the row existed gets no other hint. The
   foreground service's `refresh` command now pumps as well as emitting, and
   `TransferQueue.pumpPending()` is public for it.

**And the job waits before giving up.** `TransferJobIsolate` used to end the
job on the first empty snapshot. It now starts a `emptyGrace` timer (ten
seconds), cancels it if work appears, and on expiry pumps the database one
last time before concluding anything. The ordering fix makes the common case
correct; the grace is what makes it *robust*, because a job is started by the
platform and not by the app, so "there is nothing to do yet" has to be a wait
rather than a verdict.

## Consequences

- **A refused host no longer throws the request away.** The row is durable, so
  the item stays queued and the next start picks it up; `Err` is still
  returned so the UI reports the failure. `start_upload_test.dart`'s "a host
  that refuses is reported, not swallowed" asserted the opposite and was
  rewritten to assert this.
- **The grace is an injectable field, not a constant.** Its default is ten
  seconds, which no test should wait out; the tests pass twenty milliseconds.
  Written as a `static const` first, which made the existing "an idle queue
  ends the job" test hang rather than fail.
- **Section 4.3 is still honoured, ten seconds later.** The spec asks for the
  wake and Wi-Fi locks released as soon as transfers are idle, and for a job
  that means ending it. Observed on a device: completion at 13:59:47.138,
  `ending the job` at 13:59:57.152 — 10.014 s, which is the grace and nothing
  else.
- **Two writers, one database, and that is fine.** The UI's isolate writes the
  enqueue; the job's isolate writes progress. They are not two *queues*: only
  one is started, which is the invariant ADR 0024 called "never both".
- **The grace is cancelled in `_shutDown`**, so a timer still counting cannot
  fire into a torn-down runtime and cancel a job the platform has already
  reclaimed.

# 26. Where the queue is, is a typed question — and a job's progress is polled

Date: 2026-12-08

## Status

Accepted. Amends the "No `sendDataToMain` equivalent, and none needed"
consequence of [ADR 0024](0024-the-transfer-host-chain.md), which was wrong.

## Context

ADR 0024 put a user-initiated data transfer job at the head of a chain:
job → `dataSync` foreground service → this isolate. Everything it says about
the chain still holds. Two of its consequences did not survive contact with a
device, and both failed in the same direction — invisibly.

### The coordinator was reading prose

`TransfersCoordinator` chose which `TransferController` the UI talks to like
this:

```dart
final inService = _host.describe == 'foreground-service';
_use(inService ? _serviceControllerFactory() : _local);
```

`describe` is a line of text for a diagnostics export. It happened to be
load-bearing while the foreground service was the first link in the chain, and
ADR 0024 put a link in front of it. From that moment `describe` returned
`'user-initiated-job'` or `'user-initiated-job (fallback: foreground-service)'`
and the comparison was **permanently false**: every start installed the local
controller, and `TransfersReady.inService` was always false.

Nothing failed. The transfer ran — in the job's isolate, correctly, to
completion — while the transfers list showed "Queued" and never moved. The
mutation testing in ADR 0024 did not catch it because it exercised
`TransferJobHostAdapter`, and this is the seam *above* the adapter: the tests
that cover the coordinator used a fake host whose `describe` was the string the
coordinator wanted.

### "The UI reads the database" is only half true

ADR 0024 reasoned that a job needs no channel back to the UI:

> **No `sendDataToMain` equivalent, and none needed.** The UI reads the
> database, which is the durable record either way.

The UI does read the database. It *re-reads* it on a revision tick, and the
doc comment on `transferList` says why:

> drift only re-runs a stream query for writes made through its own instance,
> so without the revision a service's progress would never reach this list

The foreground service ticks that revision over `flutter_foreground_task`'s
data channel. A job has no channel — which is exactly the premise ADR 0024
started from — so nothing ticked, and the list had no reason to look at the
database again. The durable record was right and unread.

## Decision

**`BackgroundHostPlacement`**, asked of the host, replaces the string match:
`thisIsolate`, `foregroundService`, `userInitiatedJob`. `describe` stays, and
is demoted in its own doc comment to prose that nothing branches on. A host
that delegates answers for whoever is really running, not for itself — a job
host that fell back to the service is a `foregroundService`, because that is
where the queue is and what the UI has to talk to.

**`JobTransferController`** is what the coordinator installs for a job.
Commands go to the local controller, which owns the database write the job
reads. Progress comes back by **polling** that database every 750 ms, deriving
a `QueueSnapshot` from the stored rows and measuring rates with
`TransferRateTracker` — the rows hold totals, and a rate is a difference over
time, so it can only be measured on this side.

Polling is the worse mechanism and is chosen anyway, because across an isolate
boundary with no channel over it there is no better one. It is bounded: it
stops as soon as the queue is empty *and* the job has gone, and any command
starts it again.

## Consequences

- **An enum with three cases, not a bool.** The difference between the last
  two is the whole point: a foreground service has a command channel back to
  the UI and a job does not. A bool would have collapsed exactly the
  distinction that was missing.
- **A test that pins the disagreement.** `FakeHost`'s default name is
  `'foreground-service'` — the string the old code matched — so a test can set
  the placement to a job and leave the name alone, reproducing the bug's exact
  shape: a host still calling itself one thing while running somewhere else.
- **Polling costs a timer while a transfer runs and the UI is open**, and
  nothing when either is untrue. The rate shown is smoothed over two seconds
  regardless, so a finer interval would not make the numbers better.
- **A read that fails is logged at `fine` and dropped.** The next tick tries
  again and the list keeps what it had; a database hiccup should not empty the
  screen.
- **`JobTransferController` polls from the moment it is built.** Written the
  other way first — waiting to be commanded — which published nothing at all,
  because by the time the controller exists the download has already been
  enqueued. A test caught it by hanging.
- **The diagnostics export still cannot see a background isolate's records.**
  `AppLog`'s ring buffer is per-isolate, so the job's and the service's log
  lines reach `logcat` but not "Export diagnostics". Recorded in
  `KNOWN_LIMITATIONS.md`; it is a different problem from this one and wants a
  different answer.

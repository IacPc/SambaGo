# ADR 0030: A stopped job leaves work runnable, and is not rescheduled while running

Date: 2026-12-31
Status: accepted

## Context

Device run of 2026-12-31 (`docs/reports/device-qa-2026-12-31.md`):

- A second Download during a first one paused the first. Every enqueue called
  `JobScheduler.schedule` with the same job id, which stops a running job.
- After Wi-Fi off, airplane mode or a system stop, transfers stayed paused.
  `onStopJob` checkpointed them as `paused`, which only the user can undo,
  although the platform was about to run the job again.

## Decision

1. `schedule` does nothing while the job is running; the running job reads new
   rows from the database. A job that is only pending is still replaced, so a
   user's tap does not wait out a backoff.
2. `onStopJob` detaches the job at once, so it no longer counts as running.
3. A stopped job leaves running items `queued`, or `waitingForNetwork` when the
   stop reason is the connectivity constraint. A starting job re-queues the
   latter. `paused` again means only that the user paused it. The `dataSync`
   service is unchanged: its timeout has no rerun coming.
4. The queue retries waiting items on any change of network, not only on
   offline to online: with mobile data on, losing Wi-Fi is never "offline".
5. The job reads the stored rows before ending for lack of work, because an
   enqueue no longer restarts a running job.

6. "Is the job running" means running, not scheduled. A stopped job can sit
   pending, constraints met, well past its backoff (seen: over two minutes).
   Opening or returning to the app schedules again, which replaces it and
   starts queued work at once.

## Consequences

An enqueue that lands between that last read and the job ending, a window of
one platform-channel hop at the end of a ten second grace, is not scheduled.
The item stays `queued` until the next transfer or the next launch.

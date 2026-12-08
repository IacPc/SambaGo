# 24. Three transfer hosts in a chain, not one replaced by another

Date: 2026-12-08

## Status

Accepted. Revisit when `minSdk` reaches 34, at which point the middle link
can go.

## Context

Section 6.2's stretch:

> SHOULD (stretch, API 34+): migrate to user-initiated data transfer jobs
> (`JobInfo.Builder.setUserInitiated(true)`, `RUN_USER_INITIATED_JOBS`,
> mandatory notification). This is Android's recommended path for
> user-started transfers and is exempt from regular job quotas. There is no
> Jetpack wrapper, so it's custom Kotlin.

The word in the spec is "migrate", and the obvious reading is: delete the
`dataSync` foreground service, schedule a job instead. That reading is wrong
for this app, for one blunt reason: **`minSdk` is 24**. A user-initiated job
needs API 34, so a migration would leave every device between Android 7 and
Android 13 with no way to transfer a file in the background at all.

What the job actually buys is one thing, and it is worth having: exemption
from the 6 h / 24 h cap that `dataSync` carries when targeting 35+. The app
already survives that cap -- `Service.onTimeout` checkpoints the queue and
marks items "paused -- open the app to continue", per ADR 0001 -- but
surviving a cap is not the same as not hitting it. A user copying a large
library should not have to come back every six hours.

## Decision

A chain, strongest link first, chosen at runtime:

1. **A user-initiated data transfer job**, on API 34+ with the permission held
   and an Activity in the foreground. Exempt from the quota.
2. **The `dataSync` foreground service**, which is what runs today.
3. **This isolate**, which is correct on iOS and desktop and is Android's last
   resort.

`TransferJobHostAdapter` is the first link and takes the second as its
`fallback`, exactly as `ForegroundServiceHost` already took the third. The
seam is `BackgroundHost`, a four-method interface that existed before any of
this, which is why a third implementation cost no changes to feature code.

The choice is made at runtime, not at build time, because whether a job can be
had is a question only the platform can answer: the permission may be absent
from a build, the app may not be visible, and `JobScheduler` may refuse for
reasons it does not break down.

**A refusal is a value, not an exception.** `TransferJobRefusal` has five
cases and every one of them means "use the foreground service". Making them
exceptions would mean a download failing because of a scheduling decision the
user cannot see and did not make.

## Consequences

- **Never both.** Two hosts on one queue would be two isolates on one
  database, which is the single outcome worse than neither. The adapter starts
  a job *or* the service, and a mutation that starts both fails a test.
- **The fallback is not a one-way door.** A refusal can be transient -- the
  app was backgrounded, the scheduler was busy -- so the next start tries for
  the exemption again. A mutation making it sticky fails a test.
- **A second entry point and a second isolate driver.**
  `startTransferService` hands itself to `flutter_foreground_task`'s
  `TaskHandler` and talks to the UI over that plugin's channels, which belong
  to the plugin's own service. A `JobService`-hosted engine has nothing on the
  other end, so `startTransferJob` and `TransferJobIsolate` exist alongside
  them. The duplication is real and is the price of the plugin not owning this
  path.
- **No `sendDataToMain` equivalent, and none needed.** The UI reads the
  database, which is the durable record either way.
- **`setNotification` is on `JobService`, not on `JobInfo.Builder`.** Written
  the wrong way first and caught by the Kotlin compiler; the notification is
  therefore posted by the running job, and its words travel in the job's
  extras because the platform constructs the service with no other way to be
  told what to say.
- **One honest gap**: `updateNotification` posts to the channel and id rather
  than handing the system a revised `JobInfo`, because a running job's
  notification cannot be replaced that way. Whether the platform treats that
  as the same notification has not been observed on a device.
- **Three platforms, one checkpoint response.** `onStopJob`,
  `Service.onTimeout` and iOS's expiring background task take execution away
  for three different reasons, and the right answer to all three is `stop()`:
  pause, do not fail.

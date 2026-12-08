# 22. Two iOS reprieves, not one abstraction over both

Date: 2026-12-08

## Status

Accepted. Revisit once `BGContinuedProcessingTask` has run on a device, which
has not happened: there is no macOS machine in this project's environment.

## Context

Section 7: "iOS: `beginBackgroundTask` for a short grace period;
`BGContinuedProcessingTask` on iOS 26+ for a user-initiated transfer with
system progress UI. It can expire, so checkpoint and resume on the next
foreground. Below iOS 26, transfers pause when the app is suspended and resume
on return."

iOS hands out two unrelated things:

- **`beginBackgroundTask`** is tens of seconds, available on every supported
  version, taken synchronously, and ended by the system without warning.
  Enough to close a file and write a checkpoint; not enough to finish a
  download.
- **`BGContinuedProcessingTask`** is iOS 26+, minutes rather than seconds, and
  comes with system progress UI. It is *submitted*, not requested: the system
  decides, and may refuse -- Background App Refresh off, a throttled device, a
  queue already full.

Android's foreground service is a third thing again: it runs until stopped,
and does not expire.

## Decision

Take both, in that order, and tell Dart which it got.

`begin()` always calls `beginBackgroundTask` first and keeps it, then on iOS
26+ submits a continued task on top. The grace period is the floor: if the
submit is refused, the app still has its seconds, and the grant reported back
is `graceOnly` rather than `none`.

A refused submit is **normal rather than exceptional**, so it is not an error.
`request.strategy` is `.queue`, not `.required`: a file transfer is not worth
asking the system to run on a device that is thermally throttled.

The grant is reported to Dart as an enum -- `none`, `graceOnly`, `continued`
-- because the difference is real and a caller that cannot see it cannot tell
a transfer that will survive four minutes from one that will survive thirty
seconds.

Android gets a `NoBackgroundGrace` whose `begin` returns `none`. That is the
correct answer and not a stub: there is nothing to ask the platform for,
because the foreground service is already running.

## Consequences

- One interface, two platforms, and the weaker platform returns `none` rather
  than pretending. A single abstraction *over* both would have to promise the
  weaker of the two guarantees everywhere, which would mean Android's service
  looking expirable when it is not.
- The expiry handler is shared. When the reprieve ends there is no time to
  finish anything, so the only correct action is `stop()` -- exactly what
  Android's `Service.onTimeout` already does. Two platforms take execution
  away for different reasons and the right response is identical, which is why
  `TransferQueue` has one handler rather than two.
- Paused, not failed. A user whose transfer "failed" because they locked their
  phone would have to start over.
- The reprieve is **per queue**, taken when the pump finds work and released
  the moment there is none. `beginBackgroundTask` hands out a fresh identifier
  on every call, so a per-transfer reprieve would leak every one but the last
  -- and iOS terminates an app that holds one past its deadline, so a leak is
  a crash rather than waste.
- The channel is built only on iOS. `TransferRuntime` picks the
  implementation, because the transfer service isolate runs on Android and an
  iOS channel there would be a dead object for the life of the process.
- None of the Swift has been compiled. See `KNOWN_LIMITATIONS.md`; in
  particular `BackgroundTaskHostImpl.swift` is not in `project.pbxproj` and
  must be added in Xcode before it does anything.

# ADR 0031: An open player holds the loopback proxy

Date: 2026-12-31
Status: accepted

## Context

On a device, pausing the system video player for about seven minutes broke
playback (`docs/reports/device-qa-2026-12-31.md`, D4). A paused player stops
reading, the proxy drops the stalled response after `stallTimeout` (2 min),
and with no connection left it stopped itself `idleTimeout` (5 min) later,
taking the token and port the player still held.

Section 5 of the spec asks for auto-stop when idle.

## Decision

"Idle" means no connection **and no open player**. `StreamingSession.whilePlaying`
holds the proxy while the external handoff or the in-app player is outstanding.
When the player closes, the session stops as before. An idle stop also stops
the foreground service, which it used not to.

A longer timeout was rejected: any figure is a pause length that breaks.

## Consequences

A paused player keeps a listening loopback socket and the streaming
notification for as long as it is open. The proxy takes no wake lock. If the
player's closing is never reported (the Activity was destroyed), the proxy
stays until the notification's Stop button or the process ends.

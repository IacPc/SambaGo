# 1. Foreground service types: dataSync for transfers, specialUse for streaming

Date: 2026-12-06
Status: Accepted, but the `specialUse` half needs a human to file a Play
Console declaration before release.

## Context

Android 14 made every foreground service declare a type, and Android 15 (API
35) added a cumulative runtime cap to some of them: a `dataSync` or
`mediaProcessing` service may run for at most 6 hours in any 24-hour window,
after which the system calls `Service.onTimeout` and then kills the service if
it does not stop itself.

SambaGo has two long-running jobs, and they have genuinely different shapes:

1. **Transfers** (section 4.3). Bounded work with a known end. A queue of
   uploads and downloads that the user started deliberately.
2. **The loopback streaming proxy** (section 4.4.1). Unbounded work: it lives
   as long as an external player keeps asking for bytes, which is as long as
   somebody is watching.

The available types are a poor fit for the second job. The obvious candidate,
`mediaPlayback`, is documented for an app that is itself playing media and
requires a `MediaSession`; SambaGo hands the stream to VLC or MX Player and
plays nothing. Declaring `mediaPlayback` to borrow its exemption would be a
false declaration, and Play's review targets exactly that.

## Decision

**Transfers use `dataSync`.** It is the honest description, and the 6-hour cap
is acceptable because a transfer queue has an end. `Service.onTimeout` is
implemented: it checkpoints every in-flight transfer to the database with its
byte offset, stops the service, and posts a notification saying the queue was
paused and can be resumed. A resumed transfer continues from the checkpoint
rather than restarting.

**The streaming proxy uses `specialUse`,** with
`PROPERTY_SPECIAL_USE_FGS_SUBTYPE` set to a string explaining that the service
is a loopback HTTP proxy serving an external media player. `specialUse` has no
runtime cap, so a three-hour film does not get cut off at an arbitrary point.

The two are separate services, not one service with two types. A combined
service would have to carry the union of both types, which means inheriting
`dataSync`'s cap on the streaming path -- the exact outcome this decision
exists to avoid.

## Consequences

- `specialUse` requires a declaration in the Play Console describing the use
  case, and Google reviews it. If the declaration is rejected the fallback is
  to accept the `dataSync` cap on streaming and surface a clear "playback
  stopped after 6 hours" message. **This is the one part of this decision that
  a human must carry out; it is recorded in KNOWN_LIMITATIONS.md.**
- On API 34 and below, `specialUse` is accepted without the cap, so behaviour
  is uniform.
- `onTimeout` must be tested deliberately, because it is hard to reach
  naturally. M2 drives it directly rather than waiting 6 hours.

## Alternatives rejected

**`mediaPlayback` for the proxy.** Requires a `MediaSession` the app does not
have and describes playback the app does not perform. Declaring it would be
untrue, and the spec's section 5 rules out misrepresentation of this kind.

**No foreground service; rely on the activity.** The proxy would die whenever
the user left the app -- which is precisely when they are watching in another
app. Unworkable.

**One service for both jobs.** Simpler, but it forces the stricter cap onto
the streaming path. Rejected for that reason alone.

# 28. A job's notification is one notification, and it has a bar

Date: 2026-12-08

## Status

Accepted. Settles the "one honest gap" recorded in
[ADR 0024](0024-the-transfer-host-chain.md) and open question 7 in
[M5's report](../reports/M5.md), both of which said this could only be
answered on a device.

## Context

ADR 0024 ended with a question it could not answer:

> **One honest gap**: `updateNotification` posts to the channel and id rather
> than handing the system a revised `JobInfo`, because a running job's
> notification cannot be replaced that way. Whether the platform treats that
> as the same notification has not been observed on a device.

M5 added that this was "the likeliest thing in that path to be wrong, and it
would show as a duplicate rather than as a failure".

A second thing turned up while answering the first. The notification had no
progress bar: `setProgress` appeared nowhere in the Kotlin, so a transfer
showed a title and the line "Downloading 1 file · 42%" and nothing else.
Section 6.2 asks for "a progress notification", and section 4.3 for "per-item
progress, speed (smoothed), ETA". A percentage inside a string is not a
progress notification — and the collapsed notification, which is what the user
usually sees, is exactly where a bar does the work that text cannot.

## Decision

**`updateNotification` carries a position**, so the Pigeon signature is
`updateNotification(String title, String text, int? percent)` and
`TransferJobService.notification` calls
`setProgress(100, percent, false)`.

**`percent` is nullable, and null is meaningful rather than absent.** It means
"there is no honest position to draw", which covers two situations that look
the same from Dart: nothing is running, and something is running whose total
has not come back from `stat` yet. Android has a separate indeterminate bar
for precisely that, and drawing a zero instead would claim a transfer had not
started.

**The percentage stays in the text as well as the bar.** Not redundancy: a
`setProgress` bar is not readable by a screen reader, and `TalkBack` gets the
figure only from the content text. `TransferNotificationBody.percentOf` is
shared by the two callers so the bar and the words cannot drift apart.

## Consequences

- **Observed on a device: one notification, with the bar.** Posting to the
  same channel and id *does* revise the job's notification rather than adding
  a second one, so the gap ADR 0024 left open is closed in the reassuring
  direction and no duplicate-suppression work is needed. Realme RMX5085,
  Android 16 / API 36.
- **This was only ever answerable this way.** A running job's notification is
  owned by the system; no unit test can see what the shade shows. That is why
  it sat open for two milestones.
- **`percent` is a `Long?` on the Kotlin side**, because that is what Pigeon
  generates for a Dart `int?`, and is narrowed with `coerceIn(0, 100)` before
  it reaches `setProgress`. A rounded percentage of a fraction that is
  `clamp`ed upstream should never be outside that range; the clamp is there so
  that a future caller cannot make the platform throw.
- **The foreground service's notification is unaffected.** Its progress is
  `flutter_foreground_task`'s to draw, and it is a separate surface with its
  own behaviour — not re-verified here.

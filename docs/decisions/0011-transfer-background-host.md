# 11. Transfers run in a foreground service's own isolate

Date: 2026-12-07
Status: Accepted

## Context

Section 3.3 requires the transfer queue not to depend on the Activity or the
FlutterView being alive, and section 6.2 says why it is not a preference:
since Android 14 the cached-apps freezer freezes a cached process about ten
seconds after the user switches away. Section 4.3's acceptance test is
explicit — "swiping the app away doesn't stop transfers on Android".

So the queue runs in a Dart isolate owned by a `dataSync` foreground service,
via `flutter_foreground_task`'s `TaskHandler`. That isolate is a **second
Flutter engine**, not a second isolate in the same one, and almost every
difficulty here follows from that one fact:

- Nothing the UI constructed exists in it. No provider graph, no database, no
  session pool, no `BuildContext`.
- Only simple types cross between the two. Drift's own documentation names
  this case: isolates "across different Flutter engines … are unable to handle
  most objects".
- The Flutter embedding auto-registers *plugins* on the service's engine, but
  not an app's own Pigeon channels.

## Decision

**`BackgroundHost` is the interface, with two implementations.**
`ForegroundServiceHost` on Android, `InProcessBackgroundHost` everywhere else
— which is what section 7 specifies for iOS, and what the tests use. Feature
code depends on neither: it goes through `TransfersCoordinator`.

**The service's isolate builds everything itself.**
`TransferRuntimeBuilder.build()` opens the database, the server repository,
the credential store and the SMB sessions from scratch. This is section 3.3's
own instruction — "the background isolate opens its own SMB pool and reads
credentials from secure storage itself; the UI never passes passwords over
ports" — and it replaces an earlier sketch in which the UI published a drift
connect port over `IsolateNameServer` for the service to attach to. That was
abandoned for three reasons: it needed drift's `@internal`
`RunningDriftServer` to get a port that accepts more than one connection;
`serialize: true` would have put every progress write through a serialising
round trip to another engine; and it made the service unable to start unless
the UI had run first, which is exactly when a service is least likely to be
needed.

**The UI and the service hold separate database connections**, so the database
file is opened with `journal_mode = WAL` and `busy_timeout = 5000`. The
defaults do not survive two connections: the rollback journal serialises them
one at a time, and the default busy timeout of zero fails a statement rather
than waiting.

**Commands and progress go over the plugin's data channel**, as
`Map<String, Object?>` of primitives — `TransferCommand` and `TransferEvent`.
This is section 3.3's "the UI talks to it through ports/messages", using the
channel the plugin already provides (`sendDataToTask` / `sendDataToMain`)
rather than a second one over `IsolateNameServer`.

**`TransferEvent` carries a revision, not the queue.** drift re-runs a stream
query only for writes made through its own instance, so the UI's `watchAll`
never fires for the service's writes. A monotonic revision on every event is
the nudge that makes the UI re-read; it is one integer rather than the whole
queue on every progress tick, and the live rates the app bar and the progress
rows need travel in the same message.

**Exactly one queue is live at a time.** The coordinator starts the service
*or* the local queue, never both: two queues over one database would each pump
and run the same item twice. `TransfersCoordinator` reads the host's
`describe` to learn which way the start went and swaps the controller to
match.

**Notification wording is loaded from the ARB files inside the service**, with
`lookupAppL10n(Locale)` against `PlatformDispatcher.instance.locale`. That
generated function needs no `BuildContext`, so the service gets the same
strings and the same plurals as the UI. The alternative considered was passing
rendered text in from the UI, which fails for the case that matters: the
platform can restart the service when no UI is running.

**The app registers its own Pigeon channels on the service's engine**, from
`SambaGoApplication.onCreate` via
`ForegroundService.addTaskLifecycleListener`. Without it, a download finishing
inside the service — the common case, since that is what the service is for —
would have no way to publish.

## Consequences

- A refused foreground service **degrades rather than fails**. The user asked
  for a download; running it only while the app is open is worse than a
  service and much better than not running it. A refused
  `POST_NOTIFICATIONS` likewise returns `started: true` with
  `notificationsAllowed: false`, because section 6.2 says the service still
  runs and the user is told the notification is hidden.
- `Service.onTimeout` needed no Kotlin. The plugin overrides both overloads
  and surfaces the result as `onDestroy(_, isTimeout)`. The queue's own
  `stop()` is the checkpoint section 6.2 asks for: it cancels the workers,
  waits briefly, and leaves every item `paused`.
- The service **stops itself when the queue empties**. Section 4.3 requires
  the wake and Wi-Fi locks to be released as soon as transfers are idle, and
  the plugin ties both to the service's lifetime, so this is how that happens
  rather than by separate lock code.
- A command can be lost if the service stops between the tap and the send.
  That is accepted and logged, not retried: the queue's state is in the
  database, and the user's next tap starts the service again.
- The notification deep link is a literal in the service's file rather than
  `Routes.transfers`, because importing the router would pull every screen in
  the app into the service's engine. `test/app/router_test.dart` asserts the
  two agree.
- `android:name` on `<application>` is this app's own class rather than the
  usual `${applicationName}` placeholder. The placeholder's default is the
  `android.app.Application` that `SambaGoApplication` extends, so nothing is
  lost; a future `--base-application-name` would need this reconciled by hand.
- **Not verified on a device.** Everything above is reasoned from the
  platform's documented behaviour and tested against fakes on a Linux host.
  The service genuinely starting, surviving a swipe-away, and hitting
  `onTimeout` after six hours are the three claims that need hardware. See
  `KNOWN_LIMITATIONS.md`.

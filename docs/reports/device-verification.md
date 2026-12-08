# Device verification: the transfer job on real hardware

Date: 2026-12-08
Device: Realme RMX5085, Android 16 / API 36
Server: `accreye1.local`, share `IACOPO_SHR`, SMB 3.0+, over Wi-Fi

Not a milestone. M5 closed with seven open questions, two of which were "a
device" and "an Android 14+ device, for the job". This is what happened when
one was plugged in.

## The headline

Section 6.2's user-initiated data transfer job works end to end, and **did not
work at all before today**. Every milestone through M5 reported it as written,
analysed, unit-tested and mutation-tested. It had never once moved a byte.

```
13:59:41.312  transfers.host.job: transfer job scheduled
13:59:41.331  transfers.coordinator: transfers running via job
13:59:42.405  transfers.job.isolate: transfer job isolate started
13:59:42.452  transfers.sessions: opened a transfer session for deb28e8c.../IACOPO_SHR
13:59:47.129  transfers.destination.mediastore: published through MediaStore
13:59:47.137  transfers.queue: completed 2e08e123...
13:59:57.151  transfers.job.isolate: queue is empty; ending the job
```

~19 MiB in 4.7 s (≈4 MiB/s), published through MediaStore, one notification
with a progress bar, and the job releasing its own network and quota exemption
10.014 s after the last item — which is the ten-second grace and nothing else.

## Seven bugs, and what they have in common

In the order they were found. The order matters: each one was hiding the next.

1. **The previous session's fix was aimed at the wrong thing.** It added
   `GeneratedPluginRegistrant.registerWith` to the job's engine, on the belief
   that a hand-built `FlutterEngine` gets no plugins. It gets them:
   `FlutterEngine(Context)` registers them itself. Three fresh job engines
   each answered the manual call with ~20 "already registered with this
   FlutterEngine" warnings, 62 in all. Removed.

2. **No Flutter binding in the job's entry point.** `startTransferJob` never
   called `WidgetsFlutterBinding.ensureInitialized()`. `runApp` does it for
   the UI isolate and `flutter_foreground_task` does it inside
   `setTaskHandler` for the service, so neither of the other two hosts had to
   say it, and this one was written in their image. The entry point threw
   `Binding has not yet been initialized` on its first line. Kotlin had
   already posted the notification and taken the exemption, because that is
   Kotlin's work and happens whatever Dart does — so the job looked healthy
   and did nothing. **This was the original symptom** the session had been
   chasing since before the first fix.

3. **Neither background isolate had a log sink.** `AppLog`'s own class doc
   says "Call `install` once per isolate. The background host installs its
   own." No background host did. Every record from the service's isolate and
   the job's isolate was dropped. This is why bug 2 looked like silence rather
   than a crash, and why the fix for bug 2 appeared not to work: it *had*
   worked, invisibly, and had already downloaded a file.

4. **`TransferJobHost` was registered on the Activity's engine only.** From
   the job's engine, `updateNotification` and `cancel` both returned
   `channel-error`. The download still completed, so the symptom was a frozen
   notification and a job that logged "queue is empty; ending the job" and
   then could not end itself — holding its engine and its quota exemption
   until the platform reclaimed it.

5. **`POST_NOTIFICATIONS` was never requested on the job path.** The code said
   so deliberately: "Android attaches it itself from the request, so unlike
   the foreground service there is no POST_NOTIFICATIONS branch here. The
   permission is still requested by the fallback path." A notification the app
   may not post is not shown whoever attaches it, and the fallback stopped
   running the moment the job became the preferred link. On the device the
   permission was `granted=false`, never prompted. Meanwhile
   `BackgroundHostStart.notificationsAllowed` defaults to `true`, so the UI
   never showed `transfersNotificationsHidden` either — the string written for
   exactly this case was unreachable.

6. **The ordering race that fix exposed.** Adding the permission prompt put a
   human's reaction time inside `ensureRunning`, which runs *before* the
   enqueue. The job booted, read an empty queue and ended 1.5 s before the row
   was written; the item sat `queued` for ever. The race was always there and
   had been won by luck.
   [ADR 0027](../decisions/0027-durable-first-then-start.md).

7. **The coordinator chose its controller by string match.**
   `_host.describe == 'foreground-service'` was true only while the service
   was the first link in the chain. ADR 0024 put a link in front of it, so
   every start installed the local controller and `inService` was always
   false: a transfer finished in the job's isolate while the list showed
   "Queued" and never moved.
   [ADR 0026](../decisions/0026-where-the-queue-is-is-a-typed-question.md).

And one more, found by a test rather than the device, in code written today:
`JobTransferController` only began polling when commanded, and `refresh()`
read once without starting its timer. On the device it would have published a
single snapshot and gone quiet — which looks almost exactly like bug 7. The
test caught it by hanging.

**What they have in common: not one of them threw.** The unit suite was green
through all seven. A job that takes a quota exemption and transfers nothing, a
background isolate with no voice, a channel on the wrong engine, a permission
never asked for, a progress notification with no progress in it — every single
failure mode here was silence. Two of them (3 and 7) actively disguised the
others.

The second thing they have in common: **four of the seven were defended in a
comment.** Bugs 1, 5, 6 and 7 each had reasoning written next to them
explaining why the code was right. The reasoning was plausible, and in three
cases had been true when it was written.

## What the device settled

M5's open question 7 asked whether `updateNotification` revises the job's
notification or posts a second one, and called it "the likeliest thing in that
path to be wrong". **One notification, with the bar.** Posting to the same
channel and id revises it.
[ADR 0028](../decisions/0028-a-jobs-notification-is-one-notification.md).

That question also uncovered the bar's absence: `setProgress` appeared nowhere
in the Kotlin, so a "progress notification" was a title and the text
"Downloading 1 file · 42%". The Pigeon channel now carries a nullable
`percent`, where null means "no honest position" and Android draws its
indeterminate bar.

## What is still not verified

- **The exemption itself**, which is the whole reason the job exists. A 19 MiB
  transfer proves the mechanism; it does not go near the 6 h / 24 h cap.
- **A reschedule after `onStopJob`**, and a transfer interrupted mid-flight.
- **The foreground service path**, which is what every device below API 34
  uses. Today's device takes the job on every start, so link 2 of the chain
  was never exercised. Bugs 3 and 5 both touched it.
- Everything else M5 listed: the external-player handoff, libmpv decoding,
  mDNS on a real network, the Android 17 permission flow, iOS, a signing key,
  a screen reader.

## Numbers

**Tests.** 1,296 pass, 61 skipped (the integration tests; the podman Samba
server was not up). The suite stood at 1,278 pass / 61 skipped at the start of
this session, so **18 net new tests**, across: the notification permission
being asked for and its refusal reported; the bar's position and its null;
the coordinator's placement choice, including a host whose name disagrees with
it; `JobTransferController`'s polling, its stopping, and its restart on a
command; and the grace holding, expiring, and finding work that arrived
inside it. Two existing tests were rewritten rather than added to, because
they asserted behaviour this work deliberately changed.

M5's report claims 1,323 — that figure does not reconcile with 1,278 + 61 and
I have not chased why. Treat the two as measured on different bases.

**Analyze.** 0 issues.

**Not re-run**: release builds, app bundle size, the 16 KB alignment check,
mutation testing.

## Commands

```bash
export PATH="/opt/flutter/bin:$PATH"
export PATH="$HOME/Android/Sdk/platform-tools:$PATH"

flutter analyze && flutter test
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk

# The only way to watch the job, and only since `installAppLog`:
adb logcat -c && adb logcat -v time | grep -E '/flutter'

# Whether a download actually landed:
adb shell content query --uri content://media/external/downloads \
  --projection _display_name:relative_path:date_added | tail -5
```

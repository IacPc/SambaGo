# 17. The streaming keep-alive is the app's own Kotlin service

Date: 2026-12-07
Status: Accepted

## Context

Section 4.4.1's proxy has to keep serving ranges while the user is in VLC, which
means the app's process has to stay alive and unfrozen with no Activity in the
foreground. Android's cached-apps freezer suspends a cached process roughly ten
seconds after it becomes cached, and a frozen process does not answer a socket.
A foreground service is the only thing that prevents it.

The app already runs one foreground service: the transfer queue's, provided by
`flutter_foreground_task` (ADR 0011). The obvious move is to reuse it.

It does not work. `flutter_foreground_task` owns exactly one service class, and
a service declares exactly one `foregroundServiceType` in the manifest. ADR 0001
established that the transfer queue is `dataSync` and the streaming proxy must be
`specialUse`, because `dataSync` carries a 6 hour per 24 hour cap that would cut
a long film partway through. Two types cannot share one declaration, and
declaring both on one service would make every transfer claim a type that Play
reviews separately.

## Decision

`StreamingService` is the app's own `android.app.Service`, in Kotlin, declared
separately in the manifest as `specialUse`. It runs no Flutter engine: it exists
only to hold the process up and show a notification with a stop button. The
proxy itself stays in the main isolate, where its token registry already lives.

Dart reaches it through a Pigeon host API (`StreamingServiceHost`:
`start`/`update`/`stop`/`isRunning`) and hears the stop button through a Pigeon
Flutter API (`StreamingServiceEvents.onStopRequested`). `StreamingServiceBridge`
is the object that couples the two; `MainActivity` attaches it in
`configureFlutterEngine` and detaches in `onDestroy`.

`StreamingServiceController` is registered on the transfer service's engine as
well as the Activity's, so `isRunning` answers truthfully from either side even
when the Activity is gone.

The subtype Play reviews the `specialUse` declaration against lives in
`res/values/strings.xml` as `streaming_fgs_subtype`, referenced by the manifest
`<property>`. An absent property makes the service fail to start on API 34+,
with no symptom other than a service that will not start.

## Consequences

- A viewing session is not capped at six hours, which is the whole point of
  ADR 0001's split.
- The service is `android:stopWithTask="true"` and calls `stopSelf` from
  `onTaskRemoved`. The proxy's registry is in the main isolate, so if the task
  is gone every URL the player still holds would 404 anyway: a notification
  outliving the task would describe nothing.
- `START_NOT_STICKY`, because a service the platform restarts by itself would
  come back with no registry behind it.
- The notification channel is `IMPORTANCE_LOW`: no sound each time a file starts
  playing.
- A Play Console declaration for `specialUse` needs a person. It is not
  something this repository can do, and it is recorded in
  `KNOWN_LIMITATIONS.md` rather than hidden.
- `MainActivity` had to become a `FlutterFragmentActivity` for an unrelated but
  simultaneous reason; see ADR 0018.
- Two foreground services means two notifications when a download and a stream
  overlap. That is honest -- they are two pieces of work the user can stop
  independently -- and the alternative is one notification that lies about one
  of them.

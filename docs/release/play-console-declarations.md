# Play Console declarations

Everything on this page needs a person with Play Console access. Nothing in
the repository can satisfy it, and a release is blocked until it is done:
Google Play rejects an app that declares a foreground service type without a
matching console declaration.

Two service types are declared in `AndroidManifest.xml`, and they need
separate declarations because Play reviews each type separately.

---

## 1. `specialUse` — the loopback streaming proxy

**Service:** `com.example.samba_go.StreamingService`
**Type:** `specialUse`
**Manifest subtype property:** `android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE`

### Why this type and not another

Worth having ready, because this is the question a reviewer asks.

`mediaPlayback` would be the obvious choice and is wrong: the app is not the
thing playing the media. It runs a loopback HTTP server, and the playing is
done by VLC, MX Player or whichever app the user chose. Declaring
`mediaPlayback` would claim a role the app does not have.

`dataSync` is also wrong, and this one matters: when targeting API 35+,
`dataSync` may run at most 6 hours in any 24, and the cap would cut a long
viewing session in half. ADR 0001 records the reasoning.

So: `specialUse`, with the subtype spelling out what it really is.

### Subtype text (as declared in the manifest)

> Loopback HTTP proxy that streams a user-selected LAN video file to the
> user's chosen player app.

### Declaration text to paste into the console

> SambaGo is an SMB2/3 client for network file shares. When the user chooses
> to play a video or audio file stored on their own NAS or file server, the
> app starts an HTTP server bound to 127.0.0.1 and hands a localhost URL to
> the player app the user picked (VLC, MX Player, mpv, or the system
> default). The server reads the file from the user's server over SMB and
> serves it to that player as RFC 9110 byte ranges, so the user can seek
> without downloading the whole file first.
>
> The foreground service exists only to keep this loopback server reachable.
> Handing a URL to another app makes SambaGo a cached process, and since
> Android 14 the cached-apps freezer suspends such a process about ten
> seconds later -- which would stop the stream mid-playback.
>
> The service runs for exactly as long as a playback session is in progress
> and is stopped as soon as the last one ends. It serves only 127.0.0.1: no
> traffic leaves the device from this server, and no other app or device can
> reach it.
>
> `mediaPlayback` is not appropriate because SambaGo is not the app playing
> the media -- the user's chosen player is. `dataSync` is not appropriate
> because its 6-hour daily limit would interrupt a feature-length film.

### Demo video

Needs a device. The shot list Play asks for:

1. The app open, a server's share browsed, a video file visible.
2. The user tapping the file and choosing an external player.
3. The player opening and playing, with the SambaGo notification visible in
   the shade -- this is the moment the service is doing its job.
4. Seeking within the video, to show the range server working.
5. Closing the player, and the notification disappearing: the service stops
   with the session.

Narration or captions should say "the foreground service keeps the local
streaming server alive while the user's chosen player reads from it".

---

## 2. `dataSync` — the transfer queue

**Service:** `com.pravera.flutter_foreground_task.service.ForegroundService`
**Type:** `dataSync`

### Declaration text to paste into the console

> SambaGo transfers files between the user's device and their own SMB file
> server (a NAS, a Windows share, or a Linux Samba server). When the user
> starts a download or upload, a foreground service with a progress
> notification runs the transfer queue.
>
> The service is started only by a user action -- tapping download, upload, or
> sharing files into the app -- and stops as soon as the queue is empty. The
> notification shows the number of files in progress and the overall
> percentage, and the user can pause or cancel from the app.
>
> Without the service the transfer would stop when the user leaves the app:
> since Android 14 the cached-apps freezer suspends a cached process about ten
> seconds after it becomes cached. A 20 GB upload that only runs while the
> screen is on is not a usable feature.
>
> The service handles `Service.onTimeout`: when the 6-hour daily `dataSync`
> budget is reached it checkpoints every transfer's byte offset, stops within
> seconds, and marks the items "paused -- open the app to continue", so no
> progress is lost.
>
> On Android 14 and later the app prefers a user-initiated data transfer job
> (`setUserInitiated(true)`) for the same work, and uses this service as the
> fallback for older devices and when the job is refused.

### Demo video

Needs a device. The shot list:

1. A server's share browsed, several large files selected.
2. The user tapping download, and the progress notification appearing.
3. Leaving the app -- to the launcher, then to another app -- with the
   notification still ticking. This is the point of the service.
4. Returning to the app to show progress has continued.
5. The queue finishing and the notification disappearing.

---

## 3. Data safety and permissions

Not a foreground-service declaration, but the same session's work.

- **No analytics, no crash reporting, no network calls to anything but the
  user's own server.** Section 5 forbids them and there is no SDK for any of
  them in `pubspec.yaml`. The data-safety form should say no data is
  collected or shared.
- **Credentials** are stored in the Android Keystore via
  `flutter_secure_storage` and never leave the device. They are not in logs,
  preferences, URLs or intents, and a test asserts it.
- **`RUN_USER_INITIATED_JOBS`** is normal-level: granted at install, no
  prompt, nothing to declare.
- **`ACCESS_LOCAL_NETWORK`** (section 6.4) is declared ahead of Android 17.
  It is not requested on any current device, because `targetSdk` is 36.
- **`WRITE_EXTERNAL_STORAGE`** is capped at `maxSdkVersion="28"`, which the
  form will ask about.

## 4. Before any of this

`KNOWN_LIMITATIONS.md` lists what is still unverified. Two items on it block a
release more firmly than the declarations do:

- **The release builds are debug-signed.** There is no upload key yet.
- **Nothing has run on a physical device**, so none of the demo videos above
  can be recorded, and the behaviour they would show is written but unproven.

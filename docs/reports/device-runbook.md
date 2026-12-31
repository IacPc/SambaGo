# Device runbook (QA-1)

Date: 2026-12-30
Owner: QA
Gate device: **Realme RMX5085, Android 16 / API 36** (the device in `device-verification.md`). It is an Android 14+ phone, so it takes the user-initiated job on every start; it cannot exercise the foreground-service path. See section 11.
Server: a real SMB host on the same LAN (`accreye1.local`, share `IACOPO_SHR` in the 2026-12-08 run), plus the fixture share described in section 12.

This is the script a person follows on the phone. Each feature has the exact steps and the lines that must appear. It is modelled on `device-verification.md`, whose commands and log excerpts are the only ones marked **(seen)** below. Everything marked **(proposed)** has not been run by QA: it comes from reading the code, and the first run of it may correct this file. **(seen)** and **(proposed)** are used instead of anything stronger on purpose; this repo's history is a green suite over code that did nothing.

## 0. Before you start

### 0.1 Build: it must be a debug build

`appLog` prints through `debugPrint` inside an `assert` (`lib/core/logging.dart`, `_printInDebugMode`). **A release APK writes no app log to logcat at all.** So:

- Log-line proof needs `flutter build apk --debug` (or `flutter run -d <device>`).
- A release APK (`flutter build apk --release`) is for performance numbers and the 16 KB check only. Record numbers from the UI or a stopwatch, and say so.

Debug builds default to verbose logging. The UI isolate then applies the **Settings, Verbose logging** preference over that default, so before any run open Settings and check Verbose logging is **on**; the `fine` lines below (for example `published through MediaStore`) only appear when it is. **(proposed: seen on 2026-12-08 only with verbose on; the toggle's exact effect on the job isolate has not been isolated)**

### 0.2 Shell

```bash
export PATH="/opt/flutter/bin:$HOME/Android/Sdk/platform-tools:$PATH"
adb devices -l                              # must list the RMX5085 as "device", not "unauthorized"
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk        # (seen)
adb shell am start -n com.example.samba_go/.MainActivity          # (proposed) or tap the icon
```

Package id: `com.example.samba_go` (`android/app/build.gradle.kts`).

### 0.3 Log capture, always on before the first tap

```bash
adb logcat -c && adb logcat -v time | grep -E '/flutter' | tee run.log    # (seen)
```

Every log line below is a line of this stream. The isolate is named in the logger: `transfers.job.isolate` is the job, `transfers.service` the foreground service, everything else the UI. **A background feature whose run shows only UI-isolate lines has not been verified**, whatever the screen says.

### 0.4 Evidence outside the app

The app's own UI cannot be trusted while a bug is suspected (`HANDOFF-device-verification.md`). Use these:

```bash
# Did a download land? (seen)
adb shell content query --uri content://media/external/downloads \
  --projection _display_name:relative_path:date_added | tail -5

# Notifications: how many, and what they say. (proposed)
adb shell dumpsys notification --noredact | grep -A12 com.example.samba_go

# Is the job registered, running, and in which state? (proposed)
adb shell dumpsys jobscheduler | grep -B2 -A14 com.example.samba_go

# Is the foreground service up? (proposed)
adb shell dumpsys activity services com.example.samba_go

# Permissions actually granted (the 2026-12-08 bug 5 was granted=false). (proposed)
adb shell dumpsys package com.example.samba_go | grep -E 'POST_NOTIFICATIONS|ACCESS_LOCAL_NETWORK'
```

### 0.5 Silent-failure checklist: answer after every run that involves background work

1. A log line from **every** isolate involved (UI, service, job).
2. The notification permission was requested **and** granted (`dumpsys package`, not the screen).
3. The Pigeon channel is registered on the engine that calls it (no `channel-error` anywhere in the log).
4. A typed placement is in use, not a string (`transfers running via job` or `via service`, and the list shows live progress, not "Queued").
5. The item reached a terminal state **in the database**, not only on screen. The observable proxies are the line `transfers.queue: completed <id>` and, after a kill and relaunch, the same row still showing Completed. (A direct database read needs a debug build and `run-as`; **proposed**: `adb shell run-as com.example.samba_go ls databases`.)

### 0.6 Logging gaps that limit what a runbook can prove

From reading `lib/`: the following **emit no log line at any level on success**, so checklist item 1 cannot be answered for them from logcat, and the proof for each is outside the app. Listed so nobody waits for a line that cannot come.

| Feature | What proves it instead |
|---|---|
| mDNS discovery (only failures log, `discovery`) | The suggestion appears on screen; `adb shell dumpsys wifi` is not needed. Record the service name seen |
| External player handoff (`playback.launcher` logs only failures) | The proxy's own `request #N GET` line (verbose) and the player's picture |
| Thumbnails (only failures and eviction at `fine`) | Visible tiles; the `thumbnails.store: evicted N thumbnails` line on eviction only |
| Image viewer / open-anything cache (`cached a file for opening`, fine) | The `playback.cache` and `playback.open` fine lines, and the opened app |
| Settings changes (`settings` logs only rejected values) | The behaviour the setting changes |

## 1. Servers (SRV-01..04, SRV-08)

Steps:
1. Home, add server: host `accreye1.local` (or the NAS), port 445, user, password, share.
2. Save. Force-stop the app (`adb shell am force-stop com.example.samba_go`), relaunch. The server is listed.
3. Open it. Browsing works without re-typing the password.
4. Edit it (change the display name), then delete it.

Proof:
- `servers.repository: saved server <id> (<n> char host)` on save, and `deleted server <id>` on delete. **(proposed, from code)**
- No password, host or username in the stream: `grep -i -E '<password>|<hostname>' run.log` must print nothing. This is SRV-08 in the log; do it with the real password.
- On delete, the stored password goes too. Re-add the same server id is not possible, so the proof is `core.credentials` showing no `could not remove a secure entry` warning. **(proposed)**

Error messages (SRV-02): run four times and record the exact text of each: wrong password, wrong share name, an unreachable host (`192.0.2.1`), guest refused (Windows 11 24H2 Pro, or the fixture's `private` share with no credentials). Expected: four different, actionable messages. A line `smb.dart_smb2: unexpected SMB error` instead means a case fell through to `UnknownFailure`. That is a defect.

## 2. Browsing and listing (BRW-01..04, NF-01)

Steps (fixture share, section 12; the standard seeded matrix does not reach the phone unless the PC's address is used):
1. Open the share, a folder of about 1,000 entries, then `e5/wide` (10,000 entries).
2. Time the first paint of each listing with the screen recording at 60 fps (`adb shell screenrecord /sdcard/list.mp4`, then frame-count) or a stopwatch. Record the numbers; the target is **under 1 s for 1,000 on LAN**.
3. Sort by each key, both directions; filter; toggle hidden files; switch list and grid.
4. Open and download a file with `#`, `%`, `+`, a space and an accent in its name (present in the seeded `unicode` folder on the standard matrix).

Proof:
- `smb.dart_smb2: connecting to <host> ...` once per session. **(proposed)**
- No `unexpected SMB error` in the stream.
- The listing numbers go in the report with the device, Wi-Fi band and server. `test/integration/m1_bench_test.dart` is loopback and is not evidence.

## 3. Download through the job (TRF-01, TRF-15) (seen)

Steps:
1. Enable verbose logging. Start log capture. Confirm the notification permission is granted (`dumpsys package`).
2. Download a 20 MB file from the share. Accept the notification prompt if it appears.
3. Watch the notification: **one**, with a progress bar. After the file lands the notification goes away.

Proof, in this order (2026-12-08 values in brackets):

```
transfers.host.job: transfer job scheduled
transfers.coordinator: transfers running via job
transfers.job.isolate: transfer job isolate started
transfers.sessions: opened a transfer session for <id>/<share>          (fine)
transfers.destination.mediastore: published through MediaStore          (fine)
transfers.queue: completed <short id>
transfers.job.isolate: queue is empty; ending the job                   [10.014 s after the last item]
```

Also: the `content query` above shows the file; its size equals the source; `sha256sum` of the pulled file (`adb pull`) equals the source's. And `dumpsys notification` shows exactly one notification for the package while it runs.

Fail signals: `Binding has not yet been initialized`; `channel-error`; `already registered with this FlutterEngine`; the row stuck on "Queued"; no job-isolate line at all.

## 4. Kill and resume (TRF-02, TRF-14)

Steps:
1. Start a download of a file of at least 1 GiB (the 4 GiB fixture is ideal).
2. At about 30 percent: `adb shell am force-stop com.example.samba_go`. This is a kill; note that a force-stop also cancels pending jobs, which is harsher than the OS killing the process. For the second variant use `adb shell am kill com.example.samba_go` (only a cached process) and, separately, swipe the app from Recents.
3. Relaunch.

Proof:
- `transfers.queue: recovered <n> interrupted transfer(s)` on relaunch. **(proposed, from code)**
- The row resumes. `transfers.download: restarting <id>: <reason>` means it restarted from zero, not resumed. If the file did not change on the server, that line is a defect.
- Final `sha256sum` of the pulled file equals `manifest.big.sha256` (section 12). Because the fixture names its own block offsets in every 4 KiB, a wrong resume offset changes the hash.

Not yet verified anywhere (`device-verification.md`): a reschedule after `onStopJob`. To provoke it: `adb shell cmd jobscheduler timeout com.example.samba_go` (**proposed**) while a transfer runs, and look for `transfers.job.isolate: the job is being stopped; checkpointing the queue`, then a later `transfer job scheduled` with the item continuing.

## 5. Swipe away mid-transfer (TRF-03)

Steps: start the large download; press Recents and swipe the app away; wait one minute with the screen off.

Proof:
- Job-isolate lines continue after the swipe (the UI isolate dies; `transfers.job.isolate` must keep logging). No `transfers.job.isolate` line after the swipe means the transfer stopped.
- `dumpsys jobscheduler` shows the job as running; `dumpsys notification` shows one notification whose progress advances between two samples a minute apart.
- Reopen: the list shows the live position, not "Queued".

## 6. Network loss and handover (TRF-04, TRF-05)

Steps: during a large download, enable airplane mode for 60 s, then disable it. Repeat with Wi-Fi off then on (mobile data), and Wi-Fi back on.

Proof: `transfers.queue: network lost; parking transfers`, then `network back; resuming transfers`. The item shows waiting-for-network while parked and resumes at its offset, final hash matching. A notification that keeps claiming progress while parked is a defect.

## 7. Upload and conflicts (TRF-08, TRF-09)

Steps: upload a file from the picker; upload the same name again and choose each of replace, keep both, skip, then "apply to all" across three files; from another app use Share, SambaGo; kill the app while the conflict dialog is up and relaunch.

Proof: `transfers.upload.start: queued <n> upload(s)`; `transfers.upload: skipped <id>: destination exists` for skip; keep-both leaves `name (1).ext` on the share (check from the PC with `smbclient` or the fixture directory); the dialog is asked again or the answer remembered, per ADR. For share-sheet: a `transfers.shared` warning (`could not stage a shared file`) is a failure. **(proposed)**

## 8. Streaming to an external player (MED-01, MED-02, MED-04, MED-05)

Steps, once per player (VLC, MX Player, mpv-android, system default): open an MP4 whose `moov` atom is at the end (`moov-at-end.mp4` in the seeded `media` folder, copied to the NAS) and the MKV with sidecar subtitles. Check first frame, seek, subtitles, quit mid-file, reopen.

Proof:
- `streaming.server: listening on 127.0.0.1:<port>` once. **(proposed, from code)**
- Per request (verbose): `request #N GET id=...` with a range; many short ranges when seeking.
- Scrub for two minutes: no `giving up after N attempts`, no `stream ended at`, no restart from byte 0 in the request ranges.
- Resume: after exiting mid-file and reopening the app offers to resume.
- 20-minute playback with the screen off (MED-04): the stream continues; `streaming.server: idle for N min, stopping` must not appear while playing; the notification's stop button stops it.

Security (MED-05), on the phone while a file plays:
```bash
adb shell ss -ltn            # (proposed) the proxy's port must show 127.0.0.1:<port>, never 0.0.0.0 or [::]
adb shell cat /proc/net/tcp  # (proposed) fallback if `ss` is absent; the local address column is little-endian hex, 0100007F = 127.0.0.1
```
Token: from `adb shell`, `curl` is usually absent; use `nc` or a one-line request against `127.0.0.1:<port>` with a wrong token and expect `request #N rejected: bad token` and HTTP 404. The token is deliberately not printed in the log; to see the port use the line above. **(proposed)**

## 9. In-app player, images, open-anything (MED-03, MED-06, MED-07)

- In-app player: a 4K HEVC MP4 and an MKV with AC-3/DTS. Proof: picture and sound; on failure the app says so and `playback.backend.media_kit: the in-app player failed` appears. Record the codec, not just pass/fail.
- Image viewer: swipe through a folder, pinch-zoom, an EXIF-rotated photo (`exif_photo.jpg` in the seeded `public`), and a HEIC if one is available (**unverified in the repo**).
- Open any other file: a PDF and a `.zip`. `playback.open: cached a file for opening` (fine), then the matching app opens. Set the cache cap to the minimum, open files past it, expect `playback.cache: evicted N cached files`.

## 10. Discovery, local network permission, settings (SRV-05, SET-01..03)

- mDNS: open Add server, wait up to 10 s. A suggestion appears; tapping it fills the form and connects to nothing (confirm no `connecting to` line before Save). With the NAS's mDNS blocked, manual entry still works. No log line proves a success (section 0.6); record the service name displayed.
- Android 17 `ACCESS_LOCAL_NETWORK` flow: not testable on the gate device (API 36).
- Each of the eleven settings: change it, then observe the behaviour it names (cache cap, hidden files, concurrency, default open action, thumbnails policy, signing, encryption, verbose logging...). The concurrency check is the one that matters for background: set it to 1, queue three downloads, and confirm from the job-isolate log that only one runs at a time.
- Diagnostics export: `settings.diagnostics: wrote a diagnostics export of N records`. Pull the file and `grep` it for the host, user, password, a path segment and a token; all must be absent. Note the known gap: background-isolate records are not in the export.

## 11. What this runbook cannot cover on the gate device

- **The foreground-service path.** The RMX5085 takes the job every time. To exercise `transfers.service` you need a device on Android 13 or older, or a build where the job is refused; the log must then read `using foreground-service instead of a job (<reason>)` and `transfer foreground service started`. Not testable today.
- **The 6 h / 24 h exemption.** Schedule a 20 GB download overnight on the gate phone; proof is the job still running with one notification after 7 h (`dumpsys jobscheduler`) and a matching hash at the end. **Never yet verified.**
- Android 17, 16 KB page-size runtime, iOS, TalkBack (a screen reader must be turned on; QA has no script beyond "every control reachable by swipe and announced").

## 12. The large fixture share (E5)

Generated, never committed. Script: `test_server/seed_large_fixture.py`. Output root: `test_server/data` (gitignored), layout under the `private` share:

| Path | Content |
|---|---|
| `private/e5/tree/gNN/dNNN/fNNNN.bin` | 10,000 files in 500 folders (20 each; ten group folders `g00..g09` above them; 510 folders in all), 512 B to 16 KiB, content a function of the index |
| `private/e5/big/e5-4GiB.bin` | 4 GiB + 12,345 bytes (4,294,979,641 B), **real content**: every 4 KiB block starts with its own little-endian block number, so a wrong resume offset or a lost chunk changes the SHA-256. The standard dataset's 5 GiB file is sparse and cannot detect that |
| `private/e5/wide/entry-NNNNN.txt` | one folder, 10,000 entries |
| `e5-manifest.json` (one level above the share, so it is not listed) | counts, tree digest, big-file SHA-256 |

```bash
df -h test_server/data                                  # needs about 4.2 GiB free
python3 -I test_server/seed_large_fixture.py --dry-run
python3 -I test_server/seed_large_fixture.py            # about 15 to 60 s plus disk speed
python3 -I test_server/seed_large_fixture.py --verify   # re-hash and compare
```

Smoke test with a tiny shape (this was run by QA on 2026-12-30 in a scratch directory; the full 4 GiB was **not** generated):

```bash
python3 -I test_server/seed_large_fixture.py --root /tmp/e5 --files 200 --dirs 10 --wide 50 --big-bytes 8388608
```

Compare a downloaded tree with the manifest on the PC after `adb pull`:

```bash
python3 -I test_server/seed_large_fixture.py --check-tree <pulled>/tree
sha256sum <pulled>/e5-4GiB.bin        # against manifest.big.sha256
```

The containers bind-mount `./data`, so the files appear on a running matrix without a restart. If the NAS rather than the container is the target, copy `e5/` to the NAS share and keep `e5-manifest.json`. The phone reaches the PC's matrix at the PC's LAN address on port 1445, not `127.0.0.1` and not `10.0.2.2` (that is the emulator).

Caution: adding `e5/` to `private` changes what a listing of the `private` share root shows (one more folder). By grep, the only integration test that lists a share root lists `public` (`smb_server_test.dart:113`); `private` is used for writes under scratch folders. A later test may list it; the `--share` option puts the fixture elsewhere.

## 13. Results go here

For each tier-D run write `docs/reports/device-<feature>.md` with: device, Android version, build (git hash and `app-debug.apk` sha256), server, the log lines above that appeared **with timestamps**, the `dumpsys` excerpts, the checklist answers (section 0.5), and an explicit list of what remains unverified. A step that was skipped is "not run".

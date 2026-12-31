# SambaGo QA test plan

**Owner:** QA
**Date:** 2026-12-30
**Targets:** this Linux PC (Fedora, Flutter desktop build) and one Android phone (gate device: Realme RMX5085, Android 16 / API 36, the device used in `docs/reports/device-verification.md`).
**Out of scope:** iOS. No iOS code has been compiled (`KNOWN_LIMITATIONS.md`), so nothing can be tested there.
**Inputs:** the product review, the feasibility study and the architecture plan in this folder, the README manual-QA checklist, and the existing suite under `test/`.

I wrote this from the repository and the plan documents. **Nothing in it has been run**: `flutter` and `adb` are not on `PATH` in the shell I used. Every command below is taken from the README or the repo scripts and is unverified until QA-1 runs it.

## 1. Strategy in one paragraph

The repo's history says unit tests are not enough: the transfer job moved no bytes through five milestones while the suite was green, and every integration test silently skipped for three. So the plan has four tiers, and **a feature with a background component is not accepted without tier D**.

| Tier | What | Where it runs | Gate |
|---|---|---|---|
| **U** | Unit and widget tests, fake SMB repository | Linux PC, no server | Every commit |
| **I** | Integration tests against the Samba container matrix | Linux PC + `test_server/up.sh` | Every PR; must fail, not skip, when the server is absent |
| **L** | Manual and scripted runs of the Linux desktop build | Linux PC, against the container and a real SMB host if available | Every wave |
| **D** | On-device runs on the Android phone against a real NAS or Windows host | Phone | Every wave, and every background feature |

## 2. Environments

| ID | Environment | Setup | Notes |
|---|---|---|---|
| E1 | Linux PC, Flutter desktop | Flutter 3.50+ on `PATH` (not currently), `flutter run -d linux` | Needs a Secret Service for saved passwords (ADR 0025): test with and without one |
| E2 | Samba matrix in rootless podman | `./test_server/up.sh` | Ports 1445 (public, private, encrypted) and 1446 (signing mandatory). Seeded by `seed_dataset.py` |
| E3 | Android phone, USB debugging | `flutter run -d <device>`, release APK for performance | Wi-Fi on the same LAN as the server |
| E4 | Real SMB host | A NAS or Windows 11 24H2 Pro box (signing required, guest blocked) | The only place signing and guest-refusal behave as users meet them |
| E5 | Large fixture share | 10,000 files in 500 folders, one 4 GB file, one folder with 10,000 entries (QA-1 in the architecture plan) | Needed for performance and resume tests |

Fixtures E2 and E5 must exist before any test below is called passed. The seeded dataset deliberately includes names with `#`, `%` and `+`.

## 3. Platform applicability

Not every feature exists on both targets. A test marked "n/a" is not a gap.

| Feature | Linux PC | Android phone |
|---|---|---|
| Server CRUD, secure credentials | Yes (needs Secret Service; otherwise passwords are intentionally not saved) | Yes (Keystore) |
| Browse, sort, filter, grid, multi-select | Yes | Yes |
| File operations (create, rename, delete) | Yes | Yes |
| Transfers, resume | Yes (foreground only) | Yes (foreground service and user-initiated job) |
| Publishing to Downloads | Directory only | MediaStore and SAF folder |
| Share-sheet upload | n/a | Yes |
| External player handoff | n/a | Yes (VLC, MX Player, mpv-android, system) |
| In-app player (libmpv) | **Unverified**: confirm in L-tier | Yes |
| Image viewer, thumbnails, open-anything cache | Yes | Yes |
| mDNS discovery | Yes (needs avahi/multicast) | Yes (multicast lock, Android 17 local-network flow) |
| Notifications, background survival | n/a | Yes |
| TalkBack | n/a | Yes |
| Light/dark, en/it | Yes | Yes |
| Dynamic colour (once N4 lands) | n/a | Yes |

## 4. Entry and exit criteria

**Entry (per build under test):** `flutter analyze` clean; `flutter test --exclude-tags integration` green; code generation up to date (`dart run build_runner build` produces no diff); E2 reachable.

**Exit (per wave):**
1. No open Sev-1 or Sev-2 defects (section 10).
2. Tier I count check passes: the number of integration tests that *ran* equals the expected number, not merely "none failed". Today's baseline is 61 per ADR 0025; QA-2 owns the threshold.
3. Every tier-D case for the wave has a recorded result in `docs/reports/device-<feature>.md` with device, Android version, server and the log lines that prove it, plus an explicit list of what remains unverified.
4. The Linux L-tier cases pass, or each failure is a logged, accepted limitation.
5. `tool/check_16kb_alignment.sh` passes on a release APK.

## 5. Automated checks (U and I)

Run in this order on E1:

```bash
flutter analyze
flutter test --exclude-tags integration          # tier U
./test_server/up.sh
flutter test --tags integration                  # tier I
tool/check_16kb_alignment.sh                     # after: flutter build apk --release
```

Additional automated work QA needs from development (all are tickets in the architecture plan):

| Need | Why |
|---|---|
| Integration tests fail when the server is down, plus a "tests that ran" count (QA-2) | `matrixTest` currently *skips* when the server is absent. That is the trap in project memory |
| Migration tests for the drift schema (MIG-1) | None exist today, and Wave 1 changes the schema |
| `FakeSmbRepository` fidelity: copy refusal, symlinks, depth cap, mid-walk cancel, unexpressible names | Otherwise the fake agrees with the code and not with SMB |
| Mutation checks on each queue change (two per change) | Already the repo's practice (ADRs 0022, 0024) |

## 6. Test cases: existing functionality (regression baseline)

Each ID is run on every target the section 3 table says it applies to. Result columns are filled in the run log, not here. "Log" means the line that must appear, so a silent failure cannot pass.

### 6.1 Servers (SRV)

| ID | Case | Expected | Tier |
|---|---|---|---|
| SRV-01 | Add a server with host, port, user, password | Saved; reopens after app restart with the password intact | U, L, D |
| SRV-02 | Wrong password / wrong share / unreachable host / guest refused | Four distinct, actionable messages | I, D |
| SRV-03 | Test connection against a signing-mandatory server (1446) and the encrypted share | Pass; failing step named on a deliberately broken target | I, D |
| SRV-04 | Edit, delete, reorder | Persisted; deleting removes the stored password | U, L, D |
| SRV-05 | mDNS discovery, then manual entry when mDNS is blocked | Suggestions never auto-connect; manual always works | L, D |
| SRV-06 | **Linux: no Secret Service running** | App does not abort; passwords are not stored; user is told | L |
| SRV-07 | **Android: restore from backup** | No crash; password is requested again | D |
| SRV-08 | Credential leak: search logs and diagnostics export for the password | Absent (`credential_leak_test.dart`, then manually on the exported file) | U, L, D |

### 6.2 Browsing (BRW)

| ID | Case | Expected | Tier |
|---|---|---|---|
| BRW-01 | Servers → shares → folders; hidden `$` shares toggle; typed share name when enumeration is denied | As specified | I, L, D |
| BRW-02 | Sort by name, date, size, type, both directions; filter; hidden files; list and grid | Folders first; filter is live | U, L, D |
| BRW-03 | 1,000 and 10,000-entry folder | Under 1 s for 1,000 on LAN (spec 10.6); scrolling smooth; **record the real numbers** | D (L for desktop) |
| BRW-04 | Names with `#`, `%`, `+`, Unicode, spaces | Open, download, rename correctly | I, L, D |
| BRW-05 | Back navigation keeps scroll position; Android predictive back | Preserved | D |
| BRW-06 | Pull to refresh after changes made from another machine | Listing updates | L, D |
| BRW-07 | Multi-select, select-all, create folder, rename, delete with confirmation | Share changes; deleting a non-empty folder explains itself | I, L, D |
| BRW-08 | Image thumbnails: EXIF head, off on metered, cancelled on scroll, replaced when the file changes | As ADR/M5 | I, D |

### 6.3 Transfers (TRF)

| ID | Case | Expected | Tier |
|---|---|---|---|
| TRF-01 | Download a 20 MB file | Lands in Downloads (Android) or the chosen folder (Linux); size and checksum match | I, L, D |
| TRF-02 | **Kill the app mid-download, relaunch** | Resumes from the byte offset; final checksum matches | I, L, D |
| TRF-03 | **Android: swipe the app away mid-transfer** | Service/job continues; notification stays accurate; exactly one notification | D |
| TRF-04 | Airplane mode mid-transfer, then restore | Item shows waiting-for-network; resumes automatically | D (L: unplug network) |
| TRF-05 | Wi-Fi to mobile data and back | Same | D |
| TRF-06 | Remote file changes between pause and resume | Restarts from zero, not corrupt | I |
| TRF-07 | 4 GB round trip (download, upload, compare hashes) | Byte-identical; 64-bit offsets | I, D |
| TRF-08 | Upload with a name collision | Dialog: replace, keep both, skip; "apply to all"; answer survives a kill | I, D |
| TRF-09 | Upload from the Android share sheet and from a `content://` URI | Arrives in the queue and on the share | D |
| TRF-10 | Pause, resume, cancel, retry, clear finished; concurrency setting 1 to N | Honoured; setting read by the background engine | U, D |
| TRF-11 | Low storage | Clear failure; no `.part` file left behind | D |
| TRF-12 | Rotation and theme change during transfer | Progress unaffected | D |
| TRF-13 | Transfer longer than 6 h on Android 14+ (job quota exemption) | Not cut off; one notification. **Never yet verified**: schedule overnight | D |
| TRF-14 | Reschedule after the job is stopped by the system | Resumes | D |
| TRF-15 | Silent-failure checklist (section 8) after every D run | All five answers "yes" | D |

### 6.4 Media (MED)

| ID | Case | Expected | Tier |
|---|---|---|---|
| MED-01 | Open an MP4 in VLC, MX Player, mpv-android, the system default | First frame, seek, sidecar subtitles, position reported back on exit and offered next time. **Never run on a device** | D |
| MED-02 | Scrub for two minutes | No stall, no restart from zero; reads cancelled promptly | D |
| MED-03 | 4K HEVC and MKV with AC-3/DTS in the in-app player | Plays; or says plainly it cannot | D (L if applicable) |
| MED-04 | 20-minute playback with screen off | Proxy not killed; stop button on the notification stops it | D |
| MED-05 | Proxy security: request without token, wrong token, from another app | 404; bound to 127.0.0.1 only (`ss -ltnp` on Linux; `adb shell` on the phone) | U, L, D |
| MED-06 | Image viewer: swipe through folder, pinch-zoom, EXIF orientation, HEIC | HEIC is **unverified** in the repo; record the result | L, D |
| MED-07 | Open any other file type; cache cap; Clear cache | Opens in the matching app; cache respects the 500 MB cap | L, D |

### 6.5 Settings, theme, i18n, accessibility (SET)

| ID | Case | Expected | Tier |
|---|---|---|---|
| SET-01 | Each of the eleven settings changes behaviour | Not just stored | U, L, D |
| SET-02 | Diagnostics export | Redacted host, user, path, token. Note: background-isolate logs are **not** in the export (known gap) | L, D |
| SET-03 | Language en/it, light/dark, locale dates and sizes | No clipped or untranslated string | L, D |
| SET-04 | **TalkBack walk-through** of every screen; text scale 200 %; 48 dp targets | No dead ends. **Never done** | D |
| SET-05 | Keyboard-only navigation on Linux (Tab, Enter, Esc) | Every control reachable | L |

## 7. Test cases: planned Wave 1 and 2 functionality

Cases are drafted from the architecture plan and must be revised when tickets land. IDs match the feature codes.

| ID | Case | Expected | Tier |
|---|---|---|---|
| F1-01 | Download a folder with 10,000 files in 500 subfolders | Tree recreated; counts and hashes match; one aggregate progress | I, L, D |
| F1-02 | **Kill the app and swipe it away midway** (through the job and the service) | Resumes; no duplicate or missing file | D |
| F1-03 | Hostile listing: path traversal names (`..`), looping or very deep tree, huge folder | Nothing written outside the chosen folder; bounded | I |
| F1-04 | Folder upload, including empty folders | Mirrored on the share | I, D |
| F1-05 | Cancel a folder operation | All children stop; temp files removed | I, D |
| F2-01 | Same-share copy of a 2 GB file | Server-side: phone network traffic near zero (check `adb shell dumpsys netstats` or interface counters) | I, D |
| F2-02 | Copy on a server that refuses copychunk | Falls back through the phone; correct bytes | I |
| F2-03 | Move within a share; move across shares | Within: rename; across: copy then delete, delete only on success | I, D |
| F3-01 | Recursive search with a cap and a cancel button | Cancel responsive; cap message shown; UI never janks | U, D |
| F4-01 | Invert, range and drag selection | As designed | U, L, D |
| N1/N2-01 | Favourites and recents survive restart and a schema migration | Present after upgrade from the previous build | U, D |
| N4-01 | Dynamic colour follows the wallpaper; status colours do not move | As ADR 0029 | D |
| T1-01 | Wi-Fi-only policy | Items park on cellular; resume on Wi-Fi; policy reaches the background engine | D |
| M1-01 | Autoplay next file; resume mid-series | Next starts; position remembered | D |
| M2-01 | Audio and subtitle track pick, speed, background audio with screen off | Works; media notification controls | D |
| MIG-01 | Upgrade install over the previous release with data | Servers, passwords, queue and resume positions intact | D |

## 8. Silent-failure checklist (run in every D case that involves background work)

1. Is there a log line from **every** isolate involved (UI, service, job)?
2. Was the notification permission requested and granted?
3. Is the Pigeon channel registered on the engine that calls it?
4. Is a typed placement used, not a string?
5. Did the item reach a terminal state **in the database**, not only on screen?

## 9. Non-functional tests

| ID | Area | Case | Pass criterion |
|---|---|---|---|
| NF-01 | Performance | 1,000 and 10,000 folder listing on the phone over Wi-Fi (`test/integration/m1_bench_test.dart` is loopback and is not evidence) | Record numbers; 1,000 under 1 s |
| NF-02 | Performance | Streaming throughput, loopback proxy vs direct read on the phone | Record both, same session |
| NF-03 | Memory | Seek storm and a 10,000-file operation; watch RSS | No growth with file size or seek count |
| NF-04 | Battery | 1 h transfer, 1 h streaming on the phone | Wake and Wi-Fi locks released when idle |
| NF-05 | Security | Credentials in logcat, in the Intent extras, in the exported diagnostics, in an Android backup | None |
| NF-06 | Security | Cleartext HTTP only to 127.0.0.1 | Confirmed by manifest test and a packet capture |
| NF-07 | Resilience | Server restart mid-listing, mid-transfer, mid-stream | Reconnect or clear error, never a hang |
| NF-08 | Compatibility | Windows 11 24H2 Pro, Synology, QNAP, TrueNAS, Samba, macOS (README matrix) | Fill the matrix; record unavailable ones as "not run" |
| NF-09 | Packaging | `tool/check_16kb_alignment.sh` on the release APK; install on the phone | Passes |

## 10. Defects

| Severity | Definition | Example |
|---|---|---|
| Sev-1 | Data loss or corruption, credential exposure, crash on launch, background feature that does nothing | A transfer that moves no bytes; a password in a log |
| Sev-2 | A core flow fails or fails silently | Resume restarts from zero; notification duplicates |
| Sev-3 | A flow works with a workaround, or a UI defect | Clipped label; sort ignored in grid |
| Sev-4 | Cosmetic | Spacing |

Every defect report carries: build, target (E1 or E3), server (E2, E4), steps, the log lines, and whether the silent-failure checklist was answered.

## 11. Schedule and sequencing

1. **Wave 0 (before any feature):** install Flutter and `adb` on the PC; run section 5 end to end and record the baseline; build E5; run SRV, BRW, TRF and MED on both targets as the **G0 baseline**. Expect new findings: several README rows have never been ticked.
2. **Wave 1:** F1 and F2 cases as each ticket merges, then the full regression (section 6) before wave sign-off.
3. **Wave 2:** Media, search, discovery and policy cases, then regression.
4. **Each release candidate:** full section 6, section 9, and a TalkBack pass.

## 12. Reporting

Each run produces a row in `docs/reports/qa-run-<date>.md` (build hash, target, environment, case IDs with pass/fail/not-run, defects), plus a `device-<feature>.md` gate report for tier D. A case that was not run is recorded as "not run", never as passed.

## 13. Open items for QA

1. Flutter and `adb` are not installed on this PC's shell `PATH`. Install them (or give the path) before section 5 can run.
2. Does the in-app player work on Linux? The README does not say. L-tier will establish it.
3. A real SMB host (E4) is needed for signing, guest-refusal and the 6 h job test. The phone has been used with `accreye1.local`; confirm it is still available.
4. Confirm whether Wave 1 targets both platforms or Android first (the plan says Android first).

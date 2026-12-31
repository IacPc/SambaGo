# SambaGo: product review and enhancement proposal

**From:** Product Engineering
**To:** Lead Engineering
**Date:** 2026-12-30
**Status:** corrected 2026-12-30 after the lead-engineering review (see `docs/plans/`).
**Ask:** a feasibility study and an architecture document for the items in section 4, for the development team.

## 1. Summary

SambaGo's foundation is strong. The SMB layer, the persistent transfer queue, the loopback streaming proxy and the credential handling are better engineered than most of the field. The user-facing surface is what lags: it covers browse, download one file, upload, and open. Mature competitors (Solid Explorer, CX File Explorer, X-plore, Material Files, Owlfiles, Documents by Readdle, Infuse and VLC) cover a wider daily workflow.

Four gaps matter most:

1. **A folder cannot be downloaded.** The action shows a "not supported" snackbar (`download_entry_action.dart:27`).
2. **Nothing can be copied or moved on the share.** Only create, rename and delete exist.
3. **Files on the NAS are invisible to other apps.** There is no system file-provider integration.
4. **Media playback stops at "open the file".** There is no continue-watching list, no next episode and no track control.

This review is from code and docs only. Competitor capabilities come from general knowledge and were **not re-verified in this session**. Marketing claims need checking before they go into any external document.

## 2. What SambaGo offers today

| Area | Current capability |
|---|---|
| Servers | Save, edit and reorder. SMB 2/3 only, signing on by default, optional encryption. mDNS discovery (suggests, never connects). "Test connection" names the failing step. |
| Browse | Shares → folders. Sort by name, date, size or type. Filter by name in the current folder. List and grid views. Breadcrumbs. Multi-select. Create, rename, delete, properties. EXIF thumbnails for images. |
| Transfers | One persistent queue with pause, retry and clear finished. Downloads resume. Uploads do not (ADR 0014). Conflict dialog (replace, keep both, skip) with "apply to all". Receives files from the share sheet. Android foreground service plus the 14+ user-initiated data transfer job. |
| Media | Loopback range proxy to VLC, MX Player or the system player. Sidecar subtitles. Resume position. In-app libmpv player. Image viewer that swipes through the folder. LRU cache for "open anything". |
| Platform | Material 3, light/dark, English and Italian, accessibility audited by tests. Linux desktop build exists. |
| Privacy | Keystore credentials, redacted diagnostics, no analytics. |

## 3. Gap analysis against the current state of the art

Items marked non-goal in the build spec (folder sync T3, casting M4, iOS Files provider P1) need a spec amendment (ADR 0039) before engineering. Priority is user value against how often the need comes up. Effort is a product-side guess for you to replace: S is under 1 week, M is 1 to 3 weeks, L is over 3 weeks.

### 3.1 File management

| # | Gap | Evidence in the app | Why it matters | Effort |
|---|---|---|---|---|
| F1 | **Folder download and folder upload (recursive)** | Download shows an "unsupported" snackbar. `KNOWN_LIMITATIONS.md` defers it past M3 (the README said nothing either way until DOC-1 added a line), and M3 did not deliver it. `smb_repository.dart` has `recursive` only on `mkdir` and `delete`: the interface has no directory walk, though `dart_smb2` 0.5.2 does (`streamDirectory(recursive)`). | This is the most common NAS task: "take this album/season/project with me". | M |
| F2 | **Copy and move within and across shares** | The `_EntryAction` menu has open, download, rename, delete and properties only. | Basic file-manager parity. `dart_smb2` 0.5.2 has `copy`/`copyTree` (server-side copychunk, with a fallback through the phone) and `rename`, all per share. Same-share copy need not cross the phone; cross-share copy does. | M–L |
| F3 | **Search** | The filter is name-only, current folder only. | Users expect recursive search with type and date filters. SMB has no server index, so it is a client-side walk. It needs a cost cap and a cancel button. | M |
| F4 | **Select all / invert, range select, drag-select** | Select mode and select-all exist (`browser_screen.dart:178`). Invert, range and drag-select do not. | Cheap fix for large folders. | S |
| F5 | **Upload resume, and optional integrity check** | Uploads restart from zero (ADR 0014). Downloads verify size only. | A multi-GB upload over Wi-Fi is exactly where users lose hours. | M |

### 3.2 Navigation and discoverability

| # | Gap | Why it matters | Effort |
|---|---|---|---|
| N1 | **Favourites / pinned folders** (including on the home screen) | Deep paths are tedious. `defaultShare` is the only shortcut today. | S–M |
| N2 | **Recents and "continue watching"** | Resume positions are stored per file but there is no screen that surfaces them. | S–M |
| N3 | **Adaptive layout (two-pane on tablets, foldables and desktop)** | The spec lists it as a MAY. It is not built, and the Linux build exists. | M |
| N4 | **Dynamic colour** | A known, documented gap against spec section 8 (`KNOWN_LIMITATIONS.md`). It must be fixed or struck from the spec. | S |
| N5 | **Wider discovery** (NetBIOS/WS-Discovery fallback, subnet scan on request, QR or link import and export of server profiles) | mDNS misses most Windows hosts. Note that mDNS itself has never run on a real network, so this premise is untested. Discovery is where first-run users give up. | M |

### 3.3 Media

| # | Gap | Why it matters | Effort |
|---|---|---|---|
| M1 | **Playlist and autoplay next file in folder** | Series and albums are the main use case of a media-streaming SMB client. The image viewer already swipes through the folder, but the player has no equivalent. | M |
| M2 | **In-app player controls** (audio and subtitle track pickers, playback speed, gestures, PiP, background audio with a media notification, subtitle styling) | The in-app player is the fallback and the iOS default. Right now it has a slider and a subtitle label. | M–L |
| M3 | **Video thumbnails** | Deferred in the spec ("MAY come later"). Folders of video are unreadable without them. | M |
| M4 | **Cast / external display handoff** | Common in the media-client category. Effort is unclear because of the loopback token model, so this is a spike. | Spike |

### 3.4 Transfers

| # | Gap | Why it matters | Effort |
|---|---|---|---|
| T1 | **Policies: Wi-Fi only, charging only, schedule, bandwidth cap, per-item priority and reorder** | The queue is persistent but has no user policy. Metered-data users have no control. | M |
| T2 | **Offline files ("make available offline")** with a freshness check | A frequent request in this category. It builds directly on the queue and the cache. | M |
| T3 | **Folder sync and camera upload (one-way first)** | This is the feature that turns a client into a daily-use app. It is also the riskiest in scope (conflicts, deletes, battery). It needs a product decision before engineering effort. | L |
| T4 | **Transfer details and history**, including per-item errors and the log of background work | Background isolates do not reach the diagnostics export, and the UI polls every 750 ms (both in `KNOWN_LIMITATIONS.md`). | M |

### 3.5 Platform integration

| # | Gap | Why it matters | Effort |
|---|---|---|---|
| P1 | **Android `DocumentsProvider`, and the iOS Files-app provider** | Exposes saved servers inside every other app's file picker and in Files. It is probably the highest-leverage integration, and it replaces much of the bespoke "open with" plumbing. It also raises the hardest architecture questions: credentials, sessions and streaming from a provider process. | L |
| P2 | **Quick Settings tile, launcher shortcuts and a home-screen widget** (recent servers, transfer progress) | Cheap entry points. | S–M |
| P3 | **Wake-on-LAN** per server | NAS owners ask for this constantly. It needs a MAC-address field on the server profile (schema change), so it is larger than S. | S–M |
| P4 | **App lock (biometric) for the whole app or per server** | Credentials are protected by the Keystore, but anyone holding an unlocked phone can open the NAS. | S–M |
| P5 | **Share out** (links, open in another app, "send to") | Partly present via `share_plus`. It needs an audit. | S |

### 3.6 Quality and trust (gates, not features)

These are not enhancements, but they limit what can safely ship.

- Some `KNOWN_LIMITATIONS.md` entries are stale: the 2026-12-08 device session did verify the transfer job and MediaStore publishing. The repo also has no migration tests yet.
- The external-player handoff, the streaming keep-alive service and the share sheet have **never run on a device**. Every line of Swift is uncompiled. No screen reader has read the app aloud.
- The December device session found **seven silent failures** in a path the unit suite called green. The lesson is that new background-heavy features (T2, T3, P1) need a device-verification step in their definition of done, not only unit tests.
- Performance is measured on loopback only. The 1,000-folder budget on real Wi-Fi is unmeasured.

## 4. Recommended roadmap

**Wave 1: close the obvious holes (about 19 engineer-weeks per the feasibility study; my original 6 to 8 weeks was too low).**
F1, F2 (same-server first), F4, N1, N2, N4, P3, T1 (Wi-Fi-only and concurrency policy), and the device-verification gates in section 3.6.
*Outcome: SambaGo stops losing to a basic file manager on everyday tasks.*

**Wave 2: make media a first-class feature.**
M1, M2, M3, F3 (search), N5.
*Outcome: it can replace a dedicated media client for a home NAS.*

**Wave 3: platform and automation.**
P1, T2, F5, N3, P4, then T3 as its own funded decision.
*Outcome: a differentiating, "lives in the system" product.*

## 5. Questions for the feasibility study

1. **F1/F2:** *(Answered in the feasibility study: `dart_smb2` has `copy`, `copyTree`, recursive `streamDirectory` and `rename`, per share.)* What remains is exposing them through `SmbRepository`, and the cross-share path.
2. **F3:** What is an acceptable bound for a recursive walk (entries, seconds, bytes read), and where does it run: UI isolate, worker isolate, or the transfer-job engine?
3. **P1:** Can a `DocumentsProvider` reach the SMB session manager and the credential store without waking the whole Flutter engine? Does it need its own isolate or native SMB? What happens to the security rule that credentials never leave the app?
4. **T3/T2:** Does the drift schema (`transfer_item`) generalise to sync jobs, or do we need a second model? How do we make the job-isolate progress channel push-based, instead of polling?
5. **M1/M2:** Do we keep `PlayerBackend` as the abstraction and add queue and track APIs to it, or have media_kit own the playlist?
6. **iOS:** Which items are in scope while iOS remains uncompiled? Do we gate every feature above on an iOS build existing?
7. **Licensing:** Does anything here (cast SDKs, WoL, NetBIOS libraries) alter the LGPL/libmpv compliance posture?

## 6. Proposed success measures

- Folder download completes unattended for a 10,000-file tree, and survives a process kill midway.
- Time to reach a frequently used folder, from app launch: at most 2 taps (with favourites).
- 95% of first-run users with an SMB host on the LAN reach a listing without typing an address (N5).
- Zero new silent-failure classes: every background feature has an on-device acceptance test recorded in `docs/reports/`.
- TalkBack walk-through completed on every new screen.

## 7. What I need from Lead Engineering

1. A feasibility verdict (go / go-with-changes / no-go) for each row, ideally in the same table shape.
2. An architecture document covering at minimum: the recursive-operation model (F1, F2, F3), the provider/process model (P1), and the queue generalisation (T1–T3).
3. A recommendation on wave ordering if P1's cost changes the picture.
4. ADR numbers reserved from 0030 upwards for the decisions above.

# ADR 0032: Android reads shared files itself

Date: 2026-12-31
Status: accepted

## Context

Sharing a file from the Files app failed on a device
(`docs/reports/device-qa-2026-12-31.md`, D5 and D6), for two reasons:

- Flutter's deep linking is on by default, and the Files app sets the shared
  file as the intent's data. A cold start opened it as a route.
- `receive_sharing_intent` 1.9.0 turns a file on primary storage into a raw
  path, which the app may not open, so the share was dropped. For other URIs it
  copies on the main thread, and an unreadable one crashes the app.

## Decision

Deep linking is off; the app has no deep links.

On Android, `ShareIntentReceiver` takes the files off the intent before the
plugins see it and copies them through `ContentResolver`, off the main thread.
Only `content` URIs, and none of our own providers: any app can send the
intent. The plugin stays for iOS.

Patching a vendored copy of the plugin was the alternative. It means carrying
third-party code, and iOS needs none of the change.

## Consequences

About a hundred lines of Kotlin of our own. A shared plain-text snippet (no
file) is ignored, as before. A large share takes as long as its copy before
the banner counts it.

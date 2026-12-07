# 18. `FlutterFragmentActivity`, for the Activity Result API

Date: 2026-12-07
Status: Accepted

## Context

Section 4.4.2 asks the app to read the position an external player reports when
it exits, so that reopening the same file offers to resume. VLC answers
`org.videolan.vlc.player.result` with an `extra_position` extra; MX Player
answers with `position` when it was launched with `return_result`.

Reading that means launching the player *for a result*. The modern API is
`registerForActivityResult`, which is declared on `ComponentActivity`.

`FlutterActivity` extends plain `android.app.Activity`. It does not have it.

## Decision

`MainActivity` extends `FlutterFragmentActivity`, which extends
`FragmentActivity` and hence `ComponentActivity`. The launcher is registered in
`onCreate` *before* `super.onCreate`, because `registerForActivityResult` must
happen before the Activity reaches STARTED and `configureFlutterEngine` can run
later than that.

`PlayerHandoffImpl` holds a `launcher` lambda that `MainActivity` supplies.
Only one launch is outstanding at a time: a second launch answers the previous
callback with nothing rather than dropping it, so no Dart future is left
hanging for ever.

Positions are read defensively -- `Int`, `Long`, `Double` and `Float` are all
accepted and anything else ignored -- because these are another app's extras,
documented loosely and changed without notice. A wrong type must not crash
playback.

## Consequences

- The deprecated `startActivityForResult`/`onActivityResult` pair would also
  have worked on the plain Activity. This is the API the platform is moving to,
  and the embedding ships `FlutterFragmentActivity` precisely for this.
- `FlutterFragmentActivity` pulls in AndroidX Fragment, which the app already
  had through other plugins.
- Any plugin that assumes `FlutterActivity` by cast would break. None in this
  project does; `flutter_foreground_task` and `share_plus` both work through
  `ActivityAware`.
- Most players report nothing at all, so `PlayerResult.position` is nullable and
  null is the common case. "The player said nothing" and "the player said the
  start" lead to different decisions about whether to forget a remembered
  position, so they are kept distinct rather than collapsed to zero.
- None of this has run on a device. It is recorded in `KNOWN_LIMITATIONS.md`.

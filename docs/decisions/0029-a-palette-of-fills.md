# 29. A palette of fills, and what it may not colour

Date: 2026-12-08

## Status

Accepted. Supersedes the seed colour chosen in M1, which predated the design.

## Context

`layout/Main-html` arrived as a design reference: "Samba client: icon and
colour palette". It is not a screen layout. It gives eight named colours with
Pantone matches, three window surfaces, two icon marks, and — the part that
actually constrains the app — **a role caption under each colour**: "Queued or
paused transfers", "Progress bars, active transfer", "Connected, transfer
complete", "Errors, access denied, delete".

So the question it poses is not "what should this screen look like" but "which
colour means what", and that is answerable exactly.

The theme it replaced had one seed, `#2F6B4F`, and no semantic colours at all:
every transfer state was drawn in `outline`, `primary` or `error`, so queued,
paused, waiting-for-network and cancelled were the same grey, and running and
completed were the same magenta.

## Decision

**The palette is transcribed, not sampled.** `lib/app/palette.dart` holds every
value that appears literally in `Main.dc.html`, with the design's own captions
as the doc comments.

**The status colours are fills, never ink.** Measured against the light window
`#F7F4FA`: Fogo orange 3.03:1, Mar teal 3.06:1, Folha green 2.62:1, Ouro
yellow 1.43:1. All fail WCAG AA as text. The same colours carrying the ink the
design puts on them clear it comfortably — 5.42, 5.37, 6.27, 11.47. So a
status is a filled disc with a legible glyph (`StatusBadge`), and
`StatusColor` pairs each fill with its `onFill` so no call site can take one
without the other.

**Status colours do not follow dynamic colour.** Section 8 asks for "Material
3, dynamic colour" and the design asks for fixed meanings, and those are
different requests rather than contradictory ones. The resolution: the
wallpaper keeps every accent role it generates, the design keeps the window
beneath it, and the five status colours are a `ThemeExtension` that never
varies. A wallpaper that rendered "transfer complete" and "access denied" as
two blues would remove meaning from the one place in this app where colour
*is* the meaning.

That compromise is currently theoretical. `app.dart` calls `AppTheme.light()`
and `AppTheme.dark()` with no argument, so **dynamic colour has never been
wired at all** — the `ColorScheme?` parameter predates this palette and has
no caller. The behaviour is specified and tested in `test/app/theme_test.dart`
rather than left to be rediscovered, and the gap is recorded in
`KNOWN_LIMITATIONS.md`.

**Three places the design is deliberately not followed**, each because
following it would have been unreadable:

- **The dark theme's `error` is Ouro yellow, not Alarme red.** Red is 5.40:1
  as ink on the light window and 3.11:1 on the dark one. The error role is
  mostly text, so the dark theme takes the design's warning colour at 11.73:1.
  The red survives as the `failed` *fill*, where it measures 5.88:1.
- **The app bar's ring is Mar teal even when the queue has finished.** Folha
  green is "transfer complete", but a 2.5 px ring is a non-text component held
  to 3:1 and green is 2.62:1 on the light window. It clears that easily as a
  fill, which is what the completed row uses it for.
- **Noite violet is the title bar in the light theme only.** The dark window
  `#1A0F2B` is already Noite violet taken darker — 1.18:1 against it. A violet
  bar on a violet page is a bar you cannot see; in the dark theme the design's
  ground is the page itself.

**Cancelled keeps the theme's neutral.** The palette names no colour for it,
and inventing one would give it a meaning the design does not claim. It is
also the one state that needs no attention drawn to it: the user stopped it
on purpose.

## Consequences

- **Every pair is asserted.** `contrast_test.dart` gained eight tests: each
  status fill against its own ink at 4.5:1, the two bar colours against both
  windows at the 3:1 WCAG gives a non-text component, and one test that the
  themes actually carry the extension — without which the others would be
  testing a constant rather than the app. Both thresholds were checked by
  mutation: white on Ouro yellow is caught at 1.56:1, and a green progress bar
  at 2.62:1.
- **The seed colour changed**, so every generated container tone moved with
  it. The nine pre-existing pairs in `contrast_test.dart` still clear AA; they
  were the reason to check.
- **The app icon is adopted; the small mark is not.** The launcher icon was
  left out at first as an Android resource rather than frontend, and added
  when it turned out to be the thing most obviously still wrong on the phone.
  It is now an adaptive icon — Noite violet ground, the passista at 60 % of
  the 108 dp canvas so the plume tips stay inside the 72 dp any mask
  guarantees — with the flat PNGs kept for API 24 and 25. The "Share fan"
  mark is still unused: it would need an SVG dependency the project does not
  have.
- **No `<monochrome>` layer, having tried one.** A themed icon keeps only the
  foreground's alpha, and this foreground's meaning is in its colour: the
  plumes are separated by dark strokes and tipped with cream dots, all of it
  opaque. Rendered as a silhouette the passista becomes a shrub. Omitting the
  element makes a themed launcher fall back to the colour icon, which is the
  better of the two.
- **Verified on a device, and that is how the real bug was found.** A
  screenshot and a pixel sample showed the page at `#191114` and the FAB at
  `#6F334C` — the generator's tones, not the design's. The windows had been
  applied only on the dynamic path, which never runs; the FAB takes
  `primaryContainer`, which was never overridden. After the fix the same
  samples read `#1A0F2B` and `#DA1884` exactly. Arithmetic settles contrast;
  it cannot tell you the colour never arrived. Realme RMX5085, Android 16.

# 23. Contrast measured on the theme, not only on pixels

Date: 2026-12-08

## Status

Accepted.

## Context

Section 8 asks for "sufficient contrast". Flutter ships
`textContrastGuideline`, which renders a screen, samples the actual pixels
behind each piece of text, and applies WCAG AA. It is the right tool and the
audit uses it.

It also has a blind spot, which was measured rather than assumed:

- a `ListTile` merges its title and subtitle into one semantics node;
- the guideline evaluates one node at a time;
- so a subtitle given a 1.8:1 colour **passes** on the server list, while the
  same colour on a bare `Text` **fails**.

Both were run before this was written down. Nearly every piece of text in this
app is in a list tile -- file names, sizes, dates, server addresses, transfer
states -- so the guideline alone would leave the app's most common text
unchecked while reporting that contrast was covered.

## Decision

Run both.

`accessibility_test.dart` keeps the pixel-sampling guideline on every screen,
because it catches what arithmetic cannot: a colour that looks fine in the
palette and lands on an unexpected surface.

`contrast_test.dart` computes WCAG ratios directly from the theme's colour
pairs -- the nine pairs the screens actually paint text in, in light and dark
-- which has no merged-node problem because it never builds a widget.

The WCAG luminance formula is written out rather than delegated to
`Color.computeLuminance`, which is the same formula: the file is a claim about
WCAG and should read as one.

Four tests check the formula itself. Without them a `_ratio` that returned a
large number for everything would make all eighteen assertions pass, and the
file would be worse than nothing -- it would be a false assurance.

## Consequences

- A theme change that drops a role below 4.5:1 fails two tests. Verified by
  mutation.
- Only the pairs the app uses are asserted. A `ColorScheme` role the app never
  paints text in is not a defect, and asserting every combination would fail
  on pairs Material never intends to put together.
- 4.5:1 throughout, not 3:1. The large-text allowance exists, but nothing in
  this app is large text.
- The second blind spot found during the same audit stays open: the 200 % text
  checks catch a `RenderFlex` overflow but not *silent* clipping -- a `Text` in
  a fixed-height box loses its descenders and throws nothing. There is no
  arithmetic equivalent for that one, so it is on the manual QA checklist and
  in `KNOWN_LIMITATIONS.md` instead of being quietly dropped.

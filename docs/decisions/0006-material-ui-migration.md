# 6. material_ui and cupertino_ui instead of flutter/material.dart

Date: 2026-12-06
Status: Accepted

## Context

The project required Flutter 3.50.2 (see the M0 report for why: `dart_smb2`
needs 3.47 or later, and six other dependencies need Dart 3.12 to 3.14).
Flutter deprecated `package:flutter/material.dart` after 3.47 and moved
Material widgets into a separate `material_ui` package, with Cupertino
following into `cupertino_ui`.

This is not optional for a new project on this SDK: the old import still
resolves but is deprecated, and `very_good_analysis` with
`public_member_api_docs` enabled surfaces it on every file.

## Decision

- `package:material_ui/material_ui.dart` for all Material widgets.
- `package:cupertino_ui/cupertino_ui.dart` where Cupertino is needed, and for
  `GlobalCupertinoLocalizations`.
- `package:flutter_localizations/flutter_localizations.dart` still provides
  `GlobalWidgetsLocalizations` and `GlobalMaterialLocalizations`.

The localization delegates therefore come from **three** packages rather than
one, which is the single most surprising consequence and the reason this ADR
exists:

```dart
localizationsDelegates: const [
  GlobalMaterialLocalizations.delegate,   // flutter_localizations
  GlobalWidgetsLocalizations.delegate,    // flutter_localizations
  GlobalCupertinoLocalizations.delegate,  // cupertino_ui
],
```

Alongside this, Dart 3.14 added lints the project has adopted because
`very_good_analysis` 11 enables them:

- `unnecessary_type_name_in_constructor` -- the new constructor declaration
  syntax, so `const SmbTarget({...})` is written `const new({...})`. This is
  visible throughout `lib/` and is a language change, not a style choice.
- `future_sync_value`, `specify_nonobvious_property_types`,
  `unnecessary_ignore`.

## Consequences

- Any Flutter snippet written before 3.47 -- which is to say nearly all of
  them -- needs its imports changed before it compiles here. Worth knowing
  before copying an example from documentation.
- The upgrade moved the machine's `/opt/flutter` to Dart 3.14.2, so other
  projects on this host also moved. This was raised as a blocking question at
  the M0 gate and approved.
- `media_kit` and `video_player` are deliberately **not** in `pubspec.yaml`
  yet: the in-app player is M4, and pinning a player package now would mean
  verifying its 3.50 compatibility for code that does not exist. The external
  player path in section 4.4.2 needs no player package at all.

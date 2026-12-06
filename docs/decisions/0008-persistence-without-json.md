# 8. Server profiles persist through drift, and the models carry no JSON

Date: 2026-12-06
Status: Accepted

## Context

Section 6 requires server profiles to survive a restart, and section 5
requires their passwords to live only in the Keystore or Keychain. That
splits one logical record across two stores, so the shape of each matters.

The spec's package table lists `drift` for local storage and `freezed` for
immutable models, which is the combination this milestone needed. It also
lists `json_serializable`, and the obvious first design was a freezed model
with a generated `fromJson`/`toJson` pair, persisted as JSON.

Two things ruled that out.

**`freezed` 4.0.3 and `json_serializable` 6.15.2 do not work together.**
Asking freezed for a `fromJson` factory makes `build_runner` fail with:

```
Could not resolve annotation for `int get hashCode`
```

Every package involved is at its latest published version, so there is no
combination to pin around; this is an upstream incompatibility, not a
version-selection mistake. It is recorded in `KNOWN_LIMITATIONS.md`.

**A JSON blob is the wrong storage shape here anyway.** Section 4.1 wants
servers reorderable, which means a sort key the store can order by; and a
password column must not exist at all, rather than exist and be left null.
A table gives both. A blob would also make the "no password column" rule
unenforceable -- nothing stops a future field from being added to a map.

## Decision

Server profiles are a drift table, `ServerRows`, with one column per field
and **no password column**. The freezed models carry no JSON at all: no
`fromJson`, no `toJson`, no `json_serializable` annotation.

Translation between `ServerRow` and `ServerProfile` is hand-written in
`DriftServerRepository`. The password is fetched separately, by profile id,
from `CredentialStore`.

`json_serializable` stays in `pubspec.yaml` because the spec's table lists
it and later milestones may need it for something that is actually
transported as JSON. Nothing in M1 uses it.

## Consequences

- Adding a field to `ServerProfile` means a drift migration and an edit to
  two mapping functions. That is more work than regenerating a `fromJson`,
  and it is the cost of having a schema at all.
- The repository, not the model, owns the fact that a profile is stored in
  two places. A caller asks for a profile and gets one; it asks for a
  password and gets one. Nothing hands out a half-populated profile with a
  password field that is sometimes filled.
- `ServerProfile` has no way to be accidentally serialised into a log,
  a crash report or a preferences file, because it has no serialiser.
- If a later milestone needs profile export or sync, it will need a
  deliberate serialiser that excludes the password by construction. That is
  the right place for that decision, and it is not this one.

## Alternatives considered

**`shared_preferences` with a JSON string.** Rejected: no ordering, no
schema, and the same `freezed` problem.

**`sqflite` directly.** Rejected. The spec lists drift, and drift's
generated, typed queries are what keep `watchAll()` reactive without a
hand-rolled change notifier.

**Downgrading `freezed` until `fromJson` works.** Not attempted. Guessing at
version pairs to recover a feature this design does not need would trade a
documented limitation for an undocumented one.

# 9. Credentials are keyed by profile id, not by host and user

Date: 2026-12-06
Status: Accepted

## Context

Section 5 puts passwords in the Keystore or Keychain, which is a string-keyed
store. The key has to be chosen, and the obvious candidate is the thing the
password is *for*: `host`, or `host/username`, or `host:port/username`.

That candidate is wrong, and the reasons compound.

**The natural key is mutable.** A user who corrects a typo in the hostname,
switches a server from `nas.local` to its IP, or changes the account they
connect with has not asked for their saved password to be forgotten -- but a
host-derived key silently orphans the old entry and leaves the profile
looking like it never had a password. The orphan is worse than the loss: a
credential nobody can reach is still a credential on the device.

**The natural key is not unique.** Section 4.1 lets a user save two profiles
for the same server, which is how you keep separate entries for `media` and
`backup` on one NAS, or for the same host with two accounts. Keying on
`host/username` collapses the first pair; keying on `host` alone collapses
both.

**The natural key leaks.** Keystore and Keychain entry names are not
themselves protected content; they appear in diagnostics and in platform
tooling. A key of `smb_password.nas.internal.example.com/alice.brennan`
publishes the internal hostname and the account name of every server the
user has configured, which is most of a credential and all of a
reconnaissance hint. Section 5's redaction rules exist precisely to keep
that pairing out of the open.

## Decision

The key is `smb_password.<profileId>`, where `profileId` is the opaque
32-hex-character identifier `DriftServerRepository.newId()` generates from
`Random.secure()` when the profile is created.

It is generated once, never derived from anything the user typed, and never
changes for the life of the profile.

## Consequences

- Every field of a server profile -- host, port, username, domain, share --
  is editable without touching the credential.
- Two profiles for the same server keep separate passwords, because they are
  different profiles.
- The keystore reveals only that *some* server has a saved password. It does
  not say which host or which account.
- Deleting a profile must delete its credential explicitly: nothing else
  will ever collide with that key and overwrite it. `delete()` therefore
  deletes the credential even when no row is found, so a half-written
  profile cannot leave a password behind. There is a test for that case.
- An id is meaningless to a human, so a keystore inspected by hand is
  unreadable. That is the point, but it does make manual recovery of a
  password impossible -- which is also the point.
- `Random.secure()` rather than a counter or a timestamp: an id that encodes
  creation order would say how many servers a user has and when they added
  them, and a predictable id is a worse key than an unpredictable one for no
  gain.

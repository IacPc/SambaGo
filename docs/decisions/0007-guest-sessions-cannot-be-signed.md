# 7. A guest session does not require SMB signing

Date: 2026-12-06
Status: Accepted

## Context

Two requirements in the spec are individually sensible and jointly
impossible:

- Section 5 requires SMB signing **on by default**, so
  `SmbSecurityOptions.signing` defaults to `true`.
- Section 4.2 requires guest access to be supported, behind a one-time
  warning.

A guest session is anonymous. Authentication is what produces the session key,
and the session key is what a signature is computed from. With no key there is
nothing to sign with, so "an anonymous session with signing required" is not a
weaker session -- it is not a session at all.

This was found the hard way. In the first M0 spike run, every check that
touched the guest share failed:

```
connect: connects to a guest share and negotiates SMB3  -> accessDenied at treeConnect
connect: lists the shares the server offers             -> accessDenied at treeConnect
connect: lists a directory                              -> accessDenied at treeConnect
connect: lists a 10,000-entry directory                 -> accessDenied at treeConnect
connect: reports free and total space                   -> accessDenied at treeConnect
guest:   a guest share accepts an anonymous session     -> accessDenied at treeConnect
unicode: lists names with accents, emoji and punctuation-> accessDenied at treeConnect
errors:  reports a missing file as notFound             -> mapped to accessDenied
port:    a non-default port is honoured (ADR 0003)      -> accessDenied at treeConnect
```

Eight of those were one bug wearing eight costumes, and the ninth (ADR 0003)
was an innocent bystander being blamed for it.

`ACCESS_DENIED` at tree connect is what makes this expensive to diagnose: it
is the same status a server returns for a share the user genuinely may not
read, so the obvious reading is "fix the permissions". `smbclient -N` on the
same share worked perfectly, which ruled the server out but not the cause.

What settled it was calling the library directly with one variable changed:

```
guest,   signing: false -> OK,   9 entries
guest,   signing: true  -> FAIL, "Signing required by server" (accessDenied)
smbuser, signing: false -> OK,   9 entries
smbuser, signing: true  -> OK,   9 entries
```

Six different spellings of anonymous credentials -- `''`, `null`, `guest`,
`nobody`, `anonymous` -- all connected when signing was off, and all failed
when it was on. The credentials were never the issue.

## Decision

`SmbTarget.signingRequired` is the single definition of whether signing is
demanded:

```dart
bool get signingRequired => !useGuest && security.signing;
```

The repository passes that to `Smb2Pool.connect` at all three of its connect
sites instead of `security.signing`.

Two things about where this lives:

- **On `SmbTarget`, not in the libsmb2 adapter.** The rule is a property of
  SMB, not of this binding. Any replacement library would need it too, so it
  belongs above the seam.
- **`security.signing` is left untouched.** What the user asked for and what
  is achievable are different facts, and flattening the request would lose the
  ability to say so in the UI.

## This does not weaken anything

The requirement that protects a session is the **server's**, not the client's.
Dropping the client's demand leaves the server's enforcement entirely intact,
which the spike verifies directly: a guest session against the
signing-mandatory server on port 1446 is still refused.

There is also nothing here for an attacker to downgrade. Signing on an
anonymous session is unavailable by construction, not merely disabled, so
there is no stronger state that this setting gives up. A guest session is
unauthenticated, and an unauthenticated session has no integrity guarantee to
lose -- which is exactly what section 4.2's one-time warning exists to say.

The warning text must therefore say *unsigned* as well as *unauthenticated*.
Wording a guest session as merely "not password protected" would understate
it.

## Consequences

- A guest connection succeeds against a server that permits guests, and is
  refused by a server that mandates signing. Both are correct, and the second
  produces its own distinct error rather than a generic failure.
- `ConnectionReport.signed` is `false` for every guest connection, so the UI
  can show the session as unsigned without inferring it.
- The rule is guarded by `test/smb/smb_target_signing_test.dart`, which needs
  no server. That matters more than it looks: the integration suite covers the
  same ground against real Samba but **skips itself when the matrix is down**,
  and a regression would arrive precisely then. This bug survived its first
  encounter with the test suite for exactly that reason -- the guest
  integration tests had never once run.
- Anything that builds an `SmbTarget` for a guest share gets this for free.
  Nothing above the repository has to know about it.

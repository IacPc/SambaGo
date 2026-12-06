# 3. Custom SMB ports are passed to libsmb2 inside the host string

Date: 2026-12-06
Status: Accepted. Confirmed by the M0 spike on 2026-12-06.

## Context

Section 4.1 lets the user enter a host "with an optional port", and the test
matrix in section 10.3 deliberately runs on **1445**, not 445, because 445 is
privileged and usually already bound on a development machine. So a custom
port is not an exotic feature here -- it is how every integration test reaches
the server.

Reading `dart_smb2` 0.5.2's source turned up a problem:

```dart
Future<Smb2Pool> connect({ required String host, required String share, ... })
```

There is no `port` parameter anywhere in the public API. libsmb2 underneath it
does understand a `host:port` form in its URL parser, but the Dart binding
exposes no way to say so explicitly.

## Decision

`DartSmb2Repository._hostForLibrary()` appends `:port` to the host string
whenever the port is not 445, and hands that to `Smb2Pool.connect`:

```
nas.local        -> "nas.local"            (port 445, unchanged)
nas.local:1445   -> "nas.local:1445"
192.168.1.10:1445-> "192.168.1.10:1445"
::1 with 1445    -> "[::1]:1445"
```

A bare IPv6 literal is wrapped in brackets first, because `::1:1445` is itself
a valid IPv6 address and would be parsed as one -- silently connecting to the
wrong thing on the default port rather than failing.

Port 445 is passed as a bare host with no suffix, so the common case does not
depend on this behaviour at all.

## Confirmed

The M0 spike's `port` group ran against the test matrix on 2026-12-06:

```
[PASS] a non-default port is honoured (ADR 0003)
       connected to 127.0.0.1:1445, so libsmb2 parses "host:port"
       and custom ports are supported
[PASS] an IPv6 literal with a port is bracketed
       connected over IPv6 loopback
```

So libsmb2 does parse a port out of the server string, the bracketing of IPv6
literals is necessary and correct, and none of the three fallbacks below is
needed. The port field stays in the connection form, and the test matrix stays
on 1445.

One caution for anyone reading the first spike run: this check initially
failed with `accessDenied at treeConnect`, which looks exactly like "custom
ports are unsupported". It was not. The group connects to the guest share, and
the real cause was the guest-signing bug in ADR 0007. The port encoding was
right the whole time. A check that reaches the server through two untested
assumptions will, when it fails, accuse the wrong one.

## Why this needed confirming

This relies on libsmb2 parsing a port out of the server string. That is a
property of a C library two layers down, reached through a binding that does
not document it. It cannot be settled by reading Dart source, so
`tool/m0_spike.dart` has a `port` group whose entire job is to answer it: if
connecting to `127.0.0.1:1445` succeeds, custom ports work.

**Had it failed,** there would have been no workaround inside the binding.
The consequences would have been:

1. Custom ports become unsupported in v1 and go into KNOWN_LIMITATIONS.md,
   with the port field removed from the connection form rather than left there
   to mislead.
2. The test matrix has to move to 445, which means either running the
   containers with `NET_BIND_SERVICE` or testing against a VM.
3. A patch to `dart_smb2` adding a `port` parameter becomes the real fix, and
   the pinned dependency moves to a fork until it lands upstream.

The spike settled this before any UI was built on top of the port field.
None of the three applies.

## Consequences

- The port lives in `SmbTarget.port` as a real integer throughout the app, and
  only becomes a string at the library boundary. Nothing above the repository
  knows about this encoding.
- `SmbTarget.poolKey` includes the port, so `nas:445` and `nas:1445` are
  different pools rather than colliding.

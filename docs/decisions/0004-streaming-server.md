# 4. A loopback HTTP range server, on a detached socket

Date: 2026-12-06
Status: Accepted

## Context

Section 4.4 requires that a video on a share be playable in whatever player
the user already has, starting in a couple of seconds and seekable, without
downloading the file first. Section 4.4.2 rules out the two shortcuts:

- **Passing an `smb://user:pass@host/share/file.mkv` URL to the player.** It
  hands the user's password to another application. Flatly rejected by
  section 5.
- **`StorageManager.openProxyFileDescriptor`.** Android-only, and a different
  shape of work than this; explicitly deferred.

What remains is to serve the file over HTTP from inside the app and give the
player a URL.

## Decision

A `dart:io` `HttpServer` bound to `InternetAddress.loopbackIPv4` on port 0,
serving `/<token>/<id>/<filename>` and implementing RFC 9110 range requests
over `SmbRepository.openRead`.

The security shape (section 5) is:

- Loopback only, never `anyIPv4`, so nothing on the network can reach it.
- Port 0, so the port is unpredictable.
- A 128-bit random token, regenerated on every `start()`, registered with the
  app's `SecretRegistry` so it cannot reach a log, and compared in constant
  time.
- An unknown token or id returns 404 with no body -- not 403, which would
  confirm that the id exists.
- The server stops itself once nothing has asked for bytes for a while.

### The part that took measuring

A player that seeks, pauses or is closed abandons its connection mid-response.
Each abandoned response is an in-flight SMB read, and section 4.4.1 names the
failure directly: "rapid seeking piles up reads and playback stalls".

The obvious approach -- write to `HttpResponse` and watch for an error -- does
not work. Measured against a raw socket closing mid-body, in all three of
`close()`, `destroy()` and never-reading:

```
cancelled=0   inflight=1   active=1
```

`flush()` never completed and never threw; `response.done` never errored. The
SMB read and the request handler leaked **indefinitely**. `HttpResponse` gives
no signal that the client is gone.

`detachSocket(writeHeaders: false)` does. The FIN arrives as `onDone` on the
detached socket:

```
cancelled within 100ms   inflight=0   active=0
```

So the body path writes the status line and headers onto the detached socket
itself, and `socket.listen(onDone: cancel)` drives the app's `CancelToken`,
which cancels the SMB read. `flush()` is raced against both cancellation and a
generous stall timeout, so a client that is dead but has not sent a FIN is
eventually given up on, while a merely paused player stays ordinary
backpressure.

Writing the headers by hand means giving up HTTP keep-alive, so the response
carries `connection: close`. On loopback a fresh connection costs microseconds,
and players open a new connection per seek anyway. Detecting a client that
has gone away is worth far more than reusing a socket.

Bodyless responses (404, 416, HEAD) keep using the ordinary `HttpResponse`:
there is no body to abandon, so there is nothing to detect.

## Consequences

- Any player that speaks HTTP works, on either platform, with no per-player
  code and no credentials leaving the app.
- Range handling is strict where RFC 9110 is strict and lenient where it is
  lenient: a malformed `Range` is ignored and the whole file returned with 200,
  rather than answered with 416. AVPlayer's `bytes=0-1` probe gets a 206 with
  exactly two bytes.
- A 16 MiB byte-capped LRU chunk cache absorbs the re-reads that seeking
  causes, and reads are aligned to its chunk size so a sequential play also
  gets read-ahead.
- The server is covered by 37 tests driven through **raw sockets**, because
  `HttpClient.close(force: true)` does not actually close an in-flight
  connection -- and a raw socket is what a real player looks like anyway.

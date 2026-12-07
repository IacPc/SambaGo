# 15. A shared file is moved out of the cache before it is queued

Date: 2026-12-07
Status: Accepted

## Context

Section 4.3 asks the app to accept files from the system share sheet:

> Receive files from the system share sheet.

`receive_sharing_intent` does the platform half of this. What its
documentation says in passing, and what matters here, is where it puts the
file: it copies the shared content into the **app's cache directory** and hands
over a path inside it.

Android empties that directory whenever it is short of storage, without asking
and without telling the app. A queued upload can therefore lose its source
between being queued and being run — and the queue is explicitly designed to
survive the app being killed, so "between" can be days.

The failure mode is quiet and looks like a bug in the uploader: the user
shares a video, sees it listed, the phone fills up, and the upload fails with
"that file is not there" naming a file they can still see in their gallery.

## Decision

`SharedFileIntake` moves each shared file out of the cache and into the app's
support directory before the file is ever queued, and acknowledges the share to
the plugin only after that has succeeded.

- A `rename` first, which is free when both directories are on the same
  filesystem — the common case.
- A copy-then-delete fallback, for when they are not.
- The staged name is prefixed with `DateTime.now().microsecondsSinceEpoch`, so
  two shares of `IMG_0001.jpg` cannot land on each other. The *display* name,
  and therefore the name the file gets on the server, is the original.
- `reset()` is called last. Acknowledging first and then failing to stage would
  lose the share with nothing left to redeliver it.

## Consequences

- One extra copy on disk in the cross-filesystem case, briefly. Cheaper than
  the alternative, which is losing the file.
- The staging directory is ours to clean: a staged file is deleted when its
  upload completes or is cancelled, through the same `PreparedUpload.onDispose`
  hook that deletes a `content://` upload's temporary copy.
- `test/features/transfers/shared_files_test.dart` asserts the file has left
  the cache, that two same-named shares survive each other, and that the
  acknowledgement happens after staging and not before.
- A file shared while the app is cold still goes through `initial()`, and a
  file shared while it is running through `stream()`; both use the same staging
  path, so there is one copy of this logic rather than two.

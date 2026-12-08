# 25. Linux desktop, and asking before calling

Date: 2026-12-08

## Status

Accepted. Linux is not in the spec's scope (§1 names Android and iOS); this
records what adding it cost and what it does not do.

## Context

The spec targets Android and iOS. Linux came up because it is where this
project is developed and because the SMB core already ran there: the 61
integration tests execute on the host, against the Docker Samba matrix, using
`dart_smb2`'s `libsmb2_linux-x86_64.so`. The library was proven; only the
shell was missing.

Two things broke, and both are worth writing down because neither is specific
to this app.

### CMake 4 removed the variable Flutter's template depends on

`flutter create --platforms=linux` generates:

```cmake
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()
```

That variable was removed in CMake 4.0. On CMake 4.3 the branch never runs,
the prefix stays `/usr/local`, and the build fails:

```
file INSTALL cannot copy file ... to "/usr/local/samba_go": Permission denied.
```

### No keyring aborted the process, uncatchably

On a KDE session with `Enabled=false` in `kwalletrc`, nothing claims
`org.freedesktop.secrets`. Saving a server then killed the app:

```
terminate called after throwing an instance of 'LibsecretError'
```

`flutter_secure_storage_linux` throws that from C++. An uncaught C++ exception
reaches `std::terminate`, which calls `abort`. **No Dart `try`/`catch` can
intercept it** — the Dart frames are never unwound. This is the important
property, because it rules out the usual answer.

## Decision

Ask the session bus before calling the plugin.

`hasSecretService()` queries `org.freedesktop.secrets` over D-Bus, using the
`dbus` package already in the tree as a transitive dependency of the
secure-storage plugin. When the answer is no, `credentialStore` is overridden
with `UnavailableCredentialStore`, which keeps nothing.

Keeping nothing is the point. Section 5 says credentials live in the
platform's secure storage and nowhere else; with no secure storage, writing a
file would put a plaintext password on exactly the systems least equipped to
protect it. The user loses saved passwords, not the app.

The decision is split from the I/O — `secretServiceAvailable(names)` is a pure
function over what the bus reported — because a test cannot conjure a session
bus, and this is where the logic that matters lives.

## Consequences

- **Both entry points ask.** `main` asks before `runApp`, and
  `TransferRuntimeBuilder` asks again, because it also runs in the transfer
  isolate, which has none of the UI's providers and so cannot inherit the
  override. Missing the second one would have left a background transfer
  aborting the process exactly as the UI used to.
- **Ownership is not enough.** A keyring is usually D-Bus activated, so nobody
  owns the name until something asks; the activatable list is checked too.
  This was found by mutation: replacing the check with `NameHasOwner` alone
  passed every test at first, which is how the gap in the tests was found as
  well as the gap in the reasoning. On an ordinary GNOME session the naive
  check reports "no keyring" and silently stops saving passwords.
- **An exact name, not a substring.** `org.kde.kwalletd6` being activatable
  does *not* mean a Secret Service is available — that is precisely this
  machine's configuration, and treating it as one would restore the crash.
- **A probe that throws means "no keyring".** It runs before the first frame,
  where an exception is a blank window rather than a caught error.
- Linux is **not** a supported target. It has no packaging, no Linux-specific
  tests, no background execution, and no share-sheet or SAF integration. See
  `KNOWN_LIMITATIONS.md`.

/// Identifies where the browser is: a saved server, a share, and a path.
library;

import 'package:meta/meta.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/smb/smb_path.dart';

/// One place in the browse hierarchy.
///
/// Used as a provider family argument, so it has to be a value: two locations
/// describing the same directory must be equal, or every rebuild would start
/// a fresh listing for a place already loaded.
@immutable
final class BrowseLocation {
  /// Creates a location.
  const new({
    required this.profileId,
    required this.share,
    this.path = SmbPath.root,
  });

  /// The saved server being browsed.
  final String profileId;

  /// The share within that server.
  final String share;

  /// The directory within that share.
  final SmbPath path;

  /// This location's parent directory, or `null` at the share root.
  BrowseLocation? get parent {
    final up = path.parent;
    return up == null
        ? null
        : BrowseLocation(profileId: profileId, share: share, path: up);
  }

  /// The location of [name] inside this directory.
  ///
  /// Fallible, because the name comes from the server and the server is not
  /// bound by what SMB can express in a *path*. A name holding `?` or `*` can
  /// be listed and still be unusable as a path -- M0 found Samba 8.3-mangling
  /// exactly such a file -- and the only correct answer for one of those is
  /// an explanation, not a navigation. Returning a [Result] forces the caller
  /// to have that answer ready.
  Result<BrowseLocation> child(String name) => path
      .child(name)
      .map(
        (child) =>
            BrowseLocation(profileId: profileId, share: share, path: child),
      );

  /// Every location from the share root down to this one, inclusive.
  ///
  /// This is what the breadcrumb bar renders, which is why it includes the
  /// root: the share's own name is the first crumb.
  List<BrowseLocation> get ancestry => [
    for (final p in path.ancestry)
      BrowseLocation(profileId: profileId, share: share, path: p),
  ];

  @override
  bool operator ==(Object other) =>
      other is BrowseLocation &&
      other.profileId == profileId &&
      SmbPath.sameName(other.share, share) &&
      other.path == path;

  @override
  int get hashCode =>
      Object.hash(profileId, SmbPath.normalizeName(share), path);

  /// Does not include the path: section 5 forbids logging full remote paths
  /// at info level, and a `toString` ends up in logs by accident.
  @override
  String toString() => 'BrowseLocation($share, depth ${path.segments.length})';
}

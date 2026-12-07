/// Where the user stopped watching, per file.
library;

import 'package:drift/drift.dart';
import 'package:samba_go/core/db/app_database.dart';

/// Remembers a playback position so the next launch can resume.
///
/// Section 4.4.2 lists this as a SHOULD: "Persist per file and pass it back
/// next time." Keyed by server, share and path rather than by a listing id,
/// because the user can come back days later through a different browse.
///
/// The position is whatever the external player reported, which is the only
/// number available: the proxy sees byte ranges, and bytes do not map to time
/// without demuxing the file.
final class ResumePositions {
  /// Creates a store over [database].
  const new({required this.database});

  /// Where positions are kept.
  final AppDatabase database;

  /// How close to the end counts as "finished".
  ///
  /// Resuming four seconds before the credits is worse than starting again,
  /// and a player that reports the duration as the position on normal exit --
  /// several do -- would otherwise make a watched film unplayable.
  static const Duration endThreshold = Duration(seconds: 10);

  /// Below this, there is nothing worth resuming.
  static const Duration startThreshold = Duration(seconds: 15);

  /// The remembered position for a file, or null when there is none.
  Future<Duration?> read({
    required String serverId,
    required String share,
    required String path,
  }) async {
    final row =
        await (database.select(database.resumeRows)..where(
              (r) =>
                  r.serverId.equals(serverId) &
                  r.share.equals(share) &
                  r.path.equals(path),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    return Duration(milliseconds: row.positionMillis);
  }

  /// Remembers [position], or forgets the file when it is not worth keeping.
  ///
  /// [duration] is the file's length when the player reported one; without it
  /// only [startThreshold] can be applied.
  Future<void> write({
    required String serverId,
    required String share,
    required String path,
    required Duration position,
    Duration? duration,
  }) async {
    final nearTheEnd = duration != null && position >= duration - endThreshold;
    if (position < startThreshold || nearTheEnd) {
      await forget(serverId: serverId, share: share, path: path);
      return;
    }
    await database
        .into(database.resumeRows)
        .insertOnConflictUpdate(
          ResumeRow(
            serverId: serverId,
            share: share,
            path: path,
            positionMillis: position.inMilliseconds,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  /// Forgets a file's position.
  Future<void> forget({
    required String serverId,
    required String share,
    required String path,
  }) async {
    await (database.delete(database.resumeRows)..where(
          (r) =>
              r.serverId.equals(serverId) &
              r.share.equals(share) &
              r.path.equals(path),
        ))
        .go();
  }

  /// Forgets every position. Used by "clear watch history" in settings (M5).
  Future<void> forgetAll() => database.delete(database.resumeRows).go();
}

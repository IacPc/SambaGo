/// Opens the SMB sessions a transfer worker needs.
library;

import 'package:logging/logging.dart';
import 'package:samba_go/core/credential_store.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/servers/data/server_repository.dart';
import 'package:samba_go/features/servers/domain/server_profile.dart';
import 'package:samba_go/smb/dart_smb2_repository.dart';
import 'package:samba_go/smb/smb_failure.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// A server profile that a transfer refers to but which is no longer saved.
final class MissingTransferServerFailure extends Failure {
  /// Creates the failure.
  const new()
    : super(
        message: 'That server is no longer saved',
        technicalDetail: "no profile for the transfer's serverId",
      );
}

/// Hands out SMB sessions for transfers, keyed by server and share.
///
/// Section 3.3 is explicit that the background host "opens its own SMB pool
/// and reads credentials from secure storage itself; the UI never passes
/// passwords over ports". This is that seam: the queue asks for a session by
/// server id, and the credential never travels anywhere except from the
/// keystore into the session that uses it.
abstract interface class TransferSessions {
  /// A session for [serverId] connected to [share].
  Future<Result<SmbRepository>> sessionFor(String serverId, String share);

  /// Closes everything this has opened.
  Future<void> closeAll();
}

/// The real [TransferSessions], over `dart_smb2`.
final class SmbTransferSessions implements TransferSessions {
  /// Creates a session provider.
  new({
    required this.servers,
    required this.credentials,
    this.workersPerSession = 1,
  });

  /// Where saved server profiles come from.
  final ServerRepository servers;

  /// Where passwords come from. Read in this isolate, used here, never sent.
  final CredentialStore credentials;

  /// How many SMB workers each session runs.
  ///
  /// One, because a transfer is a single sequential read of one file and a
  /// second worker would only add a connection the server has to keep. The
  /// queue gets its parallelism from running several *items* at once, each
  /// with its own session.
  final int workersPerSession;

  final Map<String, SmbRepository> _sessions = <String, SmbRepository>{};
  static final _log = Logger('transfers.sessions');

  @override
  Future<Result<SmbRepository>> sessionFor(
    String serverId,
    String share,
  ) async {
    final key = '$serverId/$share';
    final existing = _sessions[key];
    if (existing != null) return Ok(existing);

    final profile = await servers.load(serverId);
    if (profile == null) {
      return const Err(MissingTransferServerFailure());
    }

    // Read the password here, in the isolate that will use it. It goes
    // straight into the target and is never logged, stored elsewhere, or
    // sent over a port.
    final password = profile.useGuest ? null : await credentials.read(serverId);
    if (!profile.useGuest && (password == null || password.isEmpty)) {
      return Err(SmbFailure.of(SmbFailureKind.authenticationFailed));
    }

    final target = profile.target(share: share, password: password);
    final session = DartSmb2Repository(
      target: target,
      workers: workersPerSession,
    );
    _sessions[key] = session;
    _log.fine('opened a transfer session for ${_redact(serverId)}/$share');
    return Ok(session);
  }

  @override
  Future<void> closeAll() async {
    final open = _sessions.values.toList();
    _sessions.clear();
    for (final session in open) {
      await session.disconnect();
    }
  }

  static String _redact(String id) =>
      id.length <= 8 ? id : '${id.substring(0, 8)}...';
}

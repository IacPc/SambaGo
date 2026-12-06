/// Cancellation, as the rest of the app sees it.
///
/// `dart_smb2` has its own `Smb2CancelToken`, but the streaming server and the
/// transfer queue must not depend on the SMB library's types -- section 3.4
/// keeps the library behind `SmbRepository`, and the fallback native
/// implementation would bring a different token type. [CancelToken] is the
/// app's own, and each repository bridges it to whatever its library wants.
///
/// Prompt cancellation is the single most important property of the streaming
/// path: a player that seeks abandons its HTTP response, and the SMB read
/// behind it must stop at once or reads pile up until playback stalls
/// (section 4.4.1).
library;

import 'dart:async';

/// A one-shot signal that an operation is no longer wanted.
///
/// A token cannot be reset: a cancelled token stays cancelled, so a retry
/// takes a fresh one.
class CancelToken {
  /// Creates a token that has not been cancelled.
  new({this.debugLabel});

  /// A token that is already cancelled, for tests and short-circuits.
  factory cancelled() => CancelToken()..cancel();

  /// An optional name used in log messages. Never a remote path.
  final String? debugLabel;

  final Completer<void> _completer = Completer<void>();
  final List<void Function()> _listeners = <void Function()>[];

  /// Whether [cancel] has been called.
  bool get isCancelled => _completer.isCompleted;

  /// Completes when the token is cancelled, and never otherwise.
  ///
  /// Use it with [Future.any] to race a read against cancellation.
  Future<void> get whenCancelled => _completer.future;

  /// Cancels the token and runs every registered listener once.
  ///
  /// Calling this more than once has no further effect. A listener that throws
  /// does not stop the others from running.
  void cancel() {
    if (_completer.isCompleted) return;
    _completer.complete();
    final listeners = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in listeners) {
      try {
        listener();
      } on Object {
        // A misbehaving listener must not prevent cancellation propagating.
      }
    }
  }

  /// Registers [listener] to run when the token is cancelled.
  ///
  /// If the token is already cancelled, [listener] runs synchronously now.
  void addListener(void Function() listener) {
    if (isCancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  /// Unregisters a listener added with [addListener].
  void removeListener(void Function() listener) =>
      _listeners.remove(listener);

  /// Throws [CancelledException] when the token has been cancelled.
  void throwIfCancelled() {
    if (isCancelled) throw CancelledException(debugLabel);
  }

  @override
  String toString() =>
      'CancelToken(${debugLabel ?? 'unlabelled'}, '
      'cancelled: $isCancelled)';
}

/// Thrown inside a repository when its [CancelToken] fires.
///
/// It never escapes a repository: the repository converts it to a
/// `CancelledFailure` or a `SmbFailureKind.cancelled`, because section 9
/// forbids exceptions crossing a layer boundary.
class CancelledException implements Exception {
  /// Creates a cancellation exception for an optionally labelled token.
  const new([this.debugLabel]);

  /// The label of the token that was cancelled, if it had one.
  final String? debugLabel;

  @override
  String toString() => debugLabel == null
      ? 'CancelledException'
      : 'CancelledException($debugLabel)';
}

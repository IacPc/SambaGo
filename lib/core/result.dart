/// A sealed success-or-failure type used across every layer boundary.
///
/// Exceptions never cross a layer boundary in this app (see section 9 of the
/// spec): repositories catch them, map them to a [Failure] and return an
/// [Err]. Call sites destructure with a `switch` so the analyzer proves that
/// the failure branch is handled.
library;

import 'package:meta/meta.dart';

/// The outcome of an operation that can fail in a way the caller must handle.
@immutable
sealed class Result<T> {
  /// Const constructor for subclasses.
  const new();

  /// Wraps [value] as a success.
  const factory ok(T value) = Ok<T>;

  /// Wraps [failure] as a failure.
  const factory err(Failure failure) = Err<T>;

  /// Whether this is an [Ok].
  bool get isOk => this is Ok<T>;

  /// Whether this is an [Err].
  bool get isErr => this is Err<T>;

  /// The value when this is an [Ok], otherwise `null`.
  T? get valueOrNull => switch (this) {
        Ok<T>(:final value) => value,
        Err<T>() => null,
      };

  /// The failure when this is an [Err], otherwise `null`.
  Failure? get failureOrNull => switch (this) {
        Ok<T>() => null,
        Err<T>(:final failure) => failure,
      };

  /// The value when this is an [Ok], otherwise [fallback].
  T valueOr(T fallback) => valueOrNull ?? fallback;

  /// Applies [transform] to the value of an [Ok], passing an [Err] through.
  Result<R> map<R>(R Function(T value) transform) => switch (this) {
        Ok<T>(:final value) => Ok<R>(transform(value)),
        Err<T>(:final failure) => Err<R>(failure),
      };

  /// Chains another fallible operation onto an [Ok], passing an [Err] through.
  Result<R> flatMap<R>(Result<R> Function(T value) transform) =>
      switch (this) {
        Ok<T>(:final value) => transform(value),
        Err<T>(:final failure) => Err<R>(failure),
      };

  /// Collapses both branches into a single value.
  R fold<R>({
    required R Function(T value) ok,
    required R Function(Failure failure) err,
  }) =>
      switch (this) {
        Ok<T>(:final value) => ok(value),
        Err<T>(:final failure) => err(failure),
      };
}

/// A successful [Result] carrying a [value].
final class Ok<T> extends Result<T> {
  /// Wraps [value] as a success.
  const new(this.value);

  /// The value produced by the operation.
  final T value;

  @override
  bool operator ==(Object other) =>
      other is Ok<T> && other.value == value;

  @override
  int get hashCode => Object.hash(Ok<T>, value);

  @override
  String toString() => 'Ok($value)';
}

/// A failed [Result] carrying a [failure].
final class Err<T> extends Result<T> {
  /// Wraps [failure] as a failure.
  const new(this.failure);

  /// Why the operation failed.
  final Failure failure;

  @override
  bool operator ==(Object other) =>
      other is Err<T> && other.failure == failure;

  @override
  int get hashCode => Object.hash(Err<T>, failure);

  @override
  String toString() => 'Err($failure)';
}

/// Base class for everything that can go wrong, in a form the UI can render.
///
/// A [Failure] is safe to log: implementations must keep credentials and
/// stream tokens out of [message] and [technicalDetail].
///
/// It implements [Exception] for one narrow reason: a [Stream] that has already
/// emitted bytes cannot retroactively become an [Err], so `openRead` delivers
/// a failure on the stream's error channel, and Dart's `only_throw_errors`
/// rule rightly insists that only `Exception`s and `Error`s be thrown.
@immutable
abstract class Failure implements Exception {
  /// Creates a failure.
  const new({
    required this.message,
    this.technicalDetail,
    this.cause,
    this.isRetryable = false,
  });

  /// A short, user-facing description of what went wrong.
  ///
  /// Feature code prefers a localised string chosen from the failure's type
  /// over this value; this is the fallback and the diagnostics-log text.
  final String message;

  /// Extra context for the "Details" expander and the diagnostics export.
  final String? technicalDetail;

  /// The underlying error, kept for diagnostics only. Never shown raw.
  final Object? cause;

  /// Whether retrying the identical operation could plausibly succeed.
  final bool isRetryable;

  @override
  String toString() {
    final detail = technicalDetail;
    return detail == null
        ? '$runtimeType($message)'
        : '$runtimeType($message; $detail)';
  }
}

/// A failure with no more specific type, used for genuinely unexpected errors.
final class UnknownFailure extends Failure {
  /// Creates an unknown failure.
  const new({
    super.message = 'Something went wrong',
    super.technicalDetail,
    super.cause,
  }) : super(isRetryable: true);
}

/// The operation was cancelled by the user or by a disposed caller.
///
/// Cancellation is not an error: UI code normally swallows it rather than
/// showing a message.
final class CancelledFailure extends Failure {
  /// Creates a cancellation failure.
  const new({super.message = 'Cancelled'});
}

/// A local filesystem or storage-permission problem.
final class StorageFailure extends Failure {
  /// Creates a storage failure.
  const new({
    required super.message,
    super.technicalDetail,
    super.cause,
    super.isRetryable,
  });
}

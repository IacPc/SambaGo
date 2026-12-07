// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'transfer_item.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$TransferItem {

 String get id; TransferDirection get direction; String get serverId; String get share;/// The path within [share], without a leading separator.
 String get remotePath;/// The name to give the finished file.
 String get fileName; DateTime get createdAt;/// Where the bytes land. For a download before publication this is the
/// app-private `.part` file's directory; afterwards it is the published
/// location, which on Android may be a `content://` URI rather than a
/// path.
 String? get localTarget;/// The remote file's size in bytes, or `null` until it has been stat'ed.
 int? get totalBytes;/// The remote file's last-modified time, used to validate a resume.
 DateTime? get remoteModified;/// Why the item failed, when it did.
 SmbFailure? get failure; DateTime? get startedAt; DateTime? get finishedAt; int get bytesDone; TransferState get state;/// The user's ordering within the queue; lower runs first.
 int get queuePosition;/// What to do if an upload's destination already exists.
///
/// Stored rather than passed in at run time, because the user answers
/// the conflict dialog once and the upload it applies to may not start
/// for minutes -- and may outlive the process. Unused by downloads,
/// which keep both by construction (ADR 0012).
 ConflictPolicy get conflict;
/// Create a copy of TransferItem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TransferItemCopyWith<TransferItem> get copyWith => _$TransferItemCopyWithImpl<TransferItem>(this as TransferItem, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as TransferItem;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TransferItem&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.direction, _this.direction) || other.direction == _this.direction)&&(identical(other.serverId, _this.serverId) || other.serverId == _this.serverId)&&(identical(other.share, _this.share) || other.share == _this.share)&&(identical(other.remotePath, _this.remotePath) || other.remotePath == _this.remotePath)&&(identical(other.fileName, _this.fileName) || other.fileName == _this.fileName)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.localTarget, _this.localTarget) || other.localTarget == _this.localTarget)&&(identical(other.totalBytes, _this.totalBytes) || other.totalBytes == _this.totalBytes)&&(identical(other.remoteModified, _this.remoteModified) || other.remoteModified == _this.remoteModified)&&(identical(other.failure, _this.failure) || other.failure == _this.failure)&&(identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt)&&(identical(other.finishedAt, _this.finishedAt) || other.finishedAt == _this.finishedAt)&&(identical(other.bytesDone, _this.bytesDone) || other.bytesDone == _this.bytesDone)&&(identical(other.state, _this.state) || other.state == _this.state)&&(identical(other.queuePosition, _this.queuePosition) || other.queuePosition == _this.queuePosition)&&(identical(other.conflict, _this.conflict) || other.conflict == _this.conflict));
}


@override
int get hashCode {
  final _this = this as TransferItem;
  return Object.hash(runtimeType,_this.id,_this.direction,_this.serverId,_this.share,_this.remotePath,_this.fileName,_this.createdAt,_this.localTarget,_this.totalBytes,_this.remoteModified,_this.failure,_this.startedAt,_this.finishedAt,_this.bytesDone,_this.state,_this.queuePosition,_this.conflict);
}

@override
String toString() {
  final _this = this as TransferItem;
  return 'TransferItem(id: ${_this.id}, direction: ${_this.direction}, serverId: ${_this.serverId}, share: ${_this.share}, remotePath: ${_this.remotePath}, fileName: ${_this.fileName}, createdAt: ${_this.createdAt}, localTarget: ${_this.localTarget}, totalBytes: ${_this.totalBytes}, remoteModified: ${_this.remoteModified}, failure: ${_this.failure}, startedAt: ${_this.startedAt}, finishedAt: ${_this.finishedAt}, bytesDone: ${_this.bytesDone}, state: ${_this.state}, queuePosition: ${_this.queuePosition}, conflict: ${_this.conflict})';
}


}

/// @nodoc
abstract mixin class $TransferItemCopyWith<$Res>  {
  factory $TransferItemCopyWith(TransferItem value, $Res Function(TransferItem) _then) = _$TransferItemCopyWithImpl;
@useResult
$Res call({
 String id, TransferDirection direction, String serverId, String share, String remotePath, String fileName, DateTime createdAt, String? localTarget, int? totalBytes, DateTime? remoteModified, SmbFailure? failure, DateTime? startedAt, DateTime? finishedAt, int bytesDone, TransferState state, int queuePosition, ConflictPolicy conflict
});




}
/// @nodoc
class _$TransferItemCopyWithImpl<$Res>
    implements $TransferItemCopyWith<$Res> {
  _$TransferItemCopyWithImpl(this._self, this._then);

  final TransferItem _self;
  final $Res Function(TransferItem) _then;

/// Create a copy of TransferItem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? direction = null,Object? serverId = null,Object? share = null,Object? remotePath = null,Object? fileName = null,Object? createdAt = null,Object? localTarget = freezed,Object? totalBytes = freezed,Object? remoteModified = freezed,Object? failure = freezed,Object? startedAt = freezed,Object? finishedAt = freezed,Object? bytesDone = null,Object? state = null,Object? queuePosition = null,Object? conflict = null,}) {
  return _then(TransferItem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,direction: null == direction ? _self.direction : direction // ignore: cast_nullable_to_non_nullable
as TransferDirection,serverId: null == serverId ? _self.serverId : serverId // ignore: cast_nullable_to_non_nullable
as String,share: null == share ? _self.share : share // ignore: cast_nullable_to_non_nullable
as String,remotePath: null == remotePath ? _self.remotePath : remotePath // ignore: cast_nullable_to_non_nullable
as String,fileName: null == fileName ? _self.fileName : fileName // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,localTarget: freezed == localTarget ? _self.localTarget : localTarget // ignore: cast_nullable_to_non_nullable
as String?,totalBytes: freezed == totalBytes ? _self.totalBytes : totalBytes // ignore: cast_nullable_to_non_nullable
as int?,remoteModified: freezed == remoteModified ? _self.remoteModified : remoteModified // ignore: cast_nullable_to_non_nullable
as DateTime?,failure: freezed == failure ? _self.failure : failure // ignore: cast_nullable_to_non_nullable
as SmbFailure?,startedAt: freezed == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,finishedAt: freezed == finishedAt ? _self.finishedAt : finishedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,bytesDone: null == bytesDone ? _self.bytesDone : bytesDone // ignore: cast_nullable_to_non_nullable
as int,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as TransferState,queuePosition: null == queuePosition ? _self.queuePosition : queuePosition // ignore: cast_nullable_to_non_nullable
as int,conflict: null == conflict ? _self.conflict : conflict // ignore: cast_nullable_to_non_nullable
as ConflictPolicy,
  ));
}

}


/// Adds pattern-matching-related methods to [TransferItem].
extension TransferItemPatterns on TransferItem {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TransferItem value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TransferItem() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TransferItem value)  $default,){
final _that = this;
switch (_that) {
case _TransferItem():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TransferItem value)?  $default,){
final _that = this;
switch (_that) {
case _TransferItem() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  TransferDirection direction,  String serverId,  String share,  String remotePath,  String fileName,  DateTime createdAt,  String? localTarget,  int? totalBytes,  DateTime? remoteModified,  SmbFailure? failure,  DateTime? startedAt,  DateTime? finishedAt,  int bytesDone,  TransferState state,  int queuePosition,  ConflictPolicy conflict)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TransferItem() when $default != null:
return $default(_that.id,_that.direction,_that.serverId,_that.share,_that.remotePath,_that.fileName,_that.createdAt,_that.localTarget,_that.totalBytes,_that.remoteModified,_that.failure,_that.startedAt,_that.finishedAt,_that.bytesDone,_that.state,_that.queuePosition,_that.conflict);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  TransferDirection direction,  String serverId,  String share,  String remotePath,  String fileName,  DateTime createdAt,  String? localTarget,  int? totalBytes,  DateTime? remoteModified,  SmbFailure? failure,  DateTime? startedAt,  DateTime? finishedAt,  int bytesDone,  TransferState state,  int queuePosition,  ConflictPolicy conflict)  $default,) {final _that = this;
switch (_that) {
case _TransferItem():
return $default(_that.id,_that.direction,_that.serverId,_that.share,_that.remotePath,_that.fileName,_that.createdAt,_that.localTarget,_that.totalBytes,_that.remoteModified,_that.failure,_that.startedAt,_that.finishedAt,_that.bytesDone,_that.state,_that.queuePosition,_that.conflict);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  TransferDirection direction,  String serverId,  String share,  String remotePath,  String fileName,  DateTime createdAt,  String? localTarget,  int? totalBytes,  DateTime? remoteModified,  SmbFailure? failure,  DateTime? startedAt,  DateTime? finishedAt,  int bytesDone,  TransferState state,  int queuePosition,  ConflictPolicy conflict)?  $default,) {final _that = this;
switch (_that) {
case _TransferItem() when $default != null:
return $default(_that.id,_that.direction,_that.serverId,_that.share,_that.remotePath,_that.fileName,_that.createdAt,_that.localTarget,_that.totalBytes,_that.remoteModified,_that.failure,_that.startedAt,_that.finishedAt,_that.bytesDone,_that.state,_that.queuePosition,_that.conflict);case _:
  return null;

}
}

}

/// @nodoc


class _TransferItem extends TransferItem {
  const _TransferItem({required this.id, required this.direction, required this.serverId, required this.share, required this.remotePath, required this.fileName, required this.createdAt, this.localTarget, this.totalBytes, this.remoteModified, this.failure, this.startedAt, this.finishedAt, this.bytesDone = 0, this.state = TransferState.queued, this.queuePosition = 0, this.conflict = ConflictPolicy.fail}): super._();
  

@override final  String id;
@override final  TransferDirection direction;
@override final  String serverId;
@override final  String share;
/// The path within [share], without a leading separator.
@override final  String remotePath;
/// The name to give the finished file.
@override final  String fileName;
@override final  DateTime createdAt;
/// Where the bytes land. For a download before publication this is the
/// app-private `.part` file's directory; afterwards it is the published
/// location, which on Android may be a `content://` URI rather than a
/// path.
@override final  String? localTarget;
/// The remote file's size in bytes, or `null` until it has been stat'ed.
@override final  int? totalBytes;
/// The remote file's last-modified time, used to validate a resume.
@override final  DateTime? remoteModified;
/// Why the item failed, when it did.
@override final  SmbFailure? failure;
@override final  DateTime? startedAt;
@override final  DateTime? finishedAt;
@override@JsonKey() final  int bytesDone;
@override@JsonKey() final  TransferState state;
/// The user's ordering within the queue; lower runs first.
@override@JsonKey() final  int queuePosition;
/// What to do if an upload's destination already exists.
///
/// Stored rather than passed in at run time, because the user answers
/// the conflict dialog once and the upload it applies to may not start
/// for minutes -- and may outlive the process. Unused by downloads,
/// which keep both by construction (ADR 0012).
@override@JsonKey() final  ConflictPolicy conflict;

/// Create a copy of TransferItem
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TransferItemCopyWith<_TransferItem> get copyWith => __$TransferItemCopyWithImpl<_TransferItem>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TransferItem&&(identical(other.id, id) || other.id == id)&&(identical(other.direction, direction) || other.direction == direction)&&(identical(other.serverId, serverId) || other.serverId == serverId)&&(identical(other.share, share) || other.share == share)&&(identical(other.remotePath, remotePath) || other.remotePath == remotePath)&&(identical(other.fileName, fileName) || other.fileName == fileName)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.localTarget, localTarget) || other.localTarget == localTarget)&&(identical(other.totalBytes, totalBytes) || other.totalBytes == totalBytes)&&(identical(other.remoteModified, remoteModified) || other.remoteModified == remoteModified)&&(identical(other.failure, failure) || other.failure == failure)&&(identical(other.startedAt, startedAt) || other.startedAt == startedAt)&&(identical(other.finishedAt, finishedAt) || other.finishedAt == finishedAt)&&(identical(other.bytesDone, bytesDone) || other.bytesDone == bytesDone)&&(identical(other.state, state) || other.state == state)&&(identical(other.queuePosition, queuePosition) || other.queuePosition == queuePosition)&&(identical(other.conflict, conflict) || other.conflict == conflict));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id,direction,serverId,share,remotePath,fileName,createdAt,localTarget,totalBytes,remoteModified,failure,startedAt,finishedAt,bytesDone,state,queuePosition,conflict);
}

@override
String toString() {
    return 'TransferItem(id: $id, direction: $direction, serverId: $serverId, share: $share, remotePath: $remotePath, fileName: $fileName, createdAt: $createdAt, localTarget: $localTarget, totalBytes: $totalBytes, remoteModified: $remoteModified, failure: $failure, startedAt: $startedAt, finishedAt: $finishedAt, bytesDone: $bytesDone, state: $state, queuePosition: $queuePosition, conflict: $conflict)';
}


}

/// @nodoc
abstract mixin class _$TransferItemCopyWith<$Res> implements $TransferItemCopyWith<$Res> {
  factory _$TransferItemCopyWith(_TransferItem value, $Res Function(_TransferItem) _then) = __$TransferItemCopyWithImpl;
@override @useResult
$Res call({
 String id, TransferDirection direction, String serverId, String share, String remotePath, String fileName, DateTime createdAt, String? localTarget, int? totalBytes, DateTime? remoteModified, SmbFailure? failure, DateTime? startedAt, DateTime? finishedAt, int bytesDone, TransferState state, int queuePosition, ConflictPolicy conflict
});




}
/// @nodoc
class __$TransferItemCopyWithImpl<$Res>
    implements _$TransferItemCopyWith<$Res> {
  __$TransferItemCopyWithImpl(this._self, this._then);

  final _TransferItem _self;
  final $Res Function(_TransferItem) _then;

/// Create a copy of TransferItem
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? direction = null,Object? serverId = null,Object? share = null,Object? remotePath = null,Object? fileName = null,Object? createdAt = null,Object? localTarget = freezed,Object? totalBytes = freezed,Object? remoteModified = freezed,Object? failure = freezed,Object? startedAt = freezed,Object? finishedAt = freezed,Object? bytesDone = null,Object? state = null,Object? queuePosition = null,Object? conflict = null,}) {
  return _then(_TransferItem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,direction: null == direction ? _self.direction : direction // ignore: cast_nullable_to_non_nullable
as TransferDirection,serverId: null == serverId ? _self.serverId : serverId // ignore: cast_nullable_to_non_nullable
as String,share: null == share ? _self.share : share // ignore: cast_nullable_to_non_nullable
as String,remotePath: null == remotePath ? _self.remotePath : remotePath // ignore: cast_nullable_to_non_nullable
as String,fileName: null == fileName ? _self.fileName : fileName // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,localTarget: freezed == localTarget ? _self.localTarget : localTarget // ignore: cast_nullable_to_non_nullable
as String?,totalBytes: freezed == totalBytes ? _self.totalBytes : totalBytes // ignore: cast_nullable_to_non_nullable
as int?,remoteModified: freezed == remoteModified ? _self.remoteModified : remoteModified // ignore: cast_nullable_to_non_nullable
as DateTime?,failure: freezed == failure ? _self.failure : failure // ignore: cast_nullable_to_non_nullable
as SmbFailure?,startedAt: freezed == startedAt ? _self.startedAt : startedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,finishedAt: freezed == finishedAt ? _self.finishedAt : finishedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,bytesDone: null == bytesDone ? _self.bytesDone : bytesDone // ignore: cast_nullable_to_non_nullable
as int,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as TransferState,queuePosition: null == queuePosition ? _self.queuePosition : queuePosition // ignore: cast_nullable_to_non_nullable
as int,conflict: null == conflict ? _self.conflict : conflict // ignore: cast_nullable_to_non_nullable
as ConflictPolicy,
  ));
}


}

// dart format on

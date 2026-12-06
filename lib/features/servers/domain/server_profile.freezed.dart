// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'server_profile.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ServerProfile {

 String get id; String get displayName; String get host; int get port; String? get domain; String? get username; bool get useGuest; String? get defaultShare; SmbDialect get minimumDialect; bool get signing; bool get encryption; bool get showAdministrativeShares; int get sortOrder;
/// Create a copy of ServerProfile
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ServerProfileCopyWith<ServerProfile> get copyWith => _$ServerProfileCopyWithImpl<ServerProfile>(this as ServerProfile, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ServerProfile;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ServerProfile&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.displayName, _this.displayName) || other.displayName == _this.displayName)&&(identical(other.host, _this.host) || other.host == _this.host)&&(identical(other.port, _this.port) || other.port == _this.port)&&(identical(other.domain, _this.domain) || other.domain == _this.domain)&&(identical(other.username, _this.username) || other.username == _this.username)&&(identical(other.useGuest, _this.useGuest) || other.useGuest == _this.useGuest)&&(identical(other.defaultShare, _this.defaultShare) || other.defaultShare == _this.defaultShare)&&(identical(other.minimumDialect, _this.minimumDialect) || other.minimumDialect == _this.minimumDialect)&&(identical(other.signing, _this.signing) || other.signing == _this.signing)&&(identical(other.encryption, _this.encryption) || other.encryption == _this.encryption)&&(identical(other.showAdministrativeShares, _this.showAdministrativeShares) || other.showAdministrativeShares == _this.showAdministrativeShares)&&(identical(other.sortOrder, _this.sortOrder) || other.sortOrder == _this.sortOrder));
}


@override
int get hashCode {
  final _this = this as ServerProfile;
  return Object.hash(runtimeType,_this.id,_this.displayName,_this.host,_this.port,_this.domain,_this.username,_this.useGuest,_this.defaultShare,_this.minimumDialect,_this.signing,_this.encryption,_this.showAdministrativeShares,_this.sortOrder);
}

@override
String toString() {
  final _this = this as ServerProfile;
  return 'ServerProfile(id: ${_this.id}, displayName: ${_this.displayName}, host: ${_this.host}, port: ${_this.port}, domain: ${_this.domain}, username: ${_this.username}, useGuest: ${_this.useGuest}, defaultShare: ${_this.defaultShare}, minimumDialect: ${_this.minimumDialect}, signing: ${_this.signing}, encryption: ${_this.encryption}, showAdministrativeShares: ${_this.showAdministrativeShares}, sortOrder: ${_this.sortOrder})';
}


}

/// @nodoc
abstract mixin class $ServerProfileCopyWith<$Res>  {
  factory $ServerProfileCopyWith(ServerProfile value, $Res Function(ServerProfile) _then) = _$ServerProfileCopyWithImpl;
@useResult
$Res call({
 String id, String displayName, String host, int port, String? domain, String? username, bool useGuest, String? defaultShare, SmbDialect minimumDialect, bool signing, bool encryption, bool showAdministrativeShares, int sortOrder
});




}
/// @nodoc
class _$ServerProfileCopyWithImpl<$Res>
    implements $ServerProfileCopyWith<$Res> {
  _$ServerProfileCopyWithImpl(this._self, this._then);

  final ServerProfile _self;
  final $Res Function(ServerProfile) _then;

/// Create a copy of ServerProfile
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? displayName = null,Object? host = null,Object? port = null,Object? domain = freezed,Object? username = freezed,Object? useGuest = null,Object? defaultShare = freezed,Object? minimumDialect = null,Object? signing = null,Object? encryption = null,Object? showAdministrativeShares = null,Object? sortOrder = null,}) {
  return _then(ServerProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,domain: freezed == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String?,username: freezed == username ? _self.username : username // ignore: cast_nullable_to_non_nullable
as String?,useGuest: null == useGuest ? _self.useGuest : useGuest // ignore: cast_nullable_to_non_nullable
as bool,defaultShare: freezed == defaultShare ? _self.defaultShare : defaultShare // ignore: cast_nullable_to_non_nullable
as String?,minimumDialect: null == minimumDialect ? _self.minimumDialect : minimumDialect // ignore: cast_nullable_to_non_nullable
as SmbDialect,signing: null == signing ? _self.signing : signing // ignore: cast_nullable_to_non_nullable
as bool,encryption: null == encryption ? _self.encryption : encryption // ignore: cast_nullable_to_non_nullable
as bool,showAdministrativeShares: null == showAdministrativeShares ? _self.showAdministrativeShares : showAdministrativeShares // ignore: cast_nullable_to_non_nullable
as bool,sortOrder: null == sortOrder ? _self.sortOrder : sortOrder // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ServerProfile].
extension ServerProfilePatterns on ServerProfile {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ServerProfile value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ServerProfile() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ServerProfile value)  $default,){
final _that = this;
switch (_that) {
case _ServerProfile():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ServerProfile value)?  $default,){
final _that = this;
switch (_that) {
case _ServerProfile() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String displayName,  String host,  int port,  String? domain,  String? username,  bool useGuest,  String? defaultShare,  SmbDialect minimumDialect,  bool signing,  bool encryption,  bool showAdministrativeShares,  int sortOrder)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ServerProfile() when $default != null:
return $default(_that.id,_that.displayName,_that.host,_that.port,_that.domain,_that.username,_that.useGuest,_that.defaultShare,_that.minimumDialect,_that.signing,_that.encryption,_that.showAdministrativeShares,_that.sortOrder);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String displayName,  String host,  int port,  String? domain,  String? username,  bool useGuest,  String? defaultShare,  SmbDialect minimumDialect,  bool signing,  bool encryption,  bool showAdministrativeShares,  int sortOrder)  $default,) {final _that = this;
switch (_that) {
case _ServerProfile():
return $default(_that.id,_that.displayName,_that.host,_that.port,_that.domain,_that.username,_that.useGuest,_that.defaultShare,_that.minimumDialect,_that.signing,_that.encryption,_that.showAdministrativeShares,_that.sortOrder);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String displayName,  String host,  int port,  String? domain,  String? username,  bool useGuest,  String? defaultShare,  SmbDialect minimumDialect,  bool signing,  bool encryption,  bool showAdministrativeShares,  int sortOrder)?  $default,) {final _that = this;
switch (_that) {
case _ServerProfile() when $default != null:
return $default(_that.id,_that.displayName,_that.host,_that.port,_that.domain,_that.username,_that.useGuest,_that.defaultShare,_that.minimumDialect,_that.signing,_that.encryption,_that.showAdministrativeShares,_that.sortOrder);case _:
  return null;

}
}

}

/// @nodoc


class _ServerProfile implements ServerProfile {
  const _ServerProfile({required this.id, required this.displayName, required this.host, this.port = SmbTarget.defaultPort, this.domain, this.username, this.useGuest = false, this.defaultShare, this.minimumDialect = SmbDialect.smb2, this.signing = true, this.encryption = false, this.showAdministrativeShares = false, this.sortOrder = 0});
  

@override final  String id;
@override final  String displayName;
@override final  String host;
@override@JsonKey() final  int port;
@override final  String? domain;
@override final  String? username;
@override@JsonKey() final  bool useGuest;
@override final  String? defaultShare;
@override@JsonKey() final  SmbDialect minimumDialect;
@override@JsonKey() final  bool signing;
@override@JsonKey() final  bool encryption;
@override@JsonKey() final  bool showAdministrativeShares;
@override@JsonKey() final  int sortOrder;

/// Create a copy of ServerProfile
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ServerProfileCopyWith<_ServerProfile> get copyWith => __$ServerProfileCopyWithImpl<_ServerProfile>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ServerProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.displayName, displayName) || other.displayName == displayName)&&(identical(other.host, host) || other.host == host)&&(identical(other.port, port) || other.port == port)&&(identical(other.domain, domain) || other.domain == domain)&&(identical(other.username, username) || other.username == username)&&(identical(other.useGuest, useGuest) || other.useGuest == useGuest)&&(identical(other.defaultShare, defaultShare) || other.defaultShare == defaultShare)&&(identical(other.minimumDialect, minimumDialect) || other.minimumDialect == minimumDialect)&&(identical(other.signing, signing) || other.signing == signing)&&(identical(other.encryption, encryption) || other.encryption == encryption)&&(identical(other.showAdministrativeShares, showAdministrativeShares) || other.showAdministrativeShares == showAdministrativeShares)&&(identical(other.sortOrder, sortOrder) || other.sortOrder == sortOrder));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id,displayName,host,port,domain,username,useGuest,defaultShare,minimumDialect,signing,encryption,showAdministrativeShares,sortOrder);
}

@override
String toString() {
    return 'ServerProfile(id: $id, displayName: $displayName, host: $host, port: $port, domain: $domain, username: $username, useGuest: $useGuest, defaultShare: $defaultShare, minimumDialect: $minimumDialect, signing: $signing, encryption: $encryption, showAdministrativeShares: $showAdministrativeShares, sortOrder: $sortOrder)';
}


}

/// @nodoc
abstract mixin class _$ServerProfileCopyWith<$Res> implements $ServerProfileCopyWith<$Res> {
  factory _$ServerProfileCopyWith(_ServerProfile value, $Res Function(_ServerProfile) _then) = __$ServerProfileCopyWithImpl;
@override @useResult
$Res call({
 String id, String displayName, String host, int port, String? domain, String? username, bool useGuest, String? defaultShare, SmbDialect minimumDialect, bool signing, bool encryption, bool showAdministrativeShares, int sortOrder
});




}
/// @nodoc
class __$ServerProfileCopyWithImpl<$Res>
    implements _$ServerProfileCopyWith<$Res> {
  __$ServerProfileCopyWithImpl(this._self, this._then);

  final _ServerProfile _self;
  final $Res Function(_ServerProfile) _then;

/// Create a copy of ServerProfile
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? displayName = null,Object? host = null,Object? port = null,Object? domain = freezed,Object? username = freezed,Object? useGuest = null,Object? defaultShare = freezed,Object? minimumDialect = null,Object? signing = null,Object? encryption = null,Object? showAdministrativeShares = null,Object? sortOrder = null,}) {
  return _then(_ServerProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,host: null == host ? _self.host : host // ignore: cast_nullable_to_non_nullable
as String,port: null == port ? _self.port : port // ignore: cast_nullable_to_non_nullable
as int,domain: freezed == domain ? _self.domain : domain // ignore: cast_nullable_to_non_nullable
as String?,username: freezed == username ? _self.username : username // ignore: cast_nullable_to_non_nullable
as String?,useGuest: null == useGuest ? _self.useGuest : useGuest // ignore: cast_nullable_to_non_nullable
as bool,defaultShare: freezed == defaultShare ? _self.defaultShare : defaultShare // ignore: cast_nullable_to_non_nullable
as String?,minimumDialect: null == minimumDialect ? _self.minimumDialect : minimumDialect // ignore: cast_nullable_to_non_nullable
as SmbDialect,signing: null == signing ? _self.signing : signing // ignore: cast_nullable_to_non_nullable
as bool,encryption: null == encryption ? _self.encryption : encryption // ignore: cast_nullable_to_non_nullable
as bool,showAdministrativeShares: null == showAdministrativeShares ? _self.showAdministrativeShares : showAdministrativeShares // ignore: cast_nullable_to_non_nullable
as bool,sortOrder: null == sortOrder ? _self.sortOrder : sortOrder // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on

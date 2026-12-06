// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ServerRowsTable extends ServerRows
    with TableInfo<$ServerRowsTable, ServerRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ServerRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _hostMeta = const VerificationMeta('host');
  @override
  late final GeneratedColumn<String> host = GeneratedColumn<String>(
    'host',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _portMeta = const VerificationMeta('port');
  @override
  late final GeneratedColumn<int> port = GeneratedColumn<int>(
    'port',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(SmbTarget.defaultPort),
  );
  static const VerificationMeta _domainMeta = const VerificationMeta('domain');
  @override
  late final GeneratedColumn<String> domain = GeneratedColumn<String>(
    'domain',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _usernameMeta = const VerificationMeta(
    'username',
  );
  @override
  late final GeneratedColumn<String> username = GeneratedColumn<String>(
    'username',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _useGuestMeta = const VerificationMeta(
    'useGuest',
  );
  @override
  late final GeneratedColumn<bool> useGuest = GeneratedColumn<bool>(
    'use_guest',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("use_guest" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _defaultShareMeta = const VerificationMeta(
    'defaultShare',
  );
  @override
  late final GeneratedColumn<String> defaultShare = GeneratedColumn<String>(
    'default_share',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _minimumDialectMeta = const VerificationMeta(
    'minimumDialect',
  );
  @override
  late final GeneratedColumn<String> minimumDialect = GeneratedColumn<String>(
    'minimum_dialect',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: Constant(SmbDialect.smb2.wireName),
  );
  static const VerificationMeta _signingMeta = const VerificationMeta(
    'signing',
  );
  @override
  late final GeneratedColumn<bool> signing = GeneratedColumn<bool>(
    'signing',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("signing" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _encryptionMeta = const VerificationMeta(
    'encryption',
  );
  @override
  late final GeneratedColumn<bool> encryption = GeneratedColumn<bool>(
    'encryption',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("encryption" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _showAdministrativeSharesMeta =
      const VerificationMeta('showAdministrativeShares');
  @override
  late final GeneratedColumn<bool> showAdministrativeShares =
      GeneratedColumn<bool>(
        'show_administrative_shares',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("show_administrative_shares" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    displayName,
    host,
    port,
    domain,
    username,
    useGuest,
    defaultShare,
    minimumDialect,
    signing,
    encryption,
    showAdministrativeShares,
    sortOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'server_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ServerRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    }
    if (data.containsKey('host')) {
      context.handle(
        _hostMeta,
        host.isAcceptableOrUnknown(data['host']!, _hostMeta),
      );
    } else if (isInserting) {
      context.missing(_hostMeta);
    }
    if (data.containsKey('port')) {
      context.handle(
        _portMeta,
        port.isAcceptableOrUnknown(data['port']!, _portMeta),
      );
    }
    if (data.containsKey('domain')) {
      context.handle(
        _domainMeta,
        domain.isAcceptableOrUnknown(data['domain']!, _domainMeta),
      );
    }
    if (data.containsKey('username')) {
      context.handle(
        _usernameMeta,
        username.isAcceptableOrUnknown(data['username']!, _usernameMeta),
      );
    }
    if (data.containsKey('use_guest')) {
      context.handle(
        _useGuestMeta,
        useGuest.isAcceptableOrUnknown(data['use_guest']!, _useGuestMeta),
      );
    }
    if (data.containsKey('default_share')) {
      context.handle(
        _defaultShareMeta,
        defaultShare.isAcceptableOrUnknown(
          data['default_share']!,
          _defaultShareMeta,
        ),
      );
    }
    if (data.containsKey('minimum_dialect')) {
      context.handle(
        _minimumDialectMeta,
        minimumDialect.isAcceptableOrUnknown(
          data['minimum_dialect']!,
          _minimumDialectMeta,
        ),
      );
    }
    if (data.containsKey('signing')) {
      context.handle(
        _signingMeta,
        signing.isAcceptableOrUnknown(data['signing']!, _signingMeta),
      );
    }
    if (data.containsKey('encryption')) {
      context.handle(
        _encryptionMeta,
        encryption.isAcceptableOrUnknown(data['encryption']!, _encryptionMeta),
      );
    }
    if (data.containsKey('show_administrative_shares')) {
      context.handle(
        _showAdministrativeSharesMeta,
        showAdministrativeShares.isAcceptableOrUnknown(
          data['show_administrative_shares']!,
          _showAdministrativeSharesMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ServerRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ServerRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      host: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}host'],
      )!,
      port: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}port'],
      )!,
      domain: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}domain'],
      ),
      username: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}username'],
      ),
      useGuest: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}use_guest'],
      )!,
      defaultShare: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}default_share'],
      ),
      minimumDialect: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}minimum_dialect'],
      )!,
      signing: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}signing'],
      )!,
      encryption: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}encryption'],
      )!,
      showAdministrativeShares: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_administrative_shares'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $ServerRowsTable createAlias(String alias) {
    return $ServerRowsTable(attachedDatabase, alias);
  }
}

class ServerRow extends DataClass implements Insertable<ServerRow> {
  /// A stable identifier, also the secure-storage key for the password.
  ///
  /// Deliberately not an auto-increment integer. The id is the name of a
  /// Keystore entry, so it has to survive export, re-import and any future
  /// re-numbering of rows; a row id that a database could reassign would
  /// eventually point at someone else's password.
  final String id;

  /// The user's label for this server.
  final String displayName;

  /// Hostname, `.local` name, or IPv4/IPv6 literal.
  final String host;

  /// TCP port; 445 unless the user changed it.
  final int port;

  /// NTLM domain or workgroup, when the server wants one.
  final String? domain;

  /// The account to authenticate as. Null for a guest profile.
  final String? username;

  /// Whether to connect anonymously.
  final bool useGuest;

  /// The share to open on connecting, when the user named one.
  final String? defaultShare;

  /// The lowest SMB dialect this profile will accept, by [SmbDialect.wireName].
  ///
  /// Stored as the wire name rather than the enum's index, because an index is
  /// a promise about declaration order that a later edit would quietly break.
  final String minimumDialect;

  /// Whether to require SMB signing. On by default, per section 5.
  final bool signing;

  /// Whether to require SMB3 encryption.
  final bool encryption;

  /// Whether to show `$` administrative shares in the share list.
  final bool showAdministrativeShares;

  /// The user's chosen position in the list.
  final int sortOrder;
  const ServerRow({
    required this.id,
    required this.displayName,
    required this.host,
    required this.port,
    this.domain,
    this.username,
    required this.useGuest,
    this.defaultShare,
    required this.minimumDialect,
    required this.signing,
    required this.encryption,
    required this.showAdministrativeShares,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['display_name'] = Variable<String>(displayName);
    map['host'] = Variable<String>(host);
    map['port'] = Variable<int>(port);
    if (!nullToAbsent || domain != null) {
      map['domain'] = Variable<String>(domain);
    }
    if (!nullToAbsent || username != null) {
      map['username'] = Variable<String>(username);
    }
    map['use_guest'] = Variable<bool>(useGuest);
    if (!nullToAbsent || defaultShare != null) {
      map['default_share'] = Variable<String>(defaultShare);
    }
    map['minimum_dialect'] = Variable<String>(minimumDialect);
    map['signing'] = Variable<bool>(signing);
    map['encryption'] = Variable<bool>(encryption);
    map['show_administrative_shares'] = Variable<bool>(
      showAdministrativeShares,
    );
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  ServerRowsCompanion toCompanion(bool nullToAbsent) {
    return ServerRowsCompanion(
      id: Value(id),
      displayName: Value(displayName),
      host: Value(host),
      port: Value(port),
      domain: domain == null && nullToAbsent
          ? const Value.absent()
          : Value(domain),
      username: username == null && nullToAbsent
          ? const Value.absent()
          : Value(username),
      useGuest: Value(useGuest),
      defaultShare: defaultShare == null && nullToAbsent
          ? const Value.absent()
          : Value(defaultShare),
      minimumDialect: Value(minimumDialect),
      signing: Value(signing),
      encryption: Value(encryption),
      showAdministrativeShares: Value(showAdministrativeShares),
      sortOrder: Value(sortOrder),
    );
  }

  factory ServerRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ServerRow(
      id: serializer.fromJson<String>(json['id']),
      displayName: serializer.fromJson<String>(json['displayName']),
      host: serializer.fromJson<String>(json['host']),
      port: serializer.fromJson<int>(json['port']),
      domain: serializer.fromJson<String?>(json['domain']),
      username: serializer.fromJson<String?>(json['username']),
      useGuest: serializer.fromJson<bool>(json['useGuest']),
      defaultShare: serializer.fromJson<String?>(json['defaultShare']),
      minimumDialect: serializer.fromJson<String>(json['minimumDialect']),
      signing: serializer.fromJson<bool>(json['signing']),
      encryption: serializer.fromJson<bool>(json['encryption']),
      showAdministrativeShares: serializer.fromJson<bool>(
        json['showAdministrativeShares'],
      ),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'displayName': serializer.toJson<String>(displayName),
      'host': serializer.toJson<String>(host),
      'port': serializer.toJson<int>(port),
      'domain': serializer.toJson<String?>(domain),
      'username': serializer.toJson<String?>(username),
      'useGuest': serializer.toJson<bool>(useGuest),
      'defaultShare': serializer.toJson<String?>(defaultShare),
      'minimumDialect': serializer.toJson<String>(minimumDialect),
      'signing': serializer.toJson<bool>(signing),
      'encryption': serializer.toJson<bool>(encryption),
      'showAdministrativeShares': serializer.toJson<bool>(
        showAdministrativeShares,
      ),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  ServerRow copyWith({
    String? id,
    String? displayName,
    String? host,
    int? port,
    Value<String?> domain = const Value.absent(),
    Value<String?> username = const Value.absent(),
    bool? useGuest,
    Value<String?> defaultShare = const Value.absent(),
    String? minimumDialect,
    bool? signing,
    bool? encryption,
    bool? showAdministrativeShares,
    int? sortOrder,
  }) => ServerRow(
    id: id ?? this.id,
    displayName: displayName ?? this.displayName,
    host: host ?? this.host,
    port: port ?? this.port,
    domain: domain.present ? domain.value : this.domain,
    username: username.present ? username.value : this.username,
    useGuest: useGuest ?? this.useGuest,
    defaultShare: defaultShare.present ? defaultShare.value : this.defaultShare,
    minimumDialect: minimumDialect ?? this.minimumDialect,
    signing: signing ?? this.signing,
    encryption: encryption ?? this.encryption,
    showAdministrativeShares:
        showAdministrativeShares ?? this.showAdministrativeShares,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  ServerRow copyWithCompanion(ServerRowsCompanion data) {
    return ServerRow(
      id: data.id.present ? data.id.value : this.id,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      host: data.host.present ? data.host.value : this.host,
      port: data.port.present ? data.port.value : this.port,
      domain: data.domain.present ? data.domain.value : this.domain,
      username: data.username.present ? data.username.value : this.username,
      useGuest: data.useGuest.present ? data.useGuest.value : this.useGuest,
      defaultShare: data.defaultShare.present
          ? data.defaultShare.value
          : this.defaultShare,
      minimumDialect: data.minimumDialect.present
          ? data.minimumDialect.value
          : this.minimumDialect,
      signing: data.signing.present ? data.signing.value : this.signing,
      encryption: data.encryption.present
          ? data.encryption.value
          : this.encryption,
      showAdministrativeShares: data.showAdministrativeShares.present
          ? data.showAdministrativeShares.value
          : this.showAdministrativeShares,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ServerRow(')
          ..write('id: $id, ')
          ..write('displayName: $displayName, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('domain: $domain, ')
          ..write('username: $username, ')
          ..write('useGuest: $useGuest, ')
          ..write('defaultShare: $defaultShare, ')
          ..write('minimumDialect: $minimumDialect, ')
          ..write('signing: $signing, ')
          ..write('encryption: $encryption, ')
          ..write('showAdministrativeShares: $showAdministrativeShares, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    displayName,
    host,
    port,
    domain,
    username,
    useGuest,
    defaultShare,
    minimumDialect,
    signing,
    encryption,
    showAdministrativeShares,
    sortOrder,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ServerRow &&
          other.id == this.id &&
          other.displayName == this.displayName &&
          other.host == this.host &&
          other.port == this.port &&
          other.domain == this.domain &&
          other.username == this.username &&
          other.useGuest == this.useGuest &&
          other.defaultShare == this.defaultShare &&
          other.minimumDialect == this.minimumDialect &&
          other.signing == this.signing &&
          other.encryption == this.encryption &&
          other.showAdministrativeShares == this.showAdministrativeShares &&
          other.sortOrder == this.sortOrder);
}

class ServerRowsCompanion extends UpdateCompanion<ServerRow> {
  final Value<String> id;
  final Value<String> displayName;
  final Value<String> host;
  final Value<int> port;
  final Value<String?> domain;
  final Value<String?> username;
  final Value<bool> useGuest;
  final Value<String?> defaultShare;
  final Value<String> minimumDialect;
  final Value<bool> signing;
  final Value<bool> encryption;
  final Value<bool> showAdministrativeShares;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const ServerRowsCompanion({
    this.id = const Value.absent(),
    this.displayName = const Value.absent(),
    this.host = const Value.absent(),
    this.port = const Value.absent(),
    this.domain = const Value.absent(),
    this.username = const Value.absent(),
    this.useGuest = const Value.absent(),
    this.defaultShare = const Value.absent(),
    this.minimumDialect = const Value.absent(),
    this.signing = const Value.absent(),
    this.encryption = const Value.absent(),
    this.showAdministrativeShares = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ServerRowsCompanion.insert({
    required String id,
    this.displayName = const Value.absent(),
    required String host,
    this.port = const Value.absent(),
    this.domain = const Value.absent(),
    this.username = const Value.absent(),
    this.useGuest = const Value.absent(),
    this.defaultShare = const Value.absent(),
    this.minimumDialect = const Value.absent(),
    this.signing = const Value.absent(),
    this.encryption = const Value.absent(),
    this.showAdministrativeShares = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       host = Value(host);
  static Insertable<ServerRow> custom({
    Expression<String>? id,
    Expression<String>? displayName,
    Expression<String>? host,
    Expression<int>? port,
    Expression<String>? domain,
    Expression<String>? username,
    Expression<bool>? useGuest,
    Expression<String>? defaultShare,
    Expression<String>? minimumDialect,
    Expression<bool>? signing,
    Expression<bool>? encryption,
    Expression<bool>? showAdministrativeShares,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (displayName != null) 'display_name': displayName,
      if (host != null) 'host': host,
      if (port != null) 'port': port,
      if (domain != null) 'domain': domain,
      if (username != null) 'username': username,
      if (useGuest != null) 'use_guest': useGuest,
      if (defaultShare != null) 'default_share': defaultShare,
      if (minimumDialect != null) 'minimum_dialect': minimumDialect,
      if (signing != null) 'signing': signing,
      if (encryption != null) 'encryption': encryption,
      if (showAdministrativeShares != null)
        'show_administrative_shares': showAdministrativeShares,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ServerRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? displayName,
    Value<String>? host,
    Value<int>? port,
    Value<String?>? domain,
    Value<String?>? username,
    Value<bool>? useGuest,
    Value<String?>? defaultShare,
    Value<String>? minimumDialect,
    Value<bool>? signing,
    Value<bool>? encryption,
    Value<bool>? showAdministrativeShares,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return ServerRowsCompanion(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      host: host ?? this.host,
      port: port ?? this.port,
      domain: domain ?? this.domain,
      username: username ?? this.username,
      useGuest: useGuest ?? this.useGuest,
      defaultShare: defaultShare ?? this.defaultShare,
      minimumDialect: minimumDialect ?? this.minimumDialect,
      signing: signing ?? this.signing,
      encryption: encryption ?? this.encryption,
      showAdministrativeShares:
          showAdministrativeShares ?? this.showAdministrativeShares,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (host.present) {
      map['host'] = Variable<String>(host.value);
    }
    if (port.present) {
      map['port'] = Variable<int>(port.value);
    }
    if (domain.present) {
      map['domain'] = Variable<String>(domain.value);
    }
    if (username.present) {
      map['username'] = Variable<String>(username.value);
    }
    if (useGuest.present) {
      map['use_guest'] = Variable<bool>(useGuest.value);
    }
    if (defaultShare.present) {
      map['default_share'] = Variable<String>(defaultShare.value);
    }
    if (minimumDialect.present) {
      map['minimum_dialect'] = Variable<String>(minimumDialect.value);
    }
    if (signing.present) {
      map['signing'] = Variable<bool>(signing.value);
    }
    if (encryption.present) {
      map['encryption'] = Variable<bool>(encryption.value);
    }
    if (showAdministrativeShares.present) {
      map['show_administrative_shares'] = Variable<bool>(
        showAdministrativeShares.value,
      );
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ServerRowsCompanion(')
          ..write('id: $id, ')
          ..write('displayName: $displayName, ')
          ..write('host: $host, ')
          ..write('port: $port, ')
          ..write('domain: $domain, ')
          ..write('username: $username, ')
          ..write('useGuest: $useGuest, ')
          ..write('defaultShare: $defaultShare, ')
          ..write('minimumDialect: $minimumDialect, ')
          ..write('signing: $signing, ')
          ..write('encryption: $encryption, ')
          ..write('showAdministrativeShares: $showAdministrativeShares, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ServerRowsTable serverRows = $ServerRowsTable(this);
  late final Index serverRowsSortOrder = Index(
    'server_rows_sort_order',
    'CREATE INDEX server_rows_sort_order ON server_rows (sort_order)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    serverRows,
    serverRowsSortOrder,
  ];
}

typedef $$ServerRowsTableCreateCompanionBuilder = ServerRowsCompanion Function({
  required String id,
  Value<String> displayName,
  required String host,
  Value<int> port,
  Value<String?> domain,
  Value<String?> username,
  Value<bool> useGuest,
  Value<String?> defaultShare,
  Value<String> minimumDialect,
  Value<bool> signing,
  Value<bool> encryption,
  Value<bool> showAdministrativeShares,
  Value<int> sortOrder,
  Value<int> rowid,
});
typedef $$ServerRowsTableUpdateCompanionBuilder = ServerRowsCompanion Function({
  Value<String> id,
  Value<String> displayName,
  Value<String> host,
  Value<int> port,
  Value<String?> domain,
  Value<String?> username,
  Value<bool> useGuest,
  Value<String?> defaultShare,
  Value<String> minimumDialect,
  Value<bool> signing,
  Value<bool> encryption,
  Value<bool> showAdministrativeShares,
  Value<int> sortOrder,
  Value<int> rowid,
});

class $$ServerRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ServerRowsTable> {
  $$ServerRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get host => $composableBuilder(
    column: $table.host,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get port => $composableBuilder(
    column: $table.port,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get domain => $composableBuilder(
    column: $table.domain,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get username => $composableBuilder(
    column: $table.username,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get useGuest => $composableBuilder(
    column: $table.useGuest,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get defaultShare => $composableBuilder(
    column: $table.defaultShare,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get minimumDialect => $composableBuilder(
    column: $table.minimumDialect,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get signing => $composableBuilder(
    column: $table.signing,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get encryption => $composableBuilder(
    column: $table.encryption,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get showAdministrativeShares => $composableBuilder(
    column: $table.showAdministrativeShares,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ServerRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ServerRowsTable> {
  $$ServerRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get host => $composableBuilder(
    column: $table.host,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get port => $composableBuilder(
    column: $table.port,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get domain => $composableBuilder(
    column: $table.domain,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get username => $composableBuilder(
    column: $table.username,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get useGuest => $composableBuilder(
    column: $table.useGuest,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get defaultShare => $composableBuilder(
    column: $table.defaultShare,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get minimumDialect => $composableBuilder(
    column: $table.minimumDialect,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get signing => $composableBuilder(
    column: $table.signing,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get encryption => $composableBuilder(
    column: $table.encryption,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get showAdministrativeShares => $composableBuilder(
    column: $table.showAdministrativeShares,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ServerRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ServerRowsTable> {
  $$ServerRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get host =>
      $composableBuilder(column: $table.host, builder: (column) => column);

  GeneratedColumn<int> get port =>
      $composableBuilder(column: $table.port, builder: (column) => column);

  GeneratedColumn<String> get domain =>
      $composableBuilder(column: $table.domain, builder: (column) => column);

  GeneratedColumn<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<bool> get useGuest =>
      $composableBuilder(column: $table.useGuest, builder: (column) => column);

  GeneratedColumn<String> get defaultShare => $composableBuilder(
    column: $table.defaultShare,
    builder: (column) => column,
  );

  GeneratedColumn<String> get minimumDialect => $composableBuilder(
    column: $table.minimumDialect,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get signing =>
      $composableBuilder(column: $table.signing, builder: (column) => column);

  GeneratedColumn<bool> get encryption => $composableBuilder(
    column: $table.encryption,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get showAdministrativeShares => $composableBuilder(
    column: $table.showAdministrativeShares,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);
}

class $$ServerRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ServerRowsTable,
          ServerRow,
          $$ServerRowsTableFilterComposer,
          $$ServerRowsTableOrderingComposer,
          $$ServerRowsTableAnnotationComposer,
          $$ServerRowsTableCreateCompanionBuilder,
          $$ServerRowsTableUpdateCompanionBuilder,
          (
            ServerRow,
            BaseReferences<_$AppDatabase, $ServerRowsTable, ServerRow>,
          ),
          ServerRow,
          PrefetchHooks Function()
        > {
  $$ServerRowsTableTableManager(_$AppDatabase db, $ServerRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ServerRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ServerRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ServerRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<String> host = const Value.absent(),
                Value<int> port = const Value.absent(),
                Value<String?> domain = const Value.absent(),
                Value<String?> username = const Value.absent(),
                Value<bool> useGuest = const Value.absent(),
                Value<String?> defaultShare = const Value.absent(),
                Value<String> minimumDialect = const Value.absent(),
                Value<bool> signing = const Value.absent(),
                Value<bool> encryption = const Value.absent(),
                Value<bool> showAdministrativeShares = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ServerRowsCompanion(
                id: id,
                displayName: displayName,
                host: host,
                port: port,
                domain: domain,
                username: username,
                useGuest: useGuest,
                defaultShare: defaultShare,
                minimumDialect: minimumDialect,
                signing: signing,
                encryption: encryption,
                showAdministrativeShares: showAdministrativeShares,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> displayName = const Value.absent(),
                required String host,
                Value<int> port = const Value.absent(),
                Value<String?> domain = const Value.absent(),
                Value<String?> username = const Value.absent(),
                Value<bool> useGuest = const Value.absent(),
                Value<String?> defaultShare = const Value.absent(),
                Value<String> minimumDialect = const Value.absent(),
                Value<bool> signing = const Value.absent(),
                Value<bool> encryption = const Value.absent(),
                Value<bool> showAdministrativeShares = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ServerRowsCompanion.insert(
                id: id,
                displayName: displayName,
                host: host,
                port: port,
                domain: domain,
                username: username,
                useGuest: useGuest,
                defaultShare: defaultShare,
                minimumDialect: minimumDialect,
                signing: signing,
                encryption: encryption,
                showAdministrativeShares: showAdministrativeShares,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ServerRowsTable, ServerRow>(table),
                  BaseReferences<_$AppDatabase, $ServerRowsTable, ServerRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ServerRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ServerRowsTable,
      ServerRow,
      $$ServerRowsTableFilterComposer,
      $$ServerRowsTableOrderingComposer,
      $$ServerRowsTableAnnotationComposer,
      $$ServerRowsTableCreateCompanionBuilder,
      $$ServerRowsTableUpdateCompanionBuilder,
      (ServerRow, BaseReferences<_$AppDatabase, $ServerRowsTable, ServerRow>),
      ServerRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ServerRowsTableTableManager get serverRows =>
      $$ServerRowsTableTableManager(_db, _db.serverRows);
}

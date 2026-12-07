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

class $TransferRowsTable extends TransferRows
    with TableInfo<$TransferRowsTable, TransferRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransferRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta(
    'direction',
  );
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<String> serverId = GeneratedColumn<String>(
    'server_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES server_rows (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _shareMeta = const VerificationMeta('share');
  @override
  late final GeneratedColumn<String> share = GeneratedColumn<String>(
    'share',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remotePathMeta = const VerificationMeta(
    'remotePath',
  );
  @override
  late final GeneratedColumn<String> remotePath = GeneratedColumn<String>(
    'remote_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _localTargetMeta = const VerificationMeta(
    'localTarget',
  );
  @override
  late final GeneratedColumn<String> localTarget = GeneratedColumn<String>(
    'local_target',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fileNameMeta = const VerificationMeta(
    'fileName',
  );
  @override
  late final GeneratedColumn<String> fileName = GeneratedColumn<String>(
    'file_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _totalBytesMeta = const VerificationMeta(
    'totalBytes',
  );
  @override
  late final GeneratedColumn<int> totalBytes = GeneratedColumn<int>(
    'total_bytes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _remoteModifiedMeta = const VerificationMeta(
    'remoteModified',
  );
  @override
  late final GeneratedColumn<DateTime> remoteModified =
      GeneratedColumn<DateTime>(
        'remote_modified',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _bytesDoneMeta = const VerificationMeta(
    'bytesDone',
  );
  @override
  late final GeneratedColumn<int> bytesDone = GeneratedColumn<int>(
    'bytes_done',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: Constant(TransferState.queued.wireName),
  );
  static const VerificationMeta _failureKindMeta = const VerificationMeta(
    'failureKind',
  );
  @override
  late final GeneratedColumn<String> failureKind = GeneratedColumn<String>(
    'failure_kind',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _failureNtStatusMeta = const VerificationMeta(
    'failureNtStatus',
  );
  @override
  late final GeneratedColumn<String> failureNtStatus = GeneratedColumn<String>(
    'failure_nt_status',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _failureDetailMeta = const VerificationMeta(
    'failureDetail',
  );
  @override
  late final GeneratedColumn<String> failureDetail = GeneratedColumn<String>(
    'failure_detail',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _queuePositionMeta = const VerificationMeta(
    'queuePosition',
  );
  @override
  late final GeneratedColumn<int> queuePosition = GeneratedColumn<int>(
    'queue_position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _conflictMeta = const VerificationMeta(
    'conflict',
  );
  @override
  late final GeneratedColumn<String> conflict = GeneratedColumn<String>(
    'conflict',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('fail'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<DateTime> startedAt = GeneratedColumn<DateTime>(
    'started_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _finishedAtMeta = const VerificationMeta(
    'finishedAt',
  );
  @override
  late final GeneratedColumn<DateTime> finishedAt = GeneratedColumn<DateTime>(
    'finished_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    direction,
    serverId,
    share,
    remotePath,
    localTarget,
    fileName,
    totalBytes,
    remoteModified,
    bytesDone,
    state,
    failureKind,
    failureNtStatus,
    failureDetail,
    queuePosition,
    conflict,
    createdAt,
    startedAt,
    finishedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transfer_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransferRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    } else if (isInserting) {
      context.missing(_serverIdMeta);
    }
    if (data.containsKey('share')) {
      context.handle(
        _shareMeta,
        share.isAcceptableOrUnknown(data['share']!, _shareMeta),
      );
    } else if (isInserting) {
      context.missing(_shareMeta);
    }
    if (data.containsKey('remote_path')) {
      context.handle(
        _remotePathMeta,
        remotePath.isAcceptableOrUnknown(data['remote_path']!, _remotePathMeta),
      );
    } else if (isInserting) {
      context.missing(_remotePathMeta);
    }
    if (data.containsKey('local_target')) {
      context.handle(
        _localTargetMeta,
        localTarget.isAcceptableOrUnknown(
          data['local_target']!,
          _localTargetMeta,
        ),
      );
    }
    if (data.containsKey('file_name')) {
      context.handle(
        _fileNameMeta,
        fileName.isAcceptableOrUnknown(data['file_name']!, _fileNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fileNameMeta);
    }
    if (data.containsKey('total_bytes')) {
      context.handle(
        _totalBytesMeta,
        totalBytes.isAcceptableOrUnknown(data['total_bytes']!, _totalBytesMeta),
      );
    }
    if (data.containsKey('remote_modified')) {
      context.handle(
        _remoteModifiedMeta,
        remoteModified.isAcceptableOrUnknown(
          data['remote_modified']!,
          _remoteModifiedMeta,
        ),
      );
    }
    if (data.containsKey('bytes_done')) {
      context.handle(
        _bytesDoneMeta,
        bytesDone.isAcceptableOrUnknown(data['bytes_done']!, _bytesDoneMeta),
      );
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    }
    if (data.containsKey('failure_kind')) {
      context.handle(
        _failureKindMeta,
        failureKind.isAcceptableOrUnknown(
          data['failure_kind']!,
          _failureKindMeta,
        ),
      );
    }
    if (data.containsKey('failure_nt_status')) {
      context.handle(
        _failureNtStatusMeta,
        failureNtStatus.isAcceptableOrUnknown(
          data['failure_nt_status']!,
          _failureNtStatusMeta,
        ),
      );
    }
    if (data.containsKey('failure_detail')) {
      context.handle(
        _failureDetailMeta,
        failureDetail.isAcceptableOrUnknown(
          data['failure_detail']!,
          _failureDetailMeta,
        ),
      );
    }
    if (data.containsKey('queue_position')) {
      context.handle(
        _queuePositionMeta,
        queuePosition.isAcceptableOrUnknown(
          data['queue_position']!,
          _queuePositionMeta,
        ),
      );
    }
    if (data.containsKey('conflict')) {
      context.handle(
        _conflictMeta,
        conflict.isAcceptableOrUnknown(data['conflict']!, _conflictMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('started_at')) {
      context.handle(
        _startedAtMeta,
        startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta),
      );
    }
    if (data.containsKey('finished_at')) {
      context.handle(
        _finishedAtMeta,
        finishedAt.isAcceptableOrUnknown(data['finished_at']!, _finishedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TransferRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransferRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_id'],
      )!,
      share: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}share'],
      )!,
      remotePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_path'],
      )!,
      localTarget: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_target'],
      ),
      fileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_name'],
      )!,
      totalBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_bytes'],
      ),
      remoteModified: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}remote_modified'],
      ),
      bytesDone: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}bytes_done'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      failureKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure_kind'],
      ),
      failureNtStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure_nt_status'],
      ),
      failureDetail: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure_detail'],
      ),
      queuePosition: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}queue_position'],
      )!,
      conflict: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conflict'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}started_at'],
      ),
      finishedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}finished_at'],
      ),
    );
  }

  @override
  $TransferRowsTable createAlias(String alias) {
    return $TransferRowsTable(attachedDatabase, alias);
  }
}

class TransferRow extends DataClass implements Insertable<TransferRow> {
  /// A random identifier, generated when the item is enqueued.
  final String id;

  /// `download` or `upload`, by [TransferDirection.wireName].
  final String direction;

  /// The server this transfer belongs to.
  ///
  /// A real foreign key, so deleting a server cannot leave transfers
  /// pointing at credentials and a host that no longer exist. `PRAGMA
  /// foreign_keys` is set on every open for exactly this.
  final String serverId;

  /// The share the remote path lives in.
  final String share;

  /// The path within [share], with no leading separator.
  final String remotePath;

  /// Where the finished bytes go.
  ///
  /// A filesystem path on iOS, and on Android either a path or the
  /// `content://` URI that MediaStore or SAF handed back. Null until the
  /// destination has been resolved.
  final String? localTarget;

  /// The name the finished file should have.
  final String fileName;

  /// The remote size in bytes, or null before the file has been stat'ed.
  ///
  /// 64-bit, because section 4.3's acceptance test is a 5 GB file and
  /// SQLite's INTEGER is already 64-bit.
  final int? totalBytes;

  /// The remote file's last-modified time, in UTC.
  ///
  /// Stored with the size because the pair is what validates a resume: if
  /// either moved while the app was dead, the partial bytes describe a file
  /// that no longer exists and the transfer restarts.
  final DateTime? remoteModified;

  /// How many bytes have been transferred and flushed.
  ///
  /// Only ever advanced after the bytes are on disk. A count ahead of the
  /// file would resume from an offset whose bytes were never written, and
  /// produce a corrupt file that passes a size check.
  final int bytesDone;

  /// The state, by [TransferState.wireName].
  final String state;

  /// The failure kind, by `SmbFailureKind.name`, when the item failed.
  ///
  /// The kind and not the message. `FailureMessages` turns a kind into words
  /// in the user's language at display time, so persisting the message would
  /// store English text and then show it to an Italian user -- a queue that
  /// changes language depending on when each item failed.
  final String? failureKind;

  /// The NT status the server returned, when it gave one.
  final String? failureNtStatus;

  /// Any extra detail worth keeping for a bug report. Already redacted.
  final String? failureDetail;

  /// The user's position in the queue; lower runs first.
  final int queuePosition;

  /// `ConflictPolicy.wireName`: what to do if an upload's target exists.
  ///
  /// Stored because the user answers the conflict dialog once and the upload
  /// it applies to may not start for minutes, or until after a restart.
  /// Defaults to `fail`, which is how a collision is reported back rather
  /// than guessed at.
  final String conflict;

  /// When the item was enqueued.
  final DateTime createdAt;

  /// When it first began moving bytes.
  final DateTime? startedAt;

  /// When it reached a terminal state.
  final DateTime? finishedAt;
  const TransferRow({
    required this.id,
    required this.direction,
    required this.serverId,
    required this.share,
    required this.remotePath,
    this.localTarget,
    required this.fileName,
    this.totalBytes,
    this.remoteModified,
    required this.bytesDone,
    required this.state,
    this.failureKind,
    this.failureNtStatus,
    this.failureDetail,
    required this.queuePosition,
    required this.conflict,
    required this.createdAt,
    this.startedAt,
    this.finishedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['direction'] = Variable<String>(direction);
    map['server_id'] = Variable<String>(serverId);
    map['share'] = Variable<String>(share);
    map['remote_path'] = Variable<String>(remotePath);
    if (!nullToAbsent || localTarget != null) {
      map['local_target'] = Variable<String>(localTarget);
    }
    map['file_name'] = Variable<String>(fileName);
    if (!nullToAbsent || totalBytes != null) {
      map['total_bytes'] = Variable<int>(totalBytes);
    }
    if (!nullToAbsent || remoteModified != null) {
      map['remote_modified'] = Variable<DateTime>(remoteModified);
    }
    map['bytes_done'] = Variable<int>(bytesDone);
    map['state'] = Variable<String>(state);
    if (!nullToAbsent || failureKind != null) {
      map['failure_kind'] = Variable<String>(failureKind);
    }
    if (!nullToAbsent || failureNtStatus != null) {
      map['failure_nt_status'] = Variable<String>(failureNtStatus);
    }
    if (!nullToAbsent || failureDetail != null) {
      map['failure_detail'] = Variable<String>(failureDetail);
    }
    map['queue_position'] = Variable<int>(queuePosition);
    map['conflict'] = Variable<String>(conflict);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || startedAt != null) {
      map['started_at'] = Variable<DateTime>(startedAt);
    }
    if (!nullToAbsent || finishedAt != null) {
      map['finished_at'] = Variable<DateTime>(finishedAt);
    }
    return map;
  }

  TransferRowsCompanion toCompanion(bool nullToAbsent) {
    return TransferRowsCompanion(
      id: Value(id),
      direction: Value(direction),
      serverId: Value(serverId),
      share: Value(share),
      remotePath: Value(remotePath),
      localTarget: localTarget == null && nullToAbsent
          ? const Value.absent()
          : Value(localTarget),
      fileName: Value(fileName),
      totalBytes: totalBytes == null && nullToAbsent
          ? const Value.absent()
          : Value(totalBytes),
      remoteModified: remoteModified == null && nullToAbsent
          ? const Value.absent()
          : Value(remoteModified),
      bytesDone: Value(bytesDone),
      state: Value(state),
      failureKind: failureKind == null && nullToAbsent
          ? const Value.absent()
          : Value(failureKind),
      failureNtStatus: failureNtStatus == null && nullToAbsent
          ? const Value.absent()
          : Value(failureNtStatus),
      failureDetail: failureDetail == null && nullToAbsent
          ? const Value.absent()
          : Value(failureDetail),
      queuePosition: Value(queuePosition),
      conflict: Value(conflict),
      createdAt: Value(createdAt),
      startedAt: startedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(startedAt),
      finishedAt: finishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(finishedAt),
    );
  }

  factory TransferRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransferRow(
      id: serializer.fromJson<String>(json['id']),
      direction: serializer.fromJson<String>(json['direction']),
      serverId: serializer.fromJson<String>(json['serverId']),
      share: serializer.fromJson<String>(json['share']),
      remotePath: serializer.fromJson<String>(json['remotePath']),
      localTarget: serializer.fromJson<String?>(json['localTarget']),
      fileName: serializer.fromJson<String>(json['fileName']),
      totalBytes: serializer.fromJson<int?>(json['totalBytes']),
      remoteModified: serializer.fromJson<DateTime?>(json['remoteModified']),
      bytesDone: serializer.fromJson<int>(json['bytesDone']),
      state: serializer.fromJson<String>(json['state']),
      failureKind: serializer.fromJson<String?>(json['failureKind']),
      failureNtStatus: serializer.fromJson<String?>(json['failureNtStatus']),
      failureDetail: serializer.fromJson<String?>(json['failureDetail']),
      queuePosition: serializer.fromJson<int>(json['queuePosition']),
      conflict: serializer.fromJson<String>(json['conflict']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      startedAt: serializer.fromJson<DateTime?>(json['startedAt']),
      finishedAt: serializer.fromJson<DateTime?>(json['finishedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'direction': serializer.toJson<String>(direction),
      'serverId': serializer.toJson<String>(serverId),
      'share': serializer.toJson<String>(share),
      'remotePath': serializer.toJson<String>(remotePath),
      'localTarget': serializer.toJson<String?>(localTarget),
      'fileName': serializer.toJson<String>(fileName),
      'totalBytes': serializer.toJson<int?>(totalBytes),
      'remoteModified': serializer.toJson<DateTime?>(remoteModified),
      'bytesDone': serializer.toJson<int>(bytesDone),
      'state': serializer.toJson<String>(state),
      'failureKind': serializer.toJson<String?>(failureKind),
      'failureNtStatus': serializer.toJson<String?>(failureNtStatus),
      'failureDetail': serializer.toJson<String?>(failureDetail),
      'queuePosition': serializer.toJson<int>(queuePosition),
      'conflict': serializer.toJson<String>(conflict),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'startedAt': serializer.toJson<DateTime?>(startedAt),
      'finishedAt': serializer.toJson<DateTime?>(finishedAt),
    };
  }

  TransferRow copyWith({
    String? id,
    String? direction,
    String? serverId,
    String? share,
    String? remotePath,
    Value<String?> localTarget = const Value.absent(),
    String? fileName,
    Value<int?> totalBytes = const Value.absent(),
    Value<DateTime?> remoteModified = const Value.absent(),
    int? bytesDone,
    String? state,
    Value<String?> failureKind = const Value.absent(),
    Value<String?> failureNtStatus = const Value.absent(),
    Value<String?> failureDetail = const Value.absent(),
    int? queuePosition,
    String? conflict,
    DateTime? createdAt,
    Value<DateTime?> startedAt = const Value.absent(),
    Value<DateTime?> finishedAt = const Value.absent(),
  }) => TransferRow(
    id: id ?? this.id,
    direction: direction ?? this.direction,
    serverId: serverId ?? this.serverId,
    share: share ?? this.share,
    remotePath: remotePath ?? this.remotePath,
    localTarget: localTarget.present ? localTarget.value : this.localTarget,
    fileName: fileName ?? this.fileName,
    totalBytes: totalBytes.present ? totalBytes.value : this.totalBytes,
    remoteModified: remoteModified.present
        ? remoteModified.value
        : this.remoteModified,
    bytesDone: bytesDone ?? this.bytesDone,
    state: state ?? this.state,
    failureKind: failureKind.present ? failureKind.value : this.failureKind,
    failureNtStatus: failureNtStatus.present
        ? failureNtStatus.value
        : this.failureNtStatus,
    failureDetail: failureDetail.present
        ? failureDetail.value
        : this.failureDetail,
    queuePosition: queuePosition ?? this.queuePosition,
    conflict: conflict ?? this.conflict,
    createdAt: createdAt ?? this.createdAt,
    startedAt: startedAt.present ? startedAt.value : this.startedAt,
    finishedAt: finishedAt.present ? finishedAt.value : this.finishedAt,
  );
  TransferRow copyWithCompanion(TransferRowsCompanion data) {
    return TransferRow(
      id: data.id.present ? data.id.value : this.id,
      direction: data.direction.present ? data.direction.value : this.direction,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      share: data.share.present ? data.share.value : this.share,
      remotePath: data.remotePath.present
          ? data.remotePath.value
          : this.remotePath,
      localTarget: data.localTarget.present
          ? data.localTarget.value
          : this.localTarget,
      fileName: data.fileName.present ? data.fileName.value : this.fileName,
      totalBytes: data.totalBytes.present
          ? data.totalBytes.value
          : this.totalBytes,
      remoteModified: data.remoteModified.present
          ? data.remoteModified.value
          : this.remoteModified,
      bytesDone: data.bytesDone.present ? data.bytesDone.value : this.bytesDone,
      state: data.state.present ? data.state.value : this.state,
      failureKind: data.failureKind.present
          ? data.failureKind.value
          : this.failureKind,
      failureNtStatus: data.failureNtStatus.present
          ? data.failureNtStatus.value
          : this.failureNtStatus,
      failureDetail: data.failureDetail.present
          ? data.failureDetail.value
          : this.failureDetail,
      queuePosition: data.queuePosition.present
          ? data.queuePosition.value
          : this.queuePosition,
      conflict: data.conflict.present ? data.conflict.value : this.conflict,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      finishedAt: data.finishedAt.present
          ? data.finishedAt.value
          : this.finishedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransferRow(')
          ..write('id: $id, ')
          ..write('direction: $direction, ')
          ..write('serverId: $serverId, ')
          ..write('share: $share, ')
          ..write('remotePath: $remotePath, ')
          ..write('localTarget: $localTarget, ')
          ..write('fileName: $fileName, ')
          ..write('totalBytes: $totalBytes, ')
          ..write('remoteModified: $remoteModified, ')
          ..write('bytesDone: $bytesDone, ')
          ..write('state: $state, ')
          ..write('failureKind: $failureKind, ')
          ..write('failureNtStatus: $failureNtStatus, ')
          ..write('failureDetail: $failureDetail, ')
          ..write('queuePosition: $queuePosition, ')
          ..write('conflict: $conflict, ')
          ..write('createdAt: $createdAt, ')
          ..write('startedAt: $startedAt, ')
          ..write('finishedAt: $finishedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    direction,
    serverId,
    share,
    remotePath,
    localTarget,
    fileName,
    totalBytes,
    remoteModified,
    bytesDone,
    state,
    failureKind,
    failureNtStatus,
    failureDetail,
    queuePosition,
    conflict,
    createdAt,
    startedAt,
    finishedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransferRow &&
          other.id == this.id &&
          other.direction == this.direction &&
          other.serverId == this.serverId &&
          other.share == this.share &&
          other.remotePath == this.remotePath &&
          other.localTarget == this.localTarget &&
          other.fileName == this.fileName &&
          other.totalBytes == this.totalBytes &&
          other.remoteModified == this.remoteModified &&
          other.bytesDone == this.bytesDone &&
          other.state == this.state &&
          other.failureKind == this.failureKind &&
          other.failureNtStatus == this.failureNtStatus &&
          other.failureDetail == this.failureDetail &&
          other.queuePosition == this.queuePosition &&
          other.conflict == this.conflict &&
          other.createdAt == this.createdAt &&
          other.startedAt == this.startedAt &&
          other.finishedAt == this.finishedAt);
}

class TransferRowsCompanion extends UpdateCompanion<TransferRow> {
  final Value<String> id;
  final Value<String> direction;
  final Value<String> serverId;
  final Value<String> share;
  final Value<String> remotePath;
  final Value<String?> localTarget;
  final Value<String> fileName;
  final Value<int?> totalBytes;
  final Value<DateTime?> remoteModified;
  final Value<int> bytesDone;
  final Value<String> state;
  final Value<String?> failureKind;
  final Value<String?> failureNtStatus;
  final Value<String?> failureDetail;
  final Value<int> queuePosition;
  final Value<String> conflict;
  final Value<DateTime> createdAt;
  final Value<DateTime?> startedAt;
  final Value<DateTime?> finishedAt;
  final Value<int> rowid;
  const TransferRowsCompanion({
    this.id = const Value.absent(),
    this.direction = const Value.absent(),
    this.serverId = const Value.absent(),
    this.share = const Value.absent(),
    this.remotePath = const Value.absent(),
    this.localTarget = const Value.absent(),
    this.fileName = const Value.absent(),
    this.totalBytes = const Value.absent(),
    this.remoteModified = const Value.absent(),
    this.bytesDone = const Value.absent(),
    this.state = const Value.absent(),
    this.failureKind = const Value.absent(),
    this.failureNtStatus = const Value.absent(),
    this.failureDetail = const Value.absent(),
    this.queuePosition = const Value.absent(),
    this.conflict = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransferRowsCompanion.insert({
    required String id,
    required String direction,
    required String serverId,
    required String share,
    required String remotePath,
    this.localTarget = const Value.absent(),
    required String fileName,
    this.totalBytes = const Value.absent(),
    this.remoteModified = const Value.absent(),
    this.bytesDone = const Value.absent(),
    this.state = const Value.absent(),
    this.failureKind = const Value.absent(),
    this.failureNtStatus = const Value.absent(),
    this.failureDetail = const Value.absent(),
    this.queuePosition = const Value.absent(),
    this.conflict = const Value.absent(),
    required DateTime createdAt,
    this.startedAt = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       direction = Value(direction),
       serverId = Value(serverId),
       share = Value(share),
       remotePath = Value(remotePath),
       fileName = Value(fileName),
       createdAt = Value(createdAt);
  static Insertable<TransferRow> custom({
    Expression<String>? id,
    Expression<String>? direction,
    Expression<String>? serverId,
    Expression<String>? share,
    Expression<String>? remotePath,
    Expression<String>? localTarget,
    Expression<String>? fileName,
    Expression<int>? totalBytes,
    Expression<DateTime>? remoteModified,
    Expression<int>? bytesDone,
    Expression<String>? state,
    Expression<String>? failureKind,
    Expression<String>? failureNtStatus,
    Expression<String>? failureDetail,
    Expression<int>? queuePosition,
    Expression<String>? conflict,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? startedAt,
    Expression<DateTime>? finishedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (direction != null) 'direction': direction,
      if (serverId != null) 'server_id': serverId,
      if (share != null) 'share': share,
      if (remotePath != null) 'remote_path': remotePath,
      if (localTarget != null) 'local_target': localTarget,
      if (fileName != null) 'file_name': fileName,
      if (totalBytes != null) 'total_bytes': totalBytes,
      if (remoteModified != null) 'remote_modified': remoteModified,
      if (bytesDone != null) 'bytes_done': bytesDone,
      if (state != null) 'state': state,
      if (failureKind != null) 'failure_kind': failureKind,
      if (failureNtStatus != null) 'failure_nt_status': failureNtStatus,
      if (failureDetail != null) 'failure_detail': failureDetail,
      if (queuePosition != null) 'queue_position': queuePosition,
      if (conflict != null) 'conflict': conflict,
      if (createdAt != null) 'created_at': createdAt,
      if (startedAt != null) 'started_at': startedAt,
      if (finishedAt != null) 'finished_at': finishedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransferRowsCompanion copyWith({
    Value<String>? id,
    Value<String>? direction,
    Value<String>? serverId,
    Value<String>? share,
    Value<String>? remotePath,
    Value<String?>? localTarget,
    Value<String>? fileName,
    Value<int?>? totalBytes,
    Value<DateTime?>? remoteModified,
    Value<int>? bytesDone,
    Value<String>? state,
    Value<String?>? failureKind,
    Value<String?>? failureNtStatus,
    Value<String?>? failureDetail,
    Value<int>? queuePosition,
    Value<String>? conflict,
    Value<DateTime>? createdAt,
    Value<DateTime?>? startedAt,
    Value<DateTime?>? finishedAt,
    Value<int>? rowid,
  }) {
    return TransferRowsCompanion(
      id: id ?? this.id,
      direction: direction ?? this.direction,
      serverId: serverId ?? this.serverId,
      share: share ?? this.share,
      remotePath: remotePath ?? this.remotePath,
      localTarget: localTarget ?? this.localTarget,
      fileName: fileName ?? this.fileName,
      totalBytes: totalBytes ?? this.totalBytes,
      remoteModified: remoteModified ?? this.remoteModified,
      bytesDone: bytesDone ?? this.bytesDone,
      state: state ?? this.state,
      failureKind: failureKind ?? this.failureKind,
      failureNtStatus: failureNtStatus ?? this.failureNtStatus,
      failureDetail: failureDetail ?? this.failureDetail,
      queuePosition: queuePosition ?? this.queuePosition,
      conflict: conflict ?? this.conflict,
      createdAt: createdAt ?? this.createdAt,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<String>(serverId.value);
    }
    if (share.present) {
      map['share'] = Variable<String>(share.value);
    }
    if (remotePath.present) {
      map['remote_path'] = Variable<String>(remotePath.value);
    }
    if (localTarget.present) {
      map['local_target'] = Variable<String>(localTarget.value);
    }
    if (fileName.present) {
      map['file_name'] = Variable<String>(fileName.value);
    }
    if (totalBytes.present) {
      map['total_bytes'] = Variable<int>(totalBytes.value);
    }
    if (remoteModified.present) {
      map['remote_modified'] = Variable<DateTime>(remoteModified.value);
    }
    if (bytesDone.present) {
      map['bytes_done'] = Variable<int>(bytesDone.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (failureKind.present) {
      map['failure_kind'] = Variable<String>(failureKind.value);
    }
    if (failureNtStatus.present) {
      map['failure_nt_status'] = Variable<String>(failureNtStatus.value);
    }
    if (failureDetail.present) {
      map['failure_detail'] = Variable<String>(failureDetail.value);
    }
    if (queuePosition.present) {
      map['queue_position'] = Variable<int>(queuePosition.value);
    }
    if (conflict.present) {
      map['conflict'] = Variable<String>(conflict.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<DateTime>(startedAt.value);
    }
    if (finishedAt.present) {
      map['finished_at'] = Variable<DateTime>(finishedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransferRowsCompanion(')
          ..write('id: $id, ')
          ..write('direction: $direction, ')
          ..write('serverId: $serverId, ')
          ..write('share: $share, ')
          ..write('remotePath: $remotePath, ')
          ..write('localTarget: $localTarget, ')
          ..write('fileName: $fileName, ')
          ..write('totalBytes: $totalBytes, ')
          ..write('remoteModified: $remoteModified, ')
          ..write('bytesDone: $bytesDone, ')
          ..write('state: $state, ')
          ..write('failureKind: $failureKind, ')
          ..write('failureNtStatus: $failureNtStatus, ')
          ..write('failureDetail: $failureDetail, ')
          ..write('queuePosition: $queuePosition, ')
          ..write('conflict: $conflict, ')
          ..write('createdAt: $createdAt, ')
          ..write('startedAt: $startedAt, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ResumeRowsTable extends ResumeRows
    with TableInfo<$ResumeRowsTable, ResumeRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ResumeRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<String> serverId = GeneratedColumn<String>(
    'server_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _shareMeta = const VerificationMeta('share');
  @override
  late final GeneratedColumn<String> share = GeneratedColumn<String>(
    'share',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMillisMeta = const VerificationMeta(
    'positionMillis',
  );
  @override
  late final GeneratedColumn<int> positionMillis = GeneratedColumn<int>(
    'position_millis',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    serverId,
    share,
    path,
    positionMillis,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'resume_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<ResumeRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    } else if (isInserting) {
      context.missing(_serverIdMeta);
    }
    if (data.containsKey('share')) {
      context.handle(
        _shareMeta,
        share.isAcceptableOrUnknown(data['share']!, _shareMeta),
      );
    } else if (isInserting) {
      context.missing(_shareMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('position_millis')) {
      context.handle(
        _positionMillisMeta,
        positionMillis.isAcceptableOrUnknown(
          data['position_millis']!,
          _positionMillisMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_positionMillisMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {serverId, share, path};
  @override
  ResumeRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ResumeRow(
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_id'],
      )!,
      share: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}share'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      positionMillis: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position_millis'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ResumeRowsTable createAlias(String alias) {
    return $ResumeRowsTable(attachedDatabase, alias);
  }
}

class ResumeRow extends DataClass implements Insertable<ResumeRow> {
  /// The server profile's id.
  final String serverId;

  /// The share the file is on.
  final String share;

  /// The share-relative path, as [SmbPath.libraryPath] spells it.
  final String path;

  /// How far in the player had got, in milliseconds.
  final int positionMillis;

  /// When it was last written, for a future prune.
  final DateTime updatedAt;
  const ResumeRow({
    required this.serverId,
    required this.share,
    required this.path,
    required this.positionMillis,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['server_id'] = Variable<String>(serverId);
    map['share'] = Variable<String>(share);
    map['path'] = Variable<String>(path);
    map['position_millis'] = Variable<int>(positionMillis);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ResumeRowsCompanion toCompanion(bool nullToAbsent) {
    return ResumeRowsCompanion(
      serverId: Value(serverId),
      share: Value(share),
      path: Value(path),
      positionMillis: Value(positionMillis),
      updatedAt: Value(updatedAt),
    );
  }

  factory ResumeRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ResumeRow(
      serverId: serializer.fromJson<String>(json['serverId']),
      share: serializer.fromJson<String>(json['share']),
      path: serializer.fromJson<String>(json['path']),
      positionMillis: serializer.fromJson<int>(json['positionMillis']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'serverId': serializer.toJson<String>(serverId),
      'share': serializer.toJson<String>(share),
      'path': serializer.toJson<String>(path),
      'positionMillis': serializer.toJson<int>(positionMillis),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ResumeRow copyWith({
    String? serverId,
    String? share,
    String? path,
    int? positionMillis,
    DateTime? updatedAt,
  }) => ResumeRow(
    serverId: serverId ?? this.serverId,
    share: share ?? this.share,
    path: path ?? this.path,
    positionMillis: positionMillis ?? this.positionMillis,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ResumeRow copyWithCompanion(ResumeRowsCompanion data) {
    return ResumeRow(
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      share: data.share.present ? data.share.value : this.share,
      path: data.path.present ? data.path.value : this.path,
      positionMillis: data.positionMillis.present
          ? data.positionMillis.value
          : this.positionMillis,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ResumeRow(')
          ..write('serverId: $serverId, ')
          ..write('share: $share, ')
          ..write('path: $path, ')
          ..write('positionMillis: $positionMillis, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(serverId, share, path, positionMillis, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ResumeRow &&
          other.serverId == this.serverId &&
          other.share == this.share &&
          other.path == this.path &&
          other.positionMillis == this.positionMillis &&
          other.updatedAt == this.updatedAt);
}

class ResumeRowsCompanion extends UpdateCompanion<ResumeRow> {
  final Value<String> serverId;
  final Value<String> share;
  final Value<String> path;
  final Value<int> positionMillis;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ResumeRowsCompanion({
    this.serverId = const Value.absent(),
    this.share = const Value.absent(),
    this.path = const Value.absent(),
    this.positionMillis = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ResumeRowsCompanion.insert({
    required String serverId,
    required String share,
    required String path,
    required int positionMillis,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : serverId = Value(serverId),
       share = Value(share),
       path = Value(path),
       positionMillis = Value(positionMillis),
       updatedAt = Value(updatedAt);
  static Insertable<ResumeRow> custom({
    Expression<String>? serverId,
    Expression<String>? share,
    Expression<String>? path,
    Expression<int>? positionMillis,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (serverId != null) 'server_id': serverId,
      if (share != null) 'share': share,
      if (path != null) 'path': path,
      if (positionMillis != null) 'position_millis': positionMillis,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ResumeRowsCompanion copyWith({
    Value<String>? serverId,
    Value<String>? share,
    Value<String>? path,
    Value<int>? positionMillis,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ResumeRowsCompanion(
      serverId: serverId ?? this.serverId,
      share: share ?? this.share,
      path: path ?? this.path,
      positionMillis: positionMillis ?? this.positionMillis,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (serverId.present) {
      map['server_id'] = Variable<String>(serverId.value);
    }
    if (share.present) {
      map['share'] = Variable<String>(share.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (positionMillis.present) {
      map['position_millis'] = Variable<int>(positionMillis.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ResumeRowsCompanion(')
          ..write('serverId: $serverId, ')
          ..write('share: $share, ')
          ..write('path: $path, ')
          ..write('positionMillis: $positionMillis, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ServerRowsTable serverRows = $ServerRowsTable(this);
  late final $TransferRowsTable transferRows = $TransferRowsTable(this);
  late final $ResumeRowsTable resumeRows = $ResumeRowsTable(this);
  late final Index serverRowsSortOrder = Index(
    'server_rows_sort_order',
    'CREATE INDEX server_rows_sort_order ON server_rows (sort_order)',
  );
  late final Index transferRowsState = Index(
    'transfer_rows_state',
    'CREATE INDEX transfer_rows_state ON transfer_rows (state)',
  );
  late final Index transferRowsQueuePosition = Index(
    'transfer_rows_queue_position',
    'CREATE INDEX transfer_rows_queue_position ON transfer_rows (queue_position)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    serverRows,
    transferRows,
    resumeRows,
    serverRowsSortOrder,
    transferRowsState,
    transferRowsQueuePosition,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'server_rows',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('transfer_rows', kind: UpdateKind.delete)],
    ),
  ]);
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

final class $$ServerRowsTableReferences
    extends BaseReferences<_$AppDatabase, $ServerRowsTable, ServerRow> {
  $$ServerRowsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$TransferRowsTable, List<TransferRow>>
  _transferRowsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transferRows,
    aliasName: 'server_rows__id__transfer_rows__server_id',
  );

  $$TransferRowsTableProcessedTableManager get transferRowsRefs {
    final manager = $$TransferRowsTableTableManager(
      $_db,
      $_db.transferRows,
    ).filter((f) => f.serverId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_transferRowsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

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

  Expression<bool> transferRowsRefs(
    Expression<bool> Function($$TransferRowsTableFilterComposer f) f,
  ) {
    final $$TransferRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transferRows,
      getReferencedColumn: (t) => t.serverId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransferRowsTableFilterComposer(
            $db: $db,
            $table: $db.transferRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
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

  Expression<T> transferRowsRefs<T extends Object>(
    Expression<T> Function($$TransferRowsTableAnnotationComposer a) f,
  ) {
    final $$TransferRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transferRows,
      getReferencedColumn: (t) => t.serverId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransferRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.transferRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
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
          (ServerRow, $$ServerRowsTableReferences),
          ServerRow,
          PrefetchHooks Function({bool transferRowsRefs})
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
                  $$ServerRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({transferRowsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (transferRowsRefs) db.transferRows],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (transferRowsRefs)
                    await $_getPrefetchedDataByColumns<
                      ServerRow,
                      $ServerRowsTable,
                      TransferRow,
                      $TransferRowsTable
                    >(
                      currentTable: table,
                      referencedTable: $$ServerRowsTableReferences
                          ._transferRowsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$ServerRowsTableReferences(
                            db,
                            table,
                            p0,
                          ).transferRowsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'server_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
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
      (ServerRow, $$ServerRowsTableReferences),
      ServerRow,
      PrefetchHooks Function({bool transferRowsRefs})
    >;
typedef $$TransferRowsTableCreateCompanionBuilder =
    TransferRowsCompanion Function({
      required String id,
      required String direction,
      required String serverId,
      required String share,
      required String remotePath,
      Value<String?> localTarget,
      required String fileName,
      Value<int?> totalBytes,
      Value<DateTime?> remoteModified,
      Value<int> bytesDone,
      Value<String> state,
      Value<String?> failureKind,
      Value<String?> failureNtStatus,
      Value<String?> failureDetail,
      Value<int> queuePosition,
      Value<String> conflict,
      required DateTime createdAt,
      Value<DateTime?> startedAt,
      Value<DateTime?> finishedAt,
      Value<int> rowid,
    });
typedef $$TransferRowsTableUpdateCompanionBuilder =
    TransferRowsCompanion Function({
      Value<String> id,
      Value<String> direction,
      Value<String> serverId,
      Value<String> share,
      Value<String> remotePath,
      Value<String?> localTarget,
      Value<String> fileName,
      Value<int?> totalBytes,
      Value<DateTime?> remoteModified,
      Value<int> bytesDone,
      Value<String> state,
      Value<String?> failureKind,
      Value<String?> failureNtStatus,
      Value<String?> failureDetail,
      Value<int> queuePosition,
      Value<String> conflict,
      Value<DateTime> createdAt,
      Value<DateTime?> startedAt,
      Value<DateTime?> finishedAt,
      Value<int> rowid,
    });

final class $$TransferRowsTableReferences
    extends BaseReferences<_$AppDatabase, $TransferRowsTable, TransferRow> {
  $$TransferRowsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ServerRowsTable _serverIdTable(_$AppDatabase db) =>
      db.serverRows.createAlias('transfer_rows__server_id__server_rows__id');

  $$ServerRowsTableProcessedTableManager get serverId {
    final $_column = $_itemColumn<String>('server_id')!;

    final manager = $$ServerRowsTableTableManager(
      $_db,
      $_db.serverRows,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_serverIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$TransferRowsTableFilterComposer
    extends Composer<_$AppDatabase, $TransferRowsTable> {
  $$TransferRowsTableFilterComposer({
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

  ColumnFilters<String> get direction => $composableBuilder(
    column: $table.direction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get share => $composableBuilder(
    column: $table.share,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localTarget => $composableBuilder(
    column: $table.localTarget,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get remoteModified => $composableBuilder(
    column: $table.remoteModified,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get bytesDone => $composableBuilder(
    column: $table.bytesDone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failureKind => $composableBuilder(
    column: $table.failureKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failureNtStatus => $composableBuilder(
    column: $table.failureNtStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failureDetail => $composableBuilder(
    column: $table.failureDetail,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get queuePosition => $composableBuilder(
    column: $table.queuePosition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conflict => $composableBuilder(
    column: $table.conflict,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ServerRowsTableFilterComposer get serverId {
    final $$ServerRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.serverId,
      referencedTable: $db.serverRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ServerRowsTableFilterComposer(
            $db: $db,
            $table: $db.serverRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransferRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $TransferRowsTable> {
  $$TransferRowsTableOrderingComposer({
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

  ColumnOrderings<String> get direction => $composableBuilder(
    column: $table.direction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get share => $composableBuilder(
    column: $table.share,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localTarget => $composableBuilder(
    column: $table.localTarget,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get remoteModified => $composableBuilder(
    column: $table.remoteModified,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get bytesDone => $composableBuilder(
    column: $table.bytesDone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failureKind => $composableBuilder(
    column: $table.failureKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failureNtStatus => $composableBuilder(
    column: $table.failureNtStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failureDetail => $composableBuilder(
    column: $table.failureDetail,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get queuePosition => $composableBuilder(
    column: $table.queuePosition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conflict => $composableBuilder(
    column: $table.conflict,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ServerRowsTableOrderingComposer get serverId {
    final $$ServerRowsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.serverId,
      referencedTable: $db.serverRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ServerRowsTableOrderingComposer(
            $db: $db,
            $table: $db.serverRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransferRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TransferRowsTable> {
  $$TransferRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<String> get share =>
      $composableBuilder(column: $table.share, builder: (column) => column);

  GeneratedColumn<String> get remotePath => $composableBuilder(
    column: $table.remotePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localTarget => $composableBuilder(
    column: $table.localTarget,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fileName =>
      $composableBuilder(column: $table.fileName, builder: (column) => column);

  GeneratedColumn<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get remoteModified => $composableBuilder(
    column: $table.remoteModified,
    builder: (column) => column,
  );

  GeneratedColumn<int> get bytesDone =>
      $composableBuilder(column: $table.bytesDone, builder: (column) => column);

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<String> get failureKind => $composableBuilder(
    column: $table.failureKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get failureNtStatus => $composableBuilder(
    column: $table.failureNtStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get failureDetail => $composableBuilder(
    column: $table.failureDetail,
    builder: (column) => column,
  );

  GeneratedColumn<int> get queuePosition => $composableBuilder(
    column: $table.queuePosition,
    builder: (column) => column,
  );

  GeneratedColumn<String> get conflict =>
      $composableBuilder(column: $table.conflict, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => column,
  );

  $$ServerRowsTableAnnotationComposer get serverId {
    final $$ServerRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.serverId,
      referencedTable: $db.serverRows,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ServerRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.serverRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransferRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TransferRowsTable,
          TransferRow,
          $$TransferRowsTableFilterComposer,
          $$TransferRowsTableOrderingComposer,
          $$TransferRowsTableAnnotationComposer,
          $$TransferRowsTableCreateCompanionBuilder,
          $$TransferRowsTableUpdateCompanionBuilder,
          (TransferRow, $$TransferRowsTableReferences),
          TransferRow,
          PrefetchHooks Function({bool serverId})
        > {
  $$TransferRowsTableTableManager(_$AppDatabase db, $TransferRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransferRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TransferRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TransferRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<String> serverId = const Value.absent(),
                Value<String> share = const Value.absent(),
                Value<String> remotePath = const Value.absent(),
                Value<String?> localTarget = const Value.absent(),
                Value<String> fileName = const Value.absent(),
                Value<int?> totalBytes = const Value.absent(),
                Value<DateTime?> remoteModified = const Value.absent(),
                Value<int> bytesDone = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<String?> failureKind = const Value.absent(),
                Value<String?> failureNtStatus = const Value.absent(),
                Value<String?> failureDetail = const Value.absent(),
                Value<int> queuePosition = const Value.absent(),
                Value<String> conflict = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime?> startedAt = const Value.absent(),
                Value<DateTime?> finishedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransferRowsCompanion(
                id: id,
                direction: direction,
                serverId: serverId,
                share: share,
                remotePath: remotePath,
                localTarget: localTarget,
                fileName: fileName,
                totalBytes: totalBytes,
                remoteModified: remoteModified,
                bytesDone: bytesDone,
                state: state,
                failureKind: failureKind,
                failureNtStatus: failureNtStatus,
                failureDetail: failureDetail,
                queuePosition: queuePosition,
                conflict: conflict,
                createdAt: createdAt,
                startedAt: startedAt,
                finishedAt: finishedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String direction,
                required String serverId,
                required String share,
                required String remotePath,
                Value<String?> localTarget = const Value.absent(),
                required String fileName,
                Value<int?> totalBytes = const Value.absent(),
                Value<DateTime?> remoteModified = const Value.absent(),
                Value<int> bytesDone = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<String?> failureKind = const Value.absent(),
                Value<String?> failureNtStatus = const Value.absent(),
                Value<String?> failureDetail = const Value.absent(),
                Value<int> queuePosition = const Value.absent(),
                Value<String> conflict = const Value.absent(),
                required DateTime createdAt,
                Value<DateTime?> startedAt = const Value.absent(),
                Value<DateTime?> finishedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransferRowsCompanion.insert(
                id: id,
                direction: direction,
                serverId: serverId,
                share: share,
                remotePath: remotePath,
                localTarget: localTarget,
                fileName: fileName,
                totalBytes: totalBytes,
                remoteModified: remoteModified,
                bytesDone: bytesDone,
                state: state,
                failureKind: failureKind,
                failureNtStatus: failureNtStatus,
                failureDetail: failureDetail,
                queuePosition: queuePosition,
                conflict: conflict,
                createdAt: createdAt,
                startedAt: startedAt,
                finishedAt: finishedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TransferRowsTable, TransferRow>(table),
                  $$TransferRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({serverId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (serverId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.serverId,
                        referencedTable: $$TransferRowsTableReferences
                            ._serverIdTable(db),
                        referencedColumn: $$TransferRowsTableReferences
                            ._serverIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$TransferRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TransferRowsTable,
      TransferRow,
      $$TransferRowsTableFilterComposer,
      $$TransferRowsTableOrderingComposer,
      $$TransferRowsTableAnnotationComposer,
      $$TransferRowsTableCreateCompanionBuilder,
      $$TransferRowsTableUpdateCompanionBuilder,
      (TransferRow, $$TransferRowsTableReferences),
      TransferRow,
      PrefetchHooks Function({bool serverId})
    >;
typedef $$ResumeRowsTableCreateCompanionBuilder = ResumeRowsCompanion Function({
  required String serverId,
  required String share,
  required String path,
  required int positionMillis,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$ResumeRowsTableUpdateCompanionBuilder = ResumeRowsCompanion Function({
  Value<String> serverId,
  Value<String> share,
  Value<String> path,
  Value<int> positionMillis,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

class $$ResumeRowsTableFilterComposer
    extends Composer<_$AppDatabase, $ResumeRowsTable> {
  $$ResumeRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get share => $composableBuilder(
    column: $table.share,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get positionMillis => $composableBuilder(
    column: $table.positionMillis,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ResumeRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $ResumeRowsTable> {
  $$ResumeRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get share => $composableBuilder(
    column: $table.share,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get positionMillis => $composableBuilder(
    column: $table.positionMillis,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ResumeRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ResumeRowsTable> {
  $$ResumeRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<String> get share =>
      $composableBuilder(column: $table.share, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<int> get positionMillis => $composableBuilder(
    column: $table.positionMillis,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ResumeRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ResumeRowsTable,
          ResumeRow,
          $$ResumeRowsTableFilterComposer,
          $$ResumeRowsTableOrderingComposer,
          $$ResumeRowsTableAnnotationComposer,
          $$ResumeRowsTableCreateCompanionBuilder,
          $$ResumeRowsTableUpdateCompanionBuilder,
          (
            ResumeRow,
            BaseReferences<_$AppDatabase, $ResumeRowsTable, ResumeRow>,
          ),
          ResumeRow,
          PrefetchHooks Function()
        > {
  $$ResumeRowsTableTableManager(_$AppDatabase db, $ResumeRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ResumeRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ResumeRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ResumeRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> serverId = const Value.absent(),
                Value<String> share = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<int> positionMillis = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ResumeRowsCompanion(
                serverId: serverId,
                share: share,
                path: path,
                positionMillis: positionMillis,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String serverId,
                required String share,
                required String path,
                required int positionMillis,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ResumeRowsCompanion.insert(
                serverId: serverId,
                share: share,
                path: path,
                positionMillis: positionMillis,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ResumeRowsTable, ResumeRow>(table),
                  BaseReferences<_$AppDatabase, $ResumeRowsTable, ResumeRow>(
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

typedef $$ResumeRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ResumeRowsTable,
      ResumeRow,
      $$ResumeRowsTableFilterComposer,
      $$ResumeRowsTableOrderingComposer,
      $$ResumeRowsTableAnnotationComposer,
      $$ResumeRowsTableCreateCompanionBuilder,
      $$ResumeRowsTableUpdateCompanionBuilder,
      (ResumeRow, BaseReferences<_$AppDatabase, $ResumeRowsTable, ResumeRow>),
      ResumeRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ServerRowsTableTableManager get serverRows =>
      $$ServerRowsTableTableManager(_db, _db.serverRows);
  $$TransferRowsTableTableManager get transferRows =>
      $$TransferRowsTableTableManager(_db, _db.transferRows);
  $$ResumeRowsTableTableManager get resumeRows =>
      $$ResumeRowsTableTableManager(_db, _db.resumeRows);
}

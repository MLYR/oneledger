// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ApiCacheEntriesTable extends ApiCacheEntries
    with TableInfo<$ApiCacheEntriesTable, ApiCacheEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ApiCacheEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cacheKeyMeta = const VerificationMeta(
    'cacheKey',
  );
  @override
  late final GeneratedColumn<String> cacheKey = GeneratedColumn<String>(
    'cache_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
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
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<DateTime> expiresAt = GeneratedColumn<DateTime>(
    'expires_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    cacheKey,
    category,
    payloadJson,
    updatedAt,
    expiresAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'api_cache_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<ApiCacheEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('cache_key')) {
      context.handle(
        _cacheKeyMeta,
        cacheKey.isAcceptableOrUnknown(data['cache_key']!, _cacheKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_cacheKeyMeta);
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cacheKey};
  @override
  ApiCacheEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ApiCacheEntry(
      cacheKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cache_key'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}expires_at'],
      ),
    );
  }

  @override
  $ApiCacheEntriesTable createAlias(String alias) {
    return $ApiCacheEntriesTable(attachedDatabase, alias);
  }
}

class ApiCacheEntry extends DataClass implements Insertable<ApiCacheEntry> {
  final String cacheKey;
  final String category;
  final String payloadJson;
  final DateTime updatedAt;
  final DateTime? expiresAt;
  const ApiCacheEntry({
    required this.cacheKey,
    required this.category,
    required this.payloadJson,
    required this.updatedAt,
    this.expiresAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['cache_key'] = Variable<String>(cacheKey);
    map['category'] = Variable<String>(category);
    map['payload_json'] = Variable<String>(payloadJson);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || expiresAt != null) {
      map['expires_at'] = Variable<DateTime>(expiresAt);
    }
    return map;
  }

  ApiCacheEntriesCompanion toCompanion(bool nullToAbsent) {
    return ApiCacheEntriesCompanion(
      cacheKey: Value(cacheKey),
      category: Value(category),
      payloadJson: Value(payloadJson),
      updatedAt: Value(updatedAt),
      expiresAt: expiresAt == null && nullToAbsent
          ? const Value.absent()
          : Value(expiresAt),
    );
  }

  factory ApiCacheEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ApiCacheEntry(
      cacheKey: serializer.fromJson<String>(json['cacheKey']),
      category: serializer.fromJson<String>(json['category']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      expiresAt: serializer.fromJson<DateTime?>(json['expiresAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cacheKey': serializer.toJson<String>(cacheKey),
      'category': serializer.toJson<String>(category),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'expiresAt': serializer.toJson<DateTime?>(expiresAt),
    };
  }

  ApiCacheEntry copyWith({
    String? cacheKey,
    String? category,
    String? payloadJson,
    DateTime? updatedAt,
    Value<DateTime?> expiresAt = const Value.absent(),
  }) => ApiCacheEntry(
    cacheKey: cacheKey ?? this.cacheKey,
    category: category ?? this.category,
    payloadJson: payloadJson ?? this.payloadJson,
    updatedAt: updatedAt ?? this.updatedAt,
    expiresAt: expiresAt.present ? expiresAt.value : this.expiresAt,
  );
  ApiCacheEntry copyWithCompanion(ApiCacheEntriesCompanion data) {
    return ApiCacheEntry(
      cacheKey: data.cacheKey.present ? data.cacheKey.value : this.cacheKey,
      category: data.category.present ? data.category.value : this.category,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ApiCacheEntry(')
          ..write('cacheKey: $cacheKey, ')
          ..write('category: $category, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('expiresAt: $expiresAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(cacheKey, category, payloadJson, updatedAt, expiresAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ApiCacheEntry &&
          other.cacheKey == this.cacheKey &&
          other.category == this.category &&
          other.payloadJson == this.payloadJson &&
          other.updatedAt == this.updatedAt &&
          other.expiresAt == this.expiresAt);
}

class ApiCacheEntriesCompanion extends UpdateCompanion<ApiCacheEntry> {
  final Value<String> cacheKey;
  final Value<String> category;
  final Value<String> payloadJson;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> expiresAt;
  final Value<int> rowid;
  const ApiCacheEntriesCompanion({
    this.cacheKey = const Value.absent(),
    this.category = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ApiCacheEntriesCompanion.insert({
    required String cacheKey,
    required String category,
    required String payloadJson,
    required DateTime updatedAt,
    this.expiresAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : cacheKey = Value(cacheKey),
       category = Value(category),
       payloadJson = Value(payloadJson),
       updatedAt = Value(updatedAt);
  static Insertable<ApiCacheEntry> custom({
    Expression<String>? cacheKey,
    Expression<String>? category,
    Expression<String>? payloadJson,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? expiresAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cacheKey != null) 'cache_key': cacheKey,
      if (category != null) 'category': category,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ApiCacheEntriesCompanion copyWith({
    Value<String>? cacheKey,
    Value<String>? category,
    Value<String>? payloadJson,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? expiresAt,
    Value<int>? rowid,
  }) {
    return ApiCacheEntriesCompanion(
      cacheKey: cacheKey ?? this.cacheKey,
      category: category ?? this.category,
      payloadJson: payloadJson ?? this.payloadJson,
      updatedAt: updatedAt ?? this.updatedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cacheKey.present) {
      map['cache_key'] = Variable<String>(cacheKey.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<DateTime>(expiresAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ApiCacheEntriesCompanion(')
          ..write('cacheKey: $cacheKey, ')
          ..write('category: $category, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OfflineOutboxEntriesTable extends OfflineOutboxEntries
    with TableInfo<$OfflineOutboxEntriesTable, OfflineOutboxEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OfflineOutboxEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _idempotencyKeyMeta = const VerificationMeta(
    'idempotencyKey',
  );
  @override
  late final GeneratedColumn<String> idempotencyKey = GeneratedColumn<String>(
    'idempotency_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _methodMeta = const VerificationMeta('method');
  @override
  late final GeneratedColumn<String> method = GeneratedColumn<String>(
    'method',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('POST'),
  );
  static const VerificationMeta _endpointMeta = const VerificationMeta(
    'endpoint',
  );
  @override
  late final GeneratedColumn<String> endpoint = GeneratedColumn<String>(
    'endpoint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _summaryTitleMeta = const VerificationMeta(
    'summaryTitle',
  );
  @override
  late final GeneratedColumn<String> summaryTitle = GeneratedColumn<String>(
    'summary_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _retryCountMeta = const VerificationMeta(
    'retryCount',
  );
  @override
  late final GeneratedColumn<int> retryCount = GeneratedColumn<int>(
    'retry_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
    id,
    idempotencyKey,
    method,
    endpoint,
    payloadJson,
    summaryTitle,
    status,
    retryCount,
    lastError,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'offline_outbox_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<OfflineOutboxEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('idempotency_key')) {
      context.handle(
        _idempotencyKeyMeta,
        idempotencyKey.isAcceptableOrUnknown(
          data['idempotency_key']!,
          _idempotencyKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_idempotencyKeyMeta);
    }
    if (data.containsKey('method')) {
      context.handle(
        _methodMeta,
        method.isAcceptableOrUnknown(data['method']!, _methodMeta),
      );
    }
    if (data.containsKey('endpoint')) {
      context.handle(
        _endpointMeta,
        endpoint.isAcceptableOrUnknown(data['endpoint']!, _endpointMeta),
      );
    } else if (isInserting) {
      context.missing(_endpointMeta);
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('summary_title')) {
      context.handle(
        _summaryTitleMeta,
        summaryTitle.isAcceptableOrUnknown(
          data['summary_title']!,
          _summaryTitleMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_summaryTitleMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('retry_count')) {
      context.handle(
        _retryCountMeta,
        retryCount.isAcceptableOrUnknown(data['retry_count']!, _retryCountMeta),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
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
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  OfflineOutboxEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OfflineOutboxEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      idempotencyKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}idempotency_key'],
      )!,
      method: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}method'],
      )!,
      endpoint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}endpoint'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      summaryTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary_title'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      retryCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}retry_count'],
      )!,
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $OfflineOutboxEntriesTable createAlias(String alias) {
    return $OfflineOutboxEntriesTable(attachedDatabase, alias);
  }
}

class OfflineOutboxEntry extends DataClass
    implements Insertable<OfflineOutboxEntry> {
  final int id;
  final String idempotencyKey;
  final String method;
  final String endpoint;
  final String payloadJson;
  final String summaryTitle;
  final String status;
  final int retryCount;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;
  const OfflineOutboxEntry({
    required this.id,
    required this.idempotencyKey,
    required this.method,
    required this.endpoint,
    required this.payloadJson,
    required this.summaryTitle,
    required this.status,
    required this.retryCount,
    this.lastError,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['idempotency_key'] = Variable<String>(idempotencyKey);
    map['method'] = Variable<String>(method);
    map['endpoint'] = Variable<String>(endpoint);
    map['payload_json'] = Variable<String>(payloadJson);
    map['summary_title'] = Variable<String>(summaryTitle);
    map['status'] = Variable<String>(status);
    map['retry_count'] = Variable<int>(retryCount);
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  OfflineOutboxEntriesCompanion toCompanion(bool nullToAbsent) {
    return OfflineOutboxEntriesCompanion(
      id: Value(id),
      idempotencyKey: Value(idempotencyKey),
      method: Value(method),
      endpoint: Value(endpoint),
      payloadJson: Value(payloadJson),
      summaryTitle: Value(summaryTitle),
      status: Value(status),
      retryCount: Value(retryCount),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory OfflineOutboxEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OfflineOutboxEntry(
      id: serializer.fromJson<int>(json['id']),
      idempotencyKey: serializer.fromJson<String>(json['idempotencyKey']),
      method: serializer.fromJson<String>(json['method']),
      endpoint: serializer.fromJson<String>(json['endpoint']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      summaryTitle: serializer.fromJson<String>(json['summaryTitle']),
      status: serializer.fromJson<String>(json['status']),
      retryCount: serializer.fromJson<int>(json['retryCount']),
      lastError: serializer.fromJson<String?>(json['lastError']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'idempotencyKey': serializer.toJson<String>(idempotencyKey),
      'method': serializer.toJson<String>(method),
      'endpoint': serializer.toJson<String>(endpoint),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'summaryTitle': serializer.toJson<String>(summaryTitle),
      'status': serializer.toJson<String>(status),
      'retryCount': serializer.toJson<int>(retryCount),
      'lastError': serializer.toJson<String?>(lastError),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  OfflineOutboxEntry copyWith({
    int? id,
    String? idempotencyKey,
    String? method,
    String? endpoint,
    String? payloadJson,
    String? summaryTitle,
    String? status,
    int? retryCount,
    Value<String?> lastError = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => OfflineOutboxEntry(
    id: id ?? this.id,
    idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    method: method ?? this.method,
    endpoint: endpoint ?? this.endpoint,
    payloadJson: payloadJson ?? this.payloadJson,
    summaryTitle: summaryTitle ?? this.summaryTitle,
    status: status ?? this.status,
    retryCount: retryCount ?? this.retryCount,
    lastError: lastError.present ? lastError.value : this.lastError,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  OfflineOutboxEntry copyWithCompanion(OfflineOutboxEntriesCompanion data) {
    return OfflineOutboxEntry(
      id: data.id.present ? data.id.value : this.id,
      idempotencyKey: data.idempotencyKey.present
          ? data.idempotencyKey.value
          : this.idempotencyKey,
      method: data.method.present ? data.method.value : this.method,
      endpoint: data.endpoint.present ? data.endpoint.value : this.endpoint,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      summaryTitle: data.summaryTitle.present
          ? data.summaryTitle.value
          : this.summaryTitle,
      status: data.status.present ? data.status.value : this.status,
      retryCount: data.retryCount.present
          ? data.retryCount.value
          : this.retryCount,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OfflineOutboxEntry(')
          ..write('id: $id, ')
          ..write('idempotencyKey: $idempotencyKey, ')
          ..write('method: $method, ')
          ..write('endpoint: $endpoint, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('summaryTitle: $summaryTitle, ')
          ..write('status: $status, ')
          ..write('retryCount: $retryCount, ')
          ..write('lastError: $lastError, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    idempotencyKey,
    method,
    endpoint,
    payloadJson,
    summaryTitle,
    status,
    retryCount,
    lastError,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OfflineOutboxEntry &&
          other.id == this.id &&
          other.idempotencyKey == this.idempotencyKey &&
          other.method == this.method &&
          other.endpoint == this.endpoint &&
          other.payloadJson == this.payloadJson &&
          other.summaryTitle == this.summaryTitle &&
          other.status == this.status &&
          other.retryCount == this.retryCount &&
          other.lastError == this.lastError &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class OfflineOutboxEntriesCompanion
    extends UpdateCompanion<OfflineOutboxEntry> {
  final Value<int> id;
  final Value<String> idempotencyKey;
  final Value<String> method;
  final Value<String> endpoint;
  final Value<String> payloadJson;
  final Value<String> summaryTitle;
  final Value<String> status;
  final Value<int> retryCount;
  final Value<String?> lastError;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const OfflineOutboxEntriesCompanion({
    this.id = const Value.absent(),
    this.idempotencyKey = const Value.absent(),
    this.method = const Value.absent(),
    this.endpoint = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.summaryTitle = const Value.absent(),
    this.status = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.lastError = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  OfflineOutboxEntriesCompanion.insert({
    this.id = const Value.absent(),
    required String idempotencyKey,
    this.method = const Value.absent(),
    required String endpoint,
    required String payloadJson,
    required String summaryTitle,
    this.status = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.lastError = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : idempotencyKey = Value(idempotencyKey),
       endpoint = Value(endpoint),
       payloadJson = Value(payloadJson),
       summaryTitle = Value(summaryTitle),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<OfflineOutboxEntry> custom({
    Expression<int>? id,
    Expression<String>? idempotencyKey,
    Expression<String>? method,
    Expression<String>? endpoint,
    Expression<String>? payloadJson,
    Expression<String>? summaryTitle,
    Expression<String>? status,
    Expression<int>? retryCount,
    Expression<String>? lastError,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
      if (method != null) 'method': method,
      if (endpoint != null) 'endpoint': endpoint,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (summaryTitle != null) 'summary_title': summaryTitle,
      if (status != null) 'status': status,
      if (retryCount != null) 'retry_count': retryCount,
      if (lastError != null) 'last_error': lastError,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  OfflineOutboxEntriesCompanion copyWith({
    Value<int>? id,
    Value<String>? idempotencyKey,
    Value<String>? method,
    Value<String>? endpoint,
    Value<String>? payloadJson,
    Value<String>? summaryTitle,
    Value<String>? status,
    Value<int>? retryCount,
    Value<String?>? lastError,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return OfflineOutboxEntriesCompanion(
      id: id ?? this.id,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      method: method ?? this.method,
      endpoint: endpoint ?? this.endpoint,
      payloadJson: payloadJson ?? this.payloadJson,
      summaryTitle: summaryTitle ?? this.summaryTitle,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      lastError: lastError ?? this.lastError,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (idempotencyKey.present) {
      map['idempotency_key'] = Variable<String>(idempotencyKey.value);
    }
    if (method.present) {
      map['method'] = Variable<String>(method.value);
    }
    if (endpoint.present) {
      map['endpoint'] = Variable<String>(endpoint.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (summaryTitle.present) {
      map['summary_title'] = Variable<String>(summaryTitle.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (retryCount.present) {
      map['retry_count'] = Variable<int>(retryCount.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OfflineOutboxEntriesCompanion(')
          ..write('id: $id, ')
          ..write('idempotencyKey: $idempotencyKey, ')
          ..write('method: $method, ')
          ..write('endpoint: $endpoint, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('summaryTitle: $summaryTitle, ')
          ..write('status: $status, ')
          ..write('retryCount: $retryCount, ')
          ..write('lastError: $lastError, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $AutoBookkeepingRulesTable extends AutoBookkeepingRules
    with TableInfo<$AutoBookkeepingRulesTable, AutoBookkeepingRule> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AutoBookkeepingRulesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _ruleIdMeta = const VerificationMeta('ruleId');
  @override
  late final GeneratedColumn<String> ruleId = GeneratedColumn<String>(
    'rule_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _channelMeta = const VerificationMeta(
    'channel',
  );
  @override
  late final GeneratedColumn<String> channel = GeneratedColumn<String>(
    'channel',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _ruleJsonMeta = const VerificationMeta(
    'ruleJson',
  );
  @override
  late final GeneratedColumn<String> ruleJson = GeneratedColumn<String>(
    'rule_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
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
    ruleId,
    channel,
    name,
    enabled,
    ruleJson,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'auto_bookkeeping_rules';
  @override
  VerificationContext validateIntegrity(
    Insertable<AutoBookkeepingRule> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('rule_id')) {
      context.handle(
        _ruleIdMeta,
        ruleId.isAcceptableOrUnknown(data['rule_id']!, _ruleIdMeta),
      );
    } else if (isInserting) {
      context.missing(_ruleIdMeta);
    }
    if (data.containsKey('channel')) {
      context.handle(
        _channelMeta,
        channel.isAcceptableOrUnknown(data['channel']!, _channelMeta),
      );
    } else if (isInserting) {
      context.missing(_channelMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('rule_json')) {
      context.handle(
        _ruleJsonMeta,
        ruleJson.isAcceptableOrUnknown(data['rule_json']!, _ruleJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_ruleJsonMeta);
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
  Set<GeneratedColumn> get $primaryKey => {ruleId};
  @override
  AutoBookkeepingRule map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AutoBookkeepingRule(
      ruleId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rule_id'],
      )!,
      channel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}channel'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      ruleJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rule_json'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AutoBookkeepingRulesTable createAlias(String alias) {
    return $AutoBookkeepingRulesTable(attachedDatabase, alias);
  }
}

class AutoBookkeepingRule extends DataClass
    implements Insertable<AutoBookkeepingRule> {
  final String ruleId;
  final String channel;
  final String name;
  final bool enabled;
  final String ruleJson;
  final DateTime updatedAt;
  const AutoBookkeepingRule({
    required this.ruleId,
    required this.channel,
    required this.name,
    required this.enabled,
    required this.ruleJson,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['rule_id'] = Variable<String>(ruleId);
    map['channel'] = Variable<String>(channel);
    map['name'] = Variable<String>(name);
    map['enabled'] = Variable<bool>(enabled);
    map['rule_json'] = Variable<String>(ruleJson);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  AutoBookkeepingRulesCompanion toCompanion(bool nullToAbsent) {
    return AutoBookkeepingRulesCompanion(
      ruleId: Value(ruleId),
      channel: Value(channel),
      name: Value(name),
      enabled: Value(enabled),
      ruleJson: Value(ruleJson),
      updatedAt: Value(updatedAt),
    );
  }

  factory AutoBookkeepingRule.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AutoBookkeepingRule(
      ruleId: serializer.fromJson<String>(json['ruleId']),
      channel: serializer.fromJson<String>(json['channel']),
      name: serializer.fromJson<String>(json['name']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      ruleJson: serializer.fromJson<String>(json['ruleJson']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'ruleId': serializer.toJson<String>(ruleId),
      'channel': serializer.toJson<String>(channel),
      'name': serializer.toJson<String>(name),
      'enabled': serializer.toJson<bool>(enabled),
      'ruleJson': serializer.toJson<String>(ruleJson),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  AutoBookkeepingRule copyWith({
    String? ruleId,
    String? channel,
    String? name,
    bool? enabled,
    String? ruleJson,
    DateTime? updatedAt,
  }) => AutoBookkeepingRule(
    ruleId: ruleId ?? this.ruleId,
    channel: channel ?? this.channel,
    name: name ?? this.name,
    enabled: enabled ?? this.enabled,
    ruleJson: ruleJson ?? this.ruleJson,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AutoBookkeepingRule copyWithCompanion(AutoBookkeepingRulesCompanion data) {
    return AutoBookkeepingRule(
      ruleId: data.ruleId.present ? data.ruleId.value : this.ruleId,
      channel: data.channel.present ? data.channel.value : this.channel,
      name: data.name.present ? data.name.value : this.name,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      ruleJson: data.ruleJson.present ? data.ruleJson.value : this.ruleJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AutoBookkeepingRule(')
          ..write('ruleId: $ruleId, ')
          ..write('channel: $channel, ')
          ..write('name: $name, ')
          ..write('enabled: $enabled, ')
          ..write('ruleJson: $ruleJson, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(ruleId, channel, name, enabled, ruleJson, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AutoBookkeepingRule &&
          other.ruleId == this.ruleId &&
          other.channel == this.channel &&
          other.name == this.name &&
          other.enabled == this.enabled &&
          other.ruleJson == this.ruleJson &&
          other.updatedAt == this.updatedAt);
}

class AutoBookkeepingRulesCompanion
    extends UpdateCompanion<AutoBookkeepingRule> {
  final Value<String> ruleId;
  final Value<String> channel;
  final Value<String> name;
  final Value<bool> enabled;
  final Value<String> ruleJson;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const AutoBookkeepingRulesCompanion({
    this.ruleId = const Value.absent(),
    this.channel = const Value.absent(),
    this.name = const Value.absent(),
    this.enabled = const Value.absent(),
    this.ruleJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AutoBookkeepingRulesCompanion.insert({
    required String ruleId,
    required String channel,
    required String name,
    this.enabled = const Value.absent(),
    required String ruleJson,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : ruleId = Value(ruleId),
       channel = Value(channel),
       name = Value(name),
       ruleJson = Value(ruleJson),
       updatedAt = Value(updatedAt);
  static Insertable<AutoBookkeepingRule> custom({
    Expression<String>? ruleId,
    Expression<String>? channel,
    Expression<String>? name,
    Expression<bool>? enabled,
    Expression<String>? ruleJson,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (ruleId != null) 'rule_id': ruleId,
      if (channel != null) 'channel': channel,
      if (name != null) 'name': name,
      if (enabled != null) 'enabled': enabled,
      if (ruleJson != null) 'rule_json': ruleJson,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AutoBookkeepingRulesCompanion copyWith({
    Value<String>? ruleId,
    Value<String>? channel,
    Value<String>? name,
    Value<bool>? enabled,
    Value<String>? ruleJson,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return AutoBookkeepingRulesCompanion(
      ruleId: ruleId ?? this.ruleId,
      channel: channel ?? this.channel,
      name: name ?? this.name,
      enabled: enabled ?? this.enabled,
      ruleJson: ruleJson ?? this.ruleJson,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (ruleId.present) {
      map['rule_id'] = Variable<String>(ruleId.value);
    }
    if (channel.present) {
      map['channel'] = Variable<String>(channel.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (ruleJson.present) {
      map['rule_json'] = Variable<String>(ruleJson.value);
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
    return (StringBuffer('AutoBookkeepingRulesCompanion(')
          ..write('ruleId: $ruleId, ')
          ..write('channel: $channel, ')
          ..write('name: $name, ')
          ..write('enabled: $enabled, ')
          ..write('ruleJson: $ruleJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ApiCacheEntriesTable apiCacheEntries = $ApiCacheEntriesTable(
    this,
  );
  late final $OfflineOutboxEntriesTable offlineOutboxEntries =
      $OfflineOutboxEntriesTable(this);
  late final $AutoBookkeepingRulesTable autoBookkeepingRules =
      $AutoBookkeepingRulesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    apiCacheEntries,
    offlineOutboxEntries,
    autoBookkeepingRules,
  ];
}

typedef $$ApiCacheEntriesTableCreateCompanionBuilder =
    ApiCacheEntriesCompanion Function({
      required String cacheKey,
      required String category,
      required String payloadJson,
      required DateTime updatedAt,
      Value<DateTime?> expiresAt,
      Value<int> rowid,
    });
typedef $$ApiCacheEntriesTableUpdateCompanionBuilder =
    ApiCacheEntriesCompanion Function({
      Value<String> cacheKey,
      Value<String> category,
      Value<String> payloadJson,
      Value<DateTime> updatedAt,
      Value<DateTime?> expiresAt,
      Value<int> rowid,
    });

class $$ApiCacheEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $ApiCacheEntriesTable> {
  $$ApiCacheEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get cacheKey => $composableBuilder(
    column: $table.cacheKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ApiCacheEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $ApiCacheEntriesTable> {
  $$ApiCacheEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get cacheKey => $composableBuilder(
    column: $table.cacheKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ApiCacheEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ApiCacheEntriesTable> {
  $$ApiCacheEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get cacheKey =>
      $composableBuilder(column: $table.cacheKey, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);
}

class $$ApiCacheEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ApiCacheEntriesTable,
          ApiCacheEntry,
          $$ApiCacheEntriesTableFilterComposer,
          $$ApiCacheEntriesTableOrderingComposer,
          $$ApiCacheEntriesTableAnnotationComposer,
          $$ApiCacheEntriesTableCreateCompanionBuilder,
          $$ApiCacheEntriesTableUpdateCompanionBuilder,
          (
            ApiCacheEntry,
            BaseReferences<_$AppDatabase, $ApiCacheEntriesTable, ApiCacheEntry>,
          ),
          ApiCacheEntry,
          PrefetchHooks Function()
        > {
  $$ApiCacheEntriesTableTableManager(
    _$AppDatabase db,
    $ApiCacheEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ApiCacheEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ApiCacheEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ApiCacheEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> cacheKey = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> expiresAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ApiCacheEntriesCompanion(
                cacheKey: cacheKey,
                category: category,
                payloadJson: payloadJson,
                updatedAt: updatedAt,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String cacheKey,
                required String category,
                required String payloadJson,
                required DateTime updatedAt,
                Value<DateTime?> expiresAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ApiCacheEntriesCompanion.insert(
                cacheKey: cacheKey,
                category: category,
                payloadJson: payloadJson,
                updatedAt: updatedAt,
                expiresAt: expiresAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ApiCacheEntriesTable, ApiCacheEntry>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ApiCacheEntriesTable,
                    ApiCacheEntry
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ApiCacheEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ApiCacheEntriesTable,
      ApiCacheEntry,
      $$ApiCacheEntriesTableFilterComposer,
      $$ApiCacheEntriesTableOrderingComposer,
      $$ApiCacheEntriesTableAnnotationComposer,
      $$ApiCacheEntriesTableCreateCompanionBuilder,
      $$ApiCacheEntriesTableUpdateCompanionBuilder,
      (
        ApiCacheEntry,
        BaseReferences<_$AppDatabase, $ApiCacheEntriesTable, ApiCacheEntry>,
      ),
      ApiCacheEntry,
      PrefetchHooks Function()
    >;
typedef $$OfflineOutboxEntriesTableCreateCompanionBuilder =
    OfflineOutboxEntriesCompanion Function({
      Value<int> id,
      required String idempotencyKey,
      Value<String> method,
      required String endpoint,
      required String payloadJson,
      required String summaryTitle,
      Value<String> status,
      Value<int> retryCount,
      Value<String?> lastError,
      required DateTime createdAt,
      required DateTime updatedAt,
    });
typedef $$OfflineOutboxEntriesTableUpdateCompanionBuilder =
    OfflineOutboxEntriesCompanion Function({
      Value<int> id,
      Value<String> idempotencyKey,
      Value<String> method,
      Value<String> endpoint,
      Value<String> payloadJson,
      Value<String> summaryTitle,
      Value<String> status,
      Value<int> retryCount,
      Value<String?> lastError,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

class $$OfflineOutboxEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $OfflineOutboxEntriesTable> {
  $$OfflineOutboxEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get idempotencyKey => $composableBuilder(
    column: $table.idempotencyKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get method => $composableBuilder(
    column: $table.method,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endpoint => $composableBuilder(
    column: $table.endpoint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summaryTitle => $composableBuilder(
    column: $table.summaryTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OfflineOutboxEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $OfflineOutboxEntriesTable> {
  $$OfflineOutboxEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get idempotencyKey => $composableBuilder(
    column: $table.idempotencyKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get method => $composableBuilder(
    column: $table.method,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endpoint => $composableBuilder(
    column: $table.endpoint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summaryTitle => $composableBuilder(
    column: $table.summaryTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OfflineOutboxEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $OfflineOutboxEntriesTable> {
  $$OfflineOutboxEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get idempotencyKey => $composableBuilder(
    column: $table.idempotencyKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get method =>
      $composableBuilder(column: $table.method, builder: (column) => column);

  GeneratedColumn<String> get endpoint =>
      $composableBuilder(column: $table.endpoint, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get summaryTitle => $composableBuilder(
    column: $table.summaryTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$OfflineOutboxEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $OfflineOutboxEntriesTable,
          OfflineOutboxEntry,
          $$OfflineOutboxEntriesTableFilterComposer,
          $$OfflineOutboxEntriesTableOrderingComposer,
          $$OfflineOutboxEntriesTableAnnotationComposer,
          $$OfflineOutboxEntriesTableCreateCompanionBuilder,
          $$OfflineOutboxEntriesTableUpdateCompanionBuilder,
          (
            OfflineOutboxEntry,
            BaseReferences<
              _$AppDatabase,
              $OfflineOutboxEntriesTable,
              OfflineOutboxEntry
            >,
          ),
          OfflineOutboxEntry,
          PrefetchHooks Function()
        > {
  $$OfflineOutboxEntriesTableTableManager(
    _$AppDatabase db,
    $OfflineOutboxEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OfflineOutboxEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OfflineOutboxEntriesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$OfflineOutboxEntriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> idempotencyKey = const Value.absent(),
                Value<String> method = const Value.absent(),
                Value<String> endpoint = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<String> summaryTitle = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> retryCount = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => OfflineOutboxEntriesCompanion(
                id: id,
                idempotencyKey: idempotencyKey,
                method: method,
                endpoint: endpoint,
                payloadJson: payloadJson,
                summaryTitle: summaryTitle,
                status: status,
                retryCount: retryCount,
                lastError: lastError,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String idempotencyKey,
                Value<String> method = const Value.absent(),
                required String endpoint,
                required String payloadJson,
                required String summaryTitle,
                Value<String> status = const Value.absent(),
                Value<int> retryCount = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
              }) => OfflineOutboxEntriesCompanion.insert(
                id: id,
                idempotencyKey: idempotencyKey,
                method: method,
                endpoint: endpoint,
                payloadJson: payloadJson,
                summaryTitle: summaryTitle,
                status: status,
                retryCount: retryCount,
                lastError: lastError,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OfflineOutboxEntriesTable, OfflineOutboxEntry>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $OfflineOutboxEntriesTable,
                    OfflineOutboxEntry
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OfflineOutboxEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $OfflineOutboxEntriesTable,
      OfflineOutboxEntry,
      $$OfflineOutboxEntriesTableFilterComposer,
      $$OfflineOutboxEntriesTableOrderingComposer,
      $$OfflineOutboxEntriesTableAnnotationComposer,
      $$OfflineOutboxEntriesTableCreateCompanionBuilder,
      $$OfflineOutboxEntriesTableUpdateCompanionBuilder,
      (
        OfflineOutboxEntry,
        BaseReferences<
          _$AppDatabase,
          $OfflineOutboxEntriesTable,
          OfflineOutboxEntry
        >,
      ),
      OfflineOutboxEntry,
      PrefetchHooks Function()
    >;
typedef $$AutoBookkeepingRulesTableCreateCompanionBuilder =
    AutoBookkeepingRulesCompanion Function({
      required String ruleId,
      required String channel,
      required String name,
      Value<bool> enabled,
      required String ruleJson,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$AutoBookkeepingRulesTableUpdateCompanionBuilder =
    AutoBookkeepingRulesCompanion Function({
      Value<String> ruleId,
      Value<String> channel,
      Value<String> name,
      Value<bool> enabled,
      Value<String> ruleJson,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$AutoBookkeepingRulesTableFilterComposer
    extends Composer<_$AppDatabase, $AutoBookkeepingRulesTable> {
  $$AutoBookkeepingRulesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get ruleId => $composableBuilder(
    column: $table.ruleId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get channel => $composableBuilder(
    column: $table.channel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ruleJson => $composableBuilder(
    column: $table.ruleJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AutoBookkeepingRulesTableOrderingComposer
    extends Composer<_$AppDatabase, $AutoBookkeepingRulesTable> {
  $$AutoBookkeepingRulesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get ruleId => $composableBuilder(
    column: $table.ruleId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get channel => $composableBuilder(
    column: $table.channel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ruleJson => $composableBuilder(
    column: $table.ruleJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AutoBookkeepingRulesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AutoBookkeepingRulesTable> {
  $$AutoBookkeepingRulesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get ruleId =>
      $composableBuilder(column: $table.ruleId, builder: (column) => column);

  GeneratedColumn<String> get channel =>
      $composableBuilder(column: $table.channel, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<String> get ruleJson =>
      $composableBuilder(column: $table.ruleJson, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AutoBookkeepingRulesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AutoBookkeepingRulesTable,
          AutoBookkeepingRule,
          $$AutoBookkeepingRulesTableFilterComposer,
          $$AutoBookkeepingRulesTableOrderingComposer,
          $$AutoBookkeepingRulesTableAnnotationComposer,
          $$AutoBookkeepingRulesTableCreateCompanionBuilder,
          $$AutoBookkeepingRulesTableUpdateCompanionBuilder,
          (
            AutoBookkeepingRule,
            BaseReferences<
              _$AppDatabase,
              $AutoBookkeepingRulesTable,
              AutoBookkeepingRule
            >,
          ),
          AutoBookkeepingRule,
          PrefetchHooks Function()
        > {
  $$AutoBookkeepingRulesTableTableManager(
    _$AppDatabase db,
    $AutoBookkeepingRulesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AutoBookkeepingRulesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AutoBookkeepingRulesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AutoBookkeepingRulesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> ruleId = const Value.absent(),
                Value<String> channel = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<String> ruleJson = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AutoBookkeepingRulesCompanion(
                ruleId: ruleId,
                channel: channel,
                name: name,
                enabled: enabled,
                ruleJson: ruleJson,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String ruleId,
                required String channel,
                required String name,
                Value<bool> enabled = const Value.absent(),
                required String ruleJson,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AutoBookkeepingRulesCompanion.insert(
                ruleId: ruleId,
                channel: channel,
                name: name,
                enabled: enabled,
                ruleJson: ruleJson,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AutoBookkeepingRulesTable, AutoBookkeepingRule>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $AutoBookkeepingRulesTable,
                    AutoBookkeepingRule
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AutoBookkeepingRulesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AutoBookkeepingRulesTable,
      AutoBookkeepingRule,
      $$AutoBookkeepingRulesTableFilterComposer,
      $$AutoBookkeepingRulesTableOrderingComposer,
      $$AutoBookkeepingRulesTableAnnotationComposer,
      $$AutoBookkeepingRulesTableCreateCompanionBuilder,
      $$AutoBookkeepingRulesTableUpdateCompanionBuilder,
      (
        AutoBookkeepingRule,
        BaseReferences<
          _$AppDatabase,
          $AutoBookkeepingRulesTable,
          AutoBookkeepingRule
        >,
      ),
      AutoBookkeepingRule,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ApiCacheEntriesTableTableManager get apiCacheEntries =>
      $$ApiCacheEntriesTableTableManager(_db, _db.apiCacheEntries);
  $$OfflineOutboxEntriesTableTableManager get offlineOutboxEntries =>
      $$OfflineOutboxEntriesTableTableManager(_db, _db.offlineOutboxEntries);
  $$AutoBookkeepingRulesTableTableManager get autoBookkeepingRules =>
      $$AutoBookkeepingRulesTableTableManager(_db, _db.autoBookkeepingRules);
}

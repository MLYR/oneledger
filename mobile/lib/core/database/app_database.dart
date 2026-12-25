import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// 读接口 JSON 本地缓存表（支持总览、持仓、流水、账户冷启动秒开）。
class ApiCacheEntries extends Table {
  TextColumn get cacheKey => text()();
  TextColumn get category => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get expiresAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {cacheKey};
}

/// 离线记账 Outbox 队列表（断网写入，联网后携带持久化 Idempotency-Key 静默补发）。
class OfflineOutboxEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get idempotencyKey => text().unique()();
  TextColumn get method => text().withDefault(const Constant('POST'))();
  TextColumn get endpoint => text()();
  TextColumn get payloadJson => text()();
  TextColumn get summaryTitle => text()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// 自动记账本地 JSON 规则表（为 P2-M5 微信/支付宝/银行规则引擎预留）。
class AutoBookkeepingRules extends Table {
  TextColumn get ruleId => text()();
  TextColumn get channel => text()();
  TextColumn get name => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get ruleJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {ruleId};
}

/// Outbox 任务状态常量。
class OutboxStatus {
  const OutboxStatus._();

  static const String pending = 'pending';
  static const String syncing = 'syncing';
  static const String failed = 'failed';
  static const String synced = 'synced';
}

@DriftDatabase(
  tables: [
    ApiCacheEntries,
    OfflineOutboxEntries,
    AutoBookkeepingRules,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  // --- ApiCacheEntries 读写辅助 ---

  Future<void> putCache({
    required String cacheKey,
    required String category,
    required String payloadJson,
    Duration? ttl,
  }) async {
    final now = DateTime.now();
    await into(apiCacheEntries).insertOnConflictUpdate(
      ApiCacheEntriesCompanion.insert(
        cacheKey: cacheKey,
        category: category,
        payloadJson: payloadJson,
        updatedAt: now,
        expiresAt: Value(ttl != null ? now.add(ttl) : null),
      ),
    );
  }

  Future<ApiCacheEntry?> getCache(String cacheKey) {
    return (select(apiCacheEntries)
          ..where((t) => t.cacheKey.equals(cacheKey)))
        .getSingleOrNull();
  }

  Future<int> invalidateCacheCategory(String category) {
    return (delete(apiCacheEntries)
          ..where((t) => t.category.equals(category)))
        .go();
  }

  Future<int> clearAllCache() => delete(apiCacheEntries).go();

  Future<int> countCacheEntries() async {
    final rows = await select(apiCacheEntries).get();
    return rows.length;
  }

  // --- OfflineOutboxEntries 读写辅助 ---

  Future<int> enqueueOutbox({
    required String idempotencyKey,
    required String endpoint,
    required String payloadJson,
    required String summaryTitle,
    String method = 'POST',
  }) {
    final now = DateTime.now();
    return into(offlineOutboxEntries).insert(
      OfflineOutboxEntriesCompanion.insert(
        idempotencyKey: idempotencyKey,
        method: Value(method),
        endpoint: endpoint,
        payloadJson: payloadJson,
        summaryTitle: summaryTitle,
        status: const Value(OutboxStatus.pending),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<List<OfflineOutboxEntry>> listPendingOutbox() {
    return (select(offlineOutboxEntries)
          ..where(
            (t) =>
                t.status.equals(OutboxStatus.pending) |
                t.status.equals(OutboxStatus.failed),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// 将上次进程强杀后滞留在 `syncing` 状态的条目复位为 `pending`，防止丢单。
  Future<int> recoverStuckSyncingOutbox() {
    return (update(offlineOutboxEntries)
          ..where((t) => t.status.equals(OutboxStatus.syncing)))
        .write(
      OfflineOutboxEntriesCompanion(
        status: const Value(OutboxStatus.pending),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Stream<int> watchPendingOutboxCount() {
    final query = select(offlineOutboxEntries)
      ..where(
        (t) =>
            t.status.equals(OutboxStatus.pending) |
            t.status.equals(OutboxStatus.failed) |
            t.status.equals(OutboxStatus.syncing),
      );
    return query.watch().map((rows) => rows.length);
  }

  Future<void> markOutboxSyncing(int id) async {
    await (update(offlineOutboxEntries)..where((t) => t.id.equals(id))).write(
      OfflineOutboxEntriesCompanion(
        status: const Value(OutboxStatus.syncing),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> markOutboxSynced(int id) async {
    await (update(offlineOutboxEntries)..where((t) => t.id.equals(id))).write(
      OfflineOutboxEntriesCompanion(
        status: const Value(OutboxStatus.synced),
        lastError: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> markOutboxFailed(int id, String errorMessage) async {
    final existing = await (select(offlineOutboxEntries)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    final nextRetry = (existing?.retryCount ?? 0) + 1;
    await (update(offlineOutboxEntries)..where((t) => t.id.equals(id))).write(
      OfflineOutboxEntriesCompanion(
        status: const Value(OutboxStatus.failed),
        retryCount: Value(nextRetry),
        lastError: Value(errorMessage),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> deleteOutboxEntry(int id) {
    return (delete(offlineOutboxEntries)..where((t) => t.id.equals(id))).go();
  }

  Future<int> purgeSyncedOutbox() {
    return (delete(offlineOutboxEntries)
          ..where((t) => t.status.equals(OutboxStatus.synced)))
        .go();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'oneledger_mobile.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

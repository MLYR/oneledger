// Drift SQLite 本地数据库定义：包含读缓存、离线 Outbox 队列与自动记账规则三张表。
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// 读接口 JSON 本地缓存表（支持总览、持仓、流水、账户冷启动秒开）。
class ApiCacheEntries extends Table {
  /// 缓存主键（通常为接口路径 + 查询参数组合）。
  TextColumn get cacheKey => text()();

  /// 业务分组标识（如 overview / accounts / ledger），用于按域精准失效。
  TextColumn get category => text()();

  /// 序列化后的响应 JSON 原文。
  TextColumn get payloadJson => text()();

  /// 缓存最后写入时间（本地时间）。
  DateTimeColumn get updatedAt => dateTime()();

  /// 缓存过期时间；为空表示不自动过期，仅手动或业务变更时失效。
  DateTimeColumn get expiresAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {cacheKey};
}

/// 离线记账 Outbox 队列表（断网写入，联网后携带持久化 Idempotency-Key 静默补发）。
class OfflineOutboxEntries extends Table {
  /// 自增主键 ID。
  IntColumn get id => integer().autoIncrement()();

  /// 持久化幂等键（UUID，唯一约束），确保重试与进程崩溃恢复时不重复入账。
  TextColumn get idempotencyKey => text().unique()();

  /// HTTP 请求方法，默认 `'POST'`。
  TextColumn get method => text().withDefault(const Constant('POST'))();

  /// 目标后端接口相对路径（如 `/transactions`）。
  TextColumn get endpoint => text()();

  /// 待补发请求体的 JSON 字符串。
  TextColumn get payloadJson => text()();

  /// 用于列表与退出确认弹窗展示的简短账单摘要。
  TextColumn get summaryTitle => text()();

  /// 任务状态：`pending`（待发）/ `syncing`（发送中）/ `failed`（失败待重试）/ `synced`（已同步），默认 `pending`。
  TextColumn get status => text().withDefault(const Constant('pending'))();

  /// 累计失败重试次数，默认 `0`。
  IntColumn get retryCount => integer().withDefault(const Constant(0))();

  /// 最近一次同步失败的错误提示，成功同步后清空。
  TextColumn get lastError => text().nullable()();

  /// 任务入队创建时间（补发按此升序保证先后顺序）。
  DateTimeColumn get createdAt => dateTime()();

  /// 任务状态最后更新时间。
  DateTimeColumn get updatedAt => dateTime()();
}

/// 自动记账本地 JSON 规则表（用于微信/支付宝/银行/云闪付本地匹配与账户/分类映射）。
class AutoBookkeepingRules extends Table {
  /// 规则唯一标识主键。
  TextColumn get ruleId => text()();

  /// 采集通道或来源标识（如 `wechat` / `alipay` / `bank` / `unionpay`）。
  TextColumn get channel => text()();

  /// 规则可读名称。
  TextColumn get name => text()();

  /// 是否启用该规则，默认 `true`。
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  /// 规则匹配条件与目标字段映射的 JSON 配置。
  TextColumn get ruleJson => text()();

  /// 规则最后修改时间。
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {ruleId};
}

/// Outbox 任务状态常量。
class OutboxStatus {
  const OutboxStatus._();

  /// 待发送。
  static const String pending = 'pending';

  /// 正在发送（若进程被强杀遗留此状态，下次 flush 前由恢复逻辑复位为 `pending`）。
  static const String syncing = 'syncing';

  /// 发送失败，保留等待下次重试。
  static const String failed = 'failed';

  /// 已成功同步至服务端（批次结束时统一清理）。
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

  /// 写入或覆盖指定键的 JSON 缓存，可选设置相对过期时长 [ttl]。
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

  /// 读取指定缓存键记录；不存在返回 null。
  Future<ApiCacheEntry?> getCache(String cacheKey) {
    return (select(apiCacheEntries)
          ..where((t) => t.cacheKey.equals(cacheKey)))
        .getSingleOrNull();
  }

  /// 按业务分组批量清理缓存，返回删除条数。
  Future<int> invalidateCacheCategory(String category) {
    return (delete(apiCacheEntries)
          ..where((t) => t.category.equals(category)))
        .go();
  }

  /// 清空全部离线读缓存（如退出登录时）。
  Future<int> clearAllCache() => delete(apiCacheEntries).go();

  /// 统计当前缓存条目总数。
  Future<int> countCacheEntries() async {
    final rows = await select(apiCacheEntries).get();
    return rows.length;
  }

  // --- OfflineOutboxEntries 读写辅助 ---

  /// 将离线写操作入队（初始状态为 `pending`），返回自增行 ID。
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

  /// 按创建时间升序查询所有待发或上次失败的 Outbox 任务。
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

  /// 实时流式监听尚未同步完成的任务数（含 `pending`、`failed` 与 `syncing`）。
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

  /// 标记条目进入发送中状态。
  Future<void> markOutboxSyncing(int id) async {
    await (update(offlineOutboxEntries)..where((t) => t.id.equals(id))).write(
      OfflineOutboxEntriesCompanion(
        status: const Value(OutboxStatus.syncing),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// 标记条目已成功同步并清空历史错误信息。
  Future<void> markOutboxSynced(int id) async {
    await (update(offlineOutboxEntries)..where((t) => t.id.equals(id))).write(
      OfflineOutboxEntriesCompanion(
        status: const Value(OutboxStatus.synced),
        lastError: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// 标记条目同步失败，递增 `retryCount` 并记录 [errorMessage]。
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

  /// 删除指定 ID 的 Outbox 条目（如用户手动丢弃）。
  Future<int> deleteOutboxEntry(int id) {
    return (delete(offlineOutboxEntries)..where((t) => t.id.equals(id))).go();
  }

  /// 批量清理已同步完成的 Outbox 记录。
  Future<int> purgeSyncedOutbox() {
    return (delete(offlineOutboxEntries)
          ..where((t) => t.status.equals(OutboxStatus.synced)))
        .go();
  }
}

/// 在应用文档目录下延迟打开后台 Isolate SQLite 连接。
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'oneledger_mobile.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/money/money_utils.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../shared/date_range_state.dart';
import 'ledger_models.dart';

export 'ledger_repository_ops.dart';

/// 消费账本数据仓库：读接口接入 Drift JSON 缓存兜底，记账写入在断网时入 Outbox 防丢单。
class LedgerRepository {
  LedgerRepository({
    required this.dio,
    required AppDatabase database,
    Uuid? uuid,
  })  : _database = database,
        _uuid = uuid ?? const Uuid();

  static const _cacheCategory = 'ledger';

  final Dio dio;
  final AppDatabase _database;
  final Uuid _uuid;
  final Map<String, Future<dynamic>> _inFlight = <String, Future<dynamic>>{};

  Future<void> invalidateLedgerCache() =>
      _database.invalidateCacheCategory(_cacheCategory);

  Future<List<AccountOption>> fetchAccounts({bool includeArchived = false}) {
    return getWithCache<List<AccountOption>>(
      cacheKey: 'ledger:accounts:$includeArchived',
      request: () => dio.get<List<dynamic>>(
        '/accounts',
        queryParameters: <String, dynamic>{
          'include_archived': includeArchived,
        },
      ),
      parser: (raw) => raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(AccountOption.fromJson)
              .toList(growable: false)
          : const <AccountOption>[],
      fallback: '加载账户列表失败',
    );
  }

  Future<List<CategoryNode>> fetchCategories({String? flowType}) {
    return getWithCache<List<CategoryNode>>(
      cacheKey: 'ledger:categories:${flowType ?? 'all'}',
      request: () => dio.get<List<dynamic>>(
        '/categories',
        queryParameters: <String, dynamic>{
          if (flowType != null && flowType.isNotEmpty) 'flow_type': flowType,
        },
      ),
      parser: (raw) => raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(CategoryNode.fromJson)
              .toList(growable: false)
          : const <CategoryNode>[],
      fallback: '加载分类列表失败',
    );
  }

  Future<LedgerTransactionPage> fetchTransactions({
    DateTime? start,
    DateTime? end,
    String? accountId,
    String? categoryId,
    String? txType,
    String? tag,
    String? q,
    int page = 1,
    int pageSize = 200,
  }) {
    final startIso = start != null
        ? DateTime(start.year, start.month, start.day, 0, 0, 0)
            .toUtc()
            .toIso8601String()
        : null;
    final endIso = end != null
        ? DateTime(end.year, end.month, end.day, 23, 59, 59, 999)
            .toUtc()
            .toIso8601String()
        : null;
    final cacheKey =
        'ledger:tx:${start != null ? DateRangeFilter.formatYmd(start) : 'all'}'
        ':${end != null ? DateRangeFilter.formatYmd(end) : 'all'}'
        ':${accountId ?? ''}:${categoryId ?? ''}:${txType ?? ''}:'
        '${tag ?? ''}:${q ?? ''}:$page:$pageSize';

    return getWithCache<LedgerTransactionPage>(
      cacheKey: cacheKey,
      request: () => dio.get<Map<String, dynamic>>(
        '/transactions',
        queryParameters: <String, dynamic>{
          'start': ?startIso,
          'end': ?endIso,
          if (accountId != null && accountId.isNotEmpty)
            'account_id': accountId,
          if (categoryId != null && categoryId.isNotEmpty)
            'category_id': categoryId,
          if (txType != null && txType.isNotEmpty) 'tx_type': txType,
          if (tag != null && tag.isNotEmpty) 'tag': tag,
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
          'page': page,
          'page_size': pageSize,
        },
      ),
      parser: (raw) => LedgerTransactionPage.fromJson(
        raw is Map<String, dynamic> ? raw : const <String, dynamic>{},
      ),
      fallback: '加载账单流水失败',
    );
  }

  /// 创建交易流水：自动附带 UUID `Idempotency-Key`；遇网络异常/超时时写入 Outbox 队列表。
  Future<LedgerWriteResult> createTransaction({
    required String txType,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    required Decimal amount,
    String? currency,
    required DateTime occurredAt,
    String? note,
    List<String> tags = const <String>[],
    String source = 'manual',
    String? summaryTitle,
    String? idempotencyKey,
    bool allowOfflineQueue = true,
  }) async {
    final resolvedKey = (idempotencyKey != null && idempotencyKey.isNotEmpty)
        ? idempotencyKey
        : _uuid.v4();
    final body = <String, dynamic>{
      'tx_type': txType,
      'account_id': accountId,
      if (txType == 'transfer' && toAccountId != null)
        'to_account_id': toAccountId,
      if (txType != 'transfer' && categoryId != null) 'category_id': categoryId,
      'amount': MoneyUtils.toApiString(amount, maxFractionDigits: 2),
      if (currency != null && currency.isNotEmpty)
        'currency': currency.toUpperCase(),
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'tags': tags,
      'source': source,
    };

    try {
      final resp = await dio.post<Map<String, dynamic>>(
        '/transactions',
        data: body,
        options: Options(
          headers: <String, dynamic>{
            ApiHeaders.idempotencyKey: resolvedKey,
          },
        ),
      );
      await invalidateLedgerCache();
      return LedgerWriteResult(
        transaction: LedgerTransaction.fromJson(
          resp.data ?? const <String, dynamic>{},
        ),
        message: '记账成功',
      );
    } on DioException catch (e) {
      final apiError = ApiException.fromDio(e);
      if (allowOfflineQueue && apiError.isNetworkError) {
        final typeZh = switch (txType) {
          'income' => '收入',
          'transfer' => '转账',
          _ => '支出',
        };
        final title = summaryTitle ??
            '$typeZh ${MoneyUtils.formatCurrency(amount, currency: currency ?? 'CNY')}';
        await _database.enqueueOutbox(
          idempotencyKey: resolvedKey,
          endpoint: '/transactions',
          payloadJson: jsonEncode(body),
          summaryTitle: title,
        );
        return const LedgerWriteResult(
          queuedOffline: true,
          message: '已离线暂存待发队列',
        );
      }
      throw apiError;
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(message: '保存交易失败', code: 'UNKNOWN_ERROR');
    }
  }

  Future<LedgerTransaction> updateTransaction(
    String txId, {
    String? txType,
    String? accountId,
    String? toAccountId,
    String? categoryId,
    bool includeCategoryId = false,
    Decimal? amount,
    DateTime? occurredAt,
    String? note,
  }) {
    return guard(() async {
      final body = <String, dynamic>{
        'tx_type': ?txType,
        'account_id': ?accountId,
        'to_account_id': ?toAccountId,
        if (includeCategoryId || categoryId != null) 'category_id': categoryId,
        if (amount != null)
          'amount': MoneyUtils.toApiString(amount, maxFractionDigits: 2),
        if (occurredAt != null)
          'occurred_at': occurredAt.toUtc().toIso8601String(),
        if (note != null) 'note': note.trim(),
      };
      final resp = await dio.patch<Map<String, dynamic>>(
        '/transactions/$txId',
        data: body,
      );
      await invalidateLedgerCache();
      return LedgerTransaction.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '更新交易失败');
  }

  Future<void> deleteTransaction(String txId) {
    return guard(() async {
      await dio.delete<void>('/transactions/$txId');
      await invalidateLedgerCache();
    }, fallback: '删除交易失败');
  }

  Future<T> getWithCache<T>({
    required String cacheKey,
    required Future<Response<dynamic>> Function() request,
    required T Function(dynamic raw) parser,
    required String fallback,
  }) {
    // 并发同 cacheKey 的读请求复用同一在途 Future，避免弱网通道被重复拉取挤爆。
    final existing = _inFlight[cacheKey];
    if (existing != null) return existing as Future<T>;
    late final Future<T> future;
    future = _executeGetWithCache<T>(
      cacheKey: cacheKey,
      request: request,
      parser: parser,
      fallback: fallback,
    ).whenComplete(() {
      if (identical(_inFlight[cacheKey], future)) {
        _inFlight.remove(cacheKey);
      }
    });
    _inFlight[cacheKey] = future;
    return future;
  }

  Future<T> _executeGetWithCache<T>({
    required String cacheKey,
    required Future<Response<dynamic>> Function() request,
    required T Function(dynamic raw) parser,
    required String fallback,
  }) async {
    try {
      final resp = await request();
      final data = resp.data;
      await _database.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
      );
      return parser(data);
    } on DioException catch (e) {
      final apiError = ApiException.fromDio(e);
      if (apiError.isNetworkError) {
        final cached = await _database.getCache(cacheKey);
        if (cached != null) return parser(jsonDecode(cached.payloadJson));
      }
      throw apiError;
    } on ApiException {
      rethrow;
    } catch (_) {
      final cached = await _database.getCache(cacheKey);
      if (cached != null) return parser(jsonDecode(cached.payloadJson));
      throw ApiException(message: fallback, code: 'UNKNOWN_ERROR');
    }
  }

  Future<T> guard<T>(
    Future<T> Function() action, {
    required String fallback,
  }) async {
    try {
      return await action();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(message: fallback, code: 'UNKNOWN_ERROR');
    }
  }
}

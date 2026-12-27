import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';

import '../../core/database/app_database.dart';
import '../../core/money/money_utils.dart';
import '../../core/network/api_exception.dart';
import 'futures_models.dart';
import 'investment_models.dart';
import 'position_detail_models.dart';

/// 投资持仓、交易流水、QDII 估值与币安合约仓库（读接口接入 Drift 离线缓存）。
class InvestmentRepository {
  const InvestmentRepository(this._dio, this._db);

  final Dio _dio;
  final AppDatabase _db;

  static const String _cacheCategory = 'investments';

  /// 强制触发后端刷新行情并回写缓存（单笔超时预算由后端 5s 控制器约束）。
  Future<PositionsResponse> fetchPositions({
    bool includeClosed = false,
    bool forceRefresh = false,
  }) async {
    final cacheKey = 'positions:$includeClosed';
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/positions',
        queryParameters: <String, dynamic>{
          'include_closed': includeClosed,
          'force_refresh': forceRefresh,
        },
      );
      final data = resp.data ?? const <String, dynamic>{};
      // 读接口优先回写 3 分钟短 TTL 缓存；断网异常时回退本地缓存并标记 fromCache=true。
      await _db.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
        ttl: const Duration(minutes: 3),
      );
      return PositionsResponse.fromJson(data);
    } on DioException catch (err) {
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return PositionsResponse.fromJson(cached, fromCache: true);
      }
      throw ApiException.fromDio(err);
    }
  }

  Future<PositionDetailData> fetchPositionDetail(
    String positionId, {
    bool forceRefresh = false,
  }) async {
    final cacheKey = 'position_detail:$positionId';
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/positions/$positionId/detail',
        queryParameters: <String, dynamic>{'force_refresh': forceRefresh},
      );
      final data = resp.data ?? const <String, dynamic>{};
      // 读接口优先回写 3 分钟短 TTL 缓存；断网异常时回退本地缓存并标记 fromCache=true。
      await _db.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
        ttl: const Duration(minutes: 3),
      );
      return PositionDetailData.fromJson(data);
    } on DioException catch (err) {
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return PositionDetailData.fromJson(cached, fromCache: true);
      }
      throw ApiException.fromDio(err);
    }
  }

  Future<void> createInvestmentTx({
    required String accountId,
    String? assetId,
    String? assetClass,
    String? symbol,
    String? assetName,
    required String eventType,
    required Decimal quantityDelta,
    required Decimal unitPrice,
    required Decimal fee,
    String? currency,
    required DateTime occurredAt,
    String? note,
    bool linkCashAccount = false,
    String? cashAccountId,
  }) async {
    await _guard(() async {
      final body = <String, dynamic>{
        'account_id': accountId,
        'event_type': eventType,
        'quantity_delta': MoneyUtils.toApiString(quantityDelta),
        'unit_price': MoneyUtils.toApiString(unitPrice),
        'fee': MoneyUtils.toApiString(fee),
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'link_cash_account': linkCashAccount,
      };
      if (assetId != null) body['asset_id'] = assetId;
      if (assetClass != null) body['asset_class'] = assetClass;
      if (symbol != null && symbol.trim().isNotEmpty) {
        body['symbol'] = symbol.trim().toUpperCase();
      }
      if (assetName != null && assetName.trim().isNotEmpty) {
        body['asset_name'] = assetName.trim();
      }
      if (currency != null) body['currency'] = currency.toUpperCase();
      if (note != null && note.trim().isNotEmpty) body['note'] = note.trim();
      if (linkCashAccount && cashAccountId != null) {
        body['cash_account_id'] = cashAccountId;
      }
      await _dio.post<Map<String, dynamic>>(
        '/investments/transactions',
        data: body,
      );
      await invalidateCaches();
    }, fallback: '记录投资流水失败');
  }

  Future<void> updateInvestmentTx(
    String txId, {
    String? eventType,
    Decimal? quantityDelta,
    Decimal? unitPrice,
    Decimal? fee,
    DateTime? occurredAt,
    String? note,
  }) async {
    await _guard(() async {
      final body = <String, dynamic>{};
      if (eventType != null) body['event_type'] = eventType;
      if (quantityDelta != null) {
        body['quantity_delta'] = MoneyUtils.toApiString(quantityDelta);
      }
      if (unitPrice != null) {
        body['unit_price'] = MoneyUtils.toApiString(unitPrice);
      }
      if (fee != null) body['fee'] = MoneyUtils.toApiString(fee);
      if (occurredAt != null) {
        body['occurred_at'] = occurredAt.toUtc().toIso8601String();
      }
      if (note != null) body['note'] = note.trim();
      await _dio.patch<Map<String, dynamic>>(
        '/investments/transactions/$txId',
        data: body,
      );
      await invalidateCaches();
    }, fallback: '更新投资流水失败');
  }

  Future<void> deleteInvestmentTx(String txId) async {
    await _guard(() async {
      await _dio.delete<void>('/investments/transactions/$txId');
      await invalidateCaches();
    }, fallback: '删除投资流水失败');
  }

  Future<String> movePositionAccount({
    required String positionId,
    required String targetAccountId,
    bool moveLinkedCashTxs = true,
  }) async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/positions/$positionId/move-account',
        data: <String, dynamic>{
          'target_account_id': targetAccountId,
          'move_linked_cash_txs': moveLinkedCashTxs,
        },
      );
      await invalidateCaches();
      return resp.data?['new_position_id']?.toString() ?? positionId;
    }, fallback: '迁移持仓账户失败');
  }

  Future<void> deletePosition(String positionId) async {
    await _guard(() async {
      await _dio.delete<void>('/positions/$positionId');
      await invalidateCaches();
    }, fallback: '删除持仓失败');
  }

  Future<QdiiConfigData> fetchQdiiConfig(
    String assetId, {
    bool forceRefresh = false,
  }) async {
    return _guard(() async {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/assets/$assetId/qdii-config',
        queryParameters: <String, dynamic>{'force_refresh': forceRefresh},
      );
      return QdiiConfigData.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '加载 QDII 配置失败');
  }

  Future<QdiiConfigData> updateQdiiConfig(
    String assetId, {
    required String mode,
    String? proxySymbol,
    String? proxyMarket,
    required Decimal equityRatio,
    required String fxPair,
  }) async {
    return _guard(() async {
      final resp = await _dio.put<Map<String, dynamic>>(
        '/assets/$assetId/qdii-config',
        data: <String, dynamic>{
          'mode': mode,
          'proxy_symbol':
              (proxySymbol != null && proxySymbol.trim().isNotEmpty)
                  ? proxySymbol.trim().toUpperCase()
                  : null,
          'proxy_market': proxyMarket,
          'equity_ratio':
              MoneyUtils.toApiString(equityRatio, maxFractionDigits: 4),
          'fx_pair': fxPair.trim().toUpperCase(),
        },
      );
      await invalidateCaches();
      return QdiiConfigData.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '保存 QDII 配置失败');
  }

  Future<QdiiConfigData> refreshQdiiTop10(String assetId) async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/assets/$assetId/qdii-config/refresh-top10',
      );
      await invalidateCaches();
      return QdiiConfigData.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '刷新重仓股失败');
  }

  Future<FuturesOverviewData> fetchFuturesOverview() async {
    const cacheKey = 'futures_overview';
    try {
      final resp = await _dio.get<Map<String, dynamic>>('/exchanges/futures');
      final data = resp.data ?? const <String, dynamic>{};
      // 读接口优先回写 3 分钟短 TTL 缓存；断网异常时回退本地缓存并标记 fromCache=true。
      await _db.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
        ttl: const Duration(minutes: 2),
      );
      return FuturesOverviewData.fromJson(data);
    } on DioException catch (err) {
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return FuturesOverviewData.fromJson(cached, fromCache: true);
      }
      throw ApiException.fromDio(err);
    }
  }

  Future<FuturesTradePage> fetchFuturesTrades({
    int page = 1,
    int pageSize = 30,
  }) async {
    final cacheKey = 'futures_trades:$page';
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/exchanges/futures/trades',
        queryParameters: <String, dynamic>{
          'page': page,
          'page_size': pageSize,
        },
      );
      final data = resp.data ?? const <String, dynamic>{};
      // 读接口优先回写 3 分钟短 TTL 缓存；断网异常时回退本地缓存并标记 fromCache=true。
      await _db.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
        ttl: const Duration(minutes: 3),
      );
      return FuturesTradePage.fromJson(data);
    } on DioException catch (err) {
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return FuturesTradePage.fromJson(cached, fromCache: true);
      }
      throw ApiException.fromDio(err);
    }
  }

  Future<FuturesIncomePage> fetchFuturesIncomes({
    int page = 1,
    int pageSize = 30,
  }) async {
    final cacheKey = 'futures_incomes:$page';
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/exchanges/futures/incomes',
        queryParameters: <String, dynamic>{
          'page': page,
          'page_size': pageSize,
        },
      );
      final data = resp.data ?? const <String, dynamic>{};
      // 读接口优先回写 3 分钟短 TTL 缓存；断网异常时回退本地缓存并标记 fromCache=true。
      await _db.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
        ttl: const Duration(minutes: 3),
      );
      return FuturesIncomePage.fromJson(data);
    } on DioException catch (err) {
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return FuturesIncomePage.fromJson(cached, fromCache: true);
      }
      throw ApiException.fromDio(err);
    }
  }

  Future<void> syncExchangeConnection(String connectionId) async {
    await _guard(() async {
      await _dio.post<Map<String, dynamic>>(
        '/exchanges/connections/$connectionId/sync',
      );
      await invalidateCaches();
    }, fallback: '同步币安连接失败');
  }

  Future<int> syncAllExchanges() async {
    return _guard(() async {
      final resp = await _dio.post<List<dynamic>>('/exchanges/sync-all');
      await invalidateCaches();
      return resp.data?.length ?? 0;
    }, fallback: '同步币安资产失败');
  }

  /// 持仓与资金账户联动紧密，任意写操作后同时失效 investments 与 accounts 两类读缓存。
  Future<void> invalidateCaches() async {
    await _db.invalidateCacheCategory(_cacheCategory);
    await _db.invalidateCacheCategory('accounts');
  }

  Future<Map<String, dynamic>?> _readJsonMap(String key) async {
    final entry = await _db.getCache(key);
    if (entry == null) return null;
    try {
      final decoded = jsonDecode(entry.payloadJson);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<T> _guard<T>(
    Future<T> Function() action, {
    required String fallback,
  }) async {
    try {
      return await action();
    } on DioException catch (err) {
      throw ApiException.fromDio(err);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(message: fallback, code: 'UNKNOWN_ERROR');
    }
  }
}

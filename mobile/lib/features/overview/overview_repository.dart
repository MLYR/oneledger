import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/database/app_database.dart';
import '../../core/network/api_exception.dart';
import '../shared/date_range_state.dart';
import 'overview_models.dart';

/// 总览与统计数据仓库（全接口接入 Drift 持久化缓存，支持冷启动秒开与弱网离线兜底）。
class OverviewRepository {
  const OverviewRepository({
    required Dio dio,
    required AppDatabase database,
  })  : _dio = dio,
        _db = database;

  final Dio _dio;
  final AppDatabase _db;

  static const _category = 'overview';
  static const _todayKey = 'overview:today';
  static const _defaultTtl = Duration(minutes: 10);

  String _trendsKey(DateRangeFilter range) =>
      'overview:trends:${range.queryKey}';

  String _investKey(DateRangeFilter range) =>
      'overview:invest:${range.queryKey}';

  String _expensesKey(DateRangeFilter range) =>
      'overview:expenses:${range.queryKey}';

  // --- 本地缓存读取（用于首帧秒开） ---

  Future<DashboardTodayData?> readCachedToday() =>
      _readCache(_todayKey, DashboardTodayData.fromJson);

  Future<DashboardTrendsData?> readCachedTrends(DateRangeFilter range) =>
      _readCache(_trendsKey(range), DashboardTrendsData.fromJson);

  Future<DashboardTrendsData?> readCachedInvestStats(DateRangeFilter range) =>
      _readCache(_investKey(range), DashboardTrendsData.fromJson);

  Future<DashboardExpensesData?> readCachedExpenses(DateRangeFilter range) =>
      _readCache(_expensesKey(range), DashboardExpensesData.fromJson);

  // --- 远程拉取（成功自动落库 Drift，失败回退缓存） ---

  Future<DashboardTodayData> fetchToday({bool forceRefresh = false}) {
    return _fetchAndCache(
      cacheKey: _todayKey,
      path: '/dashboard/today',
      query: <String, dynamic>{'force_refresh': forceRefresh},
      parser: DashboardTodayData.fromJson,
      fallbackMessage: '加载首页总览失败',
    );
  }

  Future<DashboardTrendsData> fetchTrends(DateRangeFilter range) {
    final query = range.isAll
        ? <String, dynamic>{'range': 'all'}
        : <String, dynamic>{
            'range': 'all',
            'start_date': range.startYmd,
            'end_date': range.endYmd,
          };
    return _fetchAndCache(
      cacheKey: _trendsKey(range),
      path: '/dashboard/trends',
      query: query,
      parser: DashboardTrendsData.fromJson,
      fallbackMessage: '加载资产走势失败',
    );
  }

  Future<DashboardTrendsData> fetchInvestmentStats(DateRangeFilter range) {
    final query = range.isAll
        ? <String, dynamic>{'range': 'all'}
        : <String, dynamic>{
            'range': 'all',
            'start_date': range.startYmd,
            'end_date': range.endYmd,
          };
    return _fetchAndCache(
      cacheKey: _investKey(range),
      path: '/dashboard/investment-stats',
      query: query,
      parser: DashboardTrendsData.fromJson,
      fallbackMessage: '加载投资统计失败',
    );
  }

  Future<DashboardExpensesData> fetchExpenses(DateRangeFilter range) {
    final query = range.isAll
        ? <String, dynamic>{'range': 'all'}
        : <String, dynamic>{
            'start_date': range.startYmd,
            'end_date': range.endYmd,
          };
    return _fetchAndCache(
      cacheKey: _expensesKey(range),
      path: '/dashboard/expenses',
      query: query,
      parser: DashboardExpensesData.fromJson,
      fallbackMessage: '加载收支统计失败',
    );
  }

  Future<T?> _readCache<T>(
    String cacheKey,
    T Function(Map<String, dynamic> json) parser,
  ) async {
    try {
      final entry = await _db.getCache(cacheKey);
      if (entry == null || entry.payloadJson.isEmpty) return null;
      final decoded = jsonDecode(entry.payloadJson);
      if (decoded is! Map<String, dynamic>) return null;
      return parser(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<T> _fetchAndCache<T>({
    required String cacheKey,
    required String path,
    required Map<String, dynamic> query,
    required T Function(Map<String, dynamic> json) parser,
    required String fallbackMessage,
  }) async {
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: query,
      );
      final data = resp.data ?? const <String, dynamic>{};
      final parsed = parser(data);
      await _db.putCache(
        cacheKey: cacheKey,
        category: _category,
        payloadJson: jsonEncode(data),
        ttl: _defaultTtl,
      );
      return parsed;
    } on DioException catch (e) {
      final cached = await _readCache(cacheKey, parser);
      if (cached != null) return cached;
      throw ApiException.fromDio(e);
    } catch (e) {
      final cached = await _readCache(cacheKey, parser);
      if (cached != null) return cached;
      if (e is ApiException) rethrow;
      throw ApiException(message: fallbackMessage);
    }
  }
}

// 系统日志接口仓库与 Riverpod Providers：提供服务端检索、未读红点摘要、已读确认与临时 DEBUG。
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers/core_providers.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import 'system_logs_models.dart';

/// 系统日志服务端仓库。
class SystemLogsRepository {
  const SystemLogsRepository(this._dio);

  final Dio _dio;

  Future<SystemLogPageData> fetchLogs({
    String scope = 'all',
    String? level,
    String? source,
    String? category,
    String? query,
    bool includeHealth = false,
    bool includeLogQueries = false,
    int page = 1,
    int pageSize = 40,
  }) async {
    return _guard(() async {
      final params = <String, dynamic>{
        'scope': scope,
        'page': page,
        'page_size': pageSize,
      };
      if (level != null && level.isNotEmpty) params['level'] = level;
      if (source != null && source.isNotEmpty) params['source'] = source;
      if (category != null && category.isNotEmpty) params['category'] = category;
      if (query != null && query.trim().isNotEmpty) params['q'] = query.trim();
      if (includeHealth) params['include_health'] = true;
      if (includeLogQueries) params['include_log_queries'] = true;

      final resp = await _dio.get<Map<String, dynamic>>(
        '/admin/logs',
        queryParameters: params,
      );
      return SystemLogPageData.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '加载服务端日志失败');
  }

  Future<SystemLogsSummaryData> fetchSummary() async {
    return _guard(() async {
      final resp = await _dio.get<Map<String, dynamic>>('/admin/logs/summary');
      return SystemLogsSummaryData.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '加载日志状态摘要失败');
  }

  Future<void> acknowledgeLogs() async {
    return _guard(() async {
      await _dio.post<Map<String, dynamic>>('/admin/logs/acknowledge');
    }, fallback: '标记日志已读失败');
  }

  Future<void> setDebugMode({
    required bool enabled,
    int durationMinutes = 30,
  }) async {
    return _guard(() async {
      await _dio.post<Map<String, dynamic>>(
        '/admin/logs/debug-mode',
        data: <String, dynamic>{
          'enabled': enabled,
          'duration_minutes': durationMinutes,
        },
      );
    }, fallback: '切换后端 DEBUG 日志失败');
  }

  Future<T> _guard<T>(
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
      throw ApiException(message: fallback);
    }
  }
}

final systemLogsRepositoryProvider = Provider<SystemLogsRepository>((ref) {
  return SystemLogsRepository(ref.watch(apiDioProvider));
});

/// 近 24h 未读错误红点与服务端日志运行态摘要 Provider（仅已认证态请求，避免未登录触发冗余请求）。
final systemLogsSummaryProvider =
    FutureProvider<SystemLogsSummaryData?>((ref) async {
  final authStatus = ref.watch(
    authControllerProvider.select((state) => state.status),
  );
  if (authStatus != AuthStatus.authenticated) {
    return null;
  }
  return ref.watch(systemLogsRepositoryProvider).fetchSummary();
});

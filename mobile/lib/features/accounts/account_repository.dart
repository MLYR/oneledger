import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';

import '../../core/database/app_database.dart';
import '../../core/money/money_utils.dart';
import '../../core/network/api_exception.dart';
import '../shared/date_range_state.dart';
import 'account_models.dart';

/// 多账户与账户详情流水仓库（读接口接入 Drift 缓存离线兜底）。
class AccountRepository {
  const AccountRepository(this._dio, this._db);

  final Dio _dio;
  final AppDatabase _db;

  static const String _cacheCategory = 'accounts';

  Future<AccountsSummaryResponse> fetchSummary({
    bool includeArchived = false,
    bool forceRefresh = false,
  }) async {
    final cacheKey = 'accounts_summary:$includeArchived';
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/accounts/summary',
        queryParameters: <String, dynamic>{
          'include_archived': includeArchived,
          'force_refresh': forceRefresh,
        },
      );
      final data = resp.data ?? const <String, dynamic>{};
      await _db.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
        ttl: const Duration(minutes: 5),
      );
      return AccountsSummaryResponse.fromJson(data);
    } on DioException catch (e) {
      final apiErr = ApiException.fromDio(e);
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return AccountsSummaryResponse.fromJson(cached, fromCache: true);
      }
      throw apiErr;
    } on ApiException {
      rethrow;
    } catch (_) {
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return AccountsSummaryResponse.fromJson(cached, fromCache: true);
      }
      throw const ApiException(message: '加载账户摘要失败', code: 'UNKNOWN_ERROR');
    }
  }

  Future<void> createAccount({
    required String name,
    required String accountType,
    required String currency,
    required Decimal initialBalance,
    Decimal? creditLimit,
  }) async {
    await _guard(() async {
      final body = <String, dynamic>{
        'name': name.trim(),
        'account_type': accountType,
        'currency': currency.toUpperCase(),
        'initial_balance':
            MoneyUtils.toApiString(initialBalance, maxFractionDigits: 2),
      };
      if (creditLimit != null) {
        body['credit_limit'] =
            MoneyUtils.toApiString(creditLimit, maxFractionDigits: 2);
      }
      await _dio.post<Map<String, dynamic>>('/accounts', data: body);
      await invalidateCaches();
    }, fallback: '创建账户失败');
  }

  Future<void> updateAccount(
    String accountId, {
    String? name,
    Decimal? creditLimit,
    bool? isArchived,
    Decimal? calibratedBalance,
    String? calibrationNote,
  }) async {
    await _guard(() async {
      final body = <String, dynamic>{};
      if (name != null) body['name'] = name.trim();
      if (creditLimit != null) {
        body['credit_limit'] =
            MoneyUtils.toApiString(creditLimit, maxFractionDigits: 2);
      }
      if (isArchived != null) body['is_archived'] = isArchived;
      if (calibratedBalance != null) {
        body['calibrated_balance'] =
            MoneyUtils.toApiString(calibratedBalance, maxFractionDigits: 2);
      }
      if (calibrationNote != null && calibrationNote.trim().isNotEmpty) {
        body['calibration_note'] = calibrationNote.trim();
      }
      await _dio.patch<Map<String, dynamic>>(
        '/accounts/$accountId',
        data: body,
      );
      await invalidateCaches();
    }, fallback: '更新账户失败');
  }

  /// 执行余额校准并强制持久化审计记录。
  Future<AccountCalibrationItem> calibrateAccount(
    String accountId, {
    required Decimal targetBalance,
    String? note,
  }) async {
    return _guard(() async {
      final body = <String, dynamic>{
        'target_balance':
            MoneyUtils.toApiString(targetBalance, maxFractionDigits: 2),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      };
      final resp = await _dio.post<Map<String, dynamic>>(
        '/accounts/$accountId/calibrate',
        data: body,
      );
      await invalidateCaches();
      final data = resp.data ?? const <String, dynamic>{};
      final raw = data['calibration'];
      return AccountCalibrationItem.fromJson(
        raw is Map<String, dynamic> ? raw : const <String, dynamic>{},
      );
    }, fallback: '校准账户余额失败');
  }

  /// 拉取指定账户的余额校准历史记录（倒序）。
  Future<List<AccountCalibrationItem>> fetchCalibrations(
    String accountId, {
    int limit = 50,
  }) async {
    return _guard(() async {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/accounts/$accountId/calibrations',
        queryParameters: <String, dynamic>{'limit': limit},
      );
      final raw = resp.data?['items'];
      if (raw is! List) return const <AccountCalibrationItem>[];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(AccountCalibrationItem.fromJson)
          .toList(growable: false);
    }, fallback: '加载校准记录失败');
  }

  Future<void> archiveAccount(String accountId) async {
    await _guard(() async {
      await _dio.delete<void>('/accounts/$accountId');
      await invalidateCaches();
    }, fallback: '归档账户失败');
  }

  /// 永久删除已归档账户（后端强校验 `is_archived=true` 及外部依赖）。
  Future<void> deleteAccountPermanently(String accountId) async {
    await _guard(() async {
      await _dio.delete<void>(
        '/accounts/$accountId',
        queryParameters: const <String, dynamic>{'permanent': true},
      );
      await invalidateCaches();
    }, fallback: '删除已归档账户失败');
  }

  Future<AccountReconcileResult> reconcileAccount(
    String accountId, {
    bool autoFix = false,
  }) async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/accounts/$accountId/reconcile',
        queryParameters: <String, dynamic>{'auto_fix': autoFix},
      );
      if (autoFix) await invalidateCaches();
      return AccountReconcileResult.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '校准对账失败');
  }

  Future<void> createTransferOrRepay({
    required String fromAccountId,
    required String toAccountId,
    required Decimal amount,
    required String currency,
    Decimal? toAmount,
    required DateTime occurredAt,
    String? note,
  }) async {
    await _guard(() async {
      final body = <String, dynamic>{
        'tx_type': 'transfer',
        'account_id': fromAccountId,
        'to_account_id': toAccountId,
        'amount': MoneyUtils.toApiString(amount, maxFractionDigits: 2),
        'currency': currency.toUpperCase(),
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'note': (note != null && note.trim().isNotEmpty) ? note.trim() : null,
        'source': 'manual',
      };
      if (toAmount != null && toAmount > Decimal.zero) {
        body['to_amount'] =
            MoneyUtils.toApiString(toAmount, maxFractionDigits: 2);
      }
      await _dio.post<Map<String, dynamic>>('/transactions', data: body);
      await invalidateCaches();
    }, fallback: '划转 / 还款失败');
  }

  Future<AccountDailyHistoryData> fetchAccountDailyHistory({
    required String accountId,
    required DateTime start,
    required DateTime end,
  }) async {
    final s = DateRangeFilter.dateOnly(start);
    final e = DateRangeFilter.dateOnly(end);
    final startStr = DateRangeFilter.formatYmd(s);
    final endStr = DateRangeFilter.formatYmd(e);
    final cacheKey = 'account_daily_history:$accountId:$startStr:$endStr';
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/accounts/$accountId/daily-history',
        queryParameters: <String, dynamic>{
          'start_date': startStr,
          'end_date': endStr,
        },
      );
      final data = resp.data ?? const <String, dynamic>{};
      await _db.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
        ttl: const Duration(minutes: 3),
      );
      return AccountDailyHistoryData.fromJson(data, fromCache: false);
    } on DioException catch (err) {
      final apiErr = ApiException.fromDio(err);
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return AccountDailyHistoryData.fromJson(cached, fromCache: true);
      }
      throw apiErr;
    } on ApiException {
      rethrow;
    } catch (_) {
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return AccountDailyHistoryData.fromJson(cached, fromCache: true);
      }
      throw const ApiException(message: '加载账户每日历史失败', code: 'UNKNOWN_ERROR');
    }
  }

  Future<AccountTxPage> fetchAccountTransactions({
    required String accountId,
    required DateTime start,
    required DateTime end,
    int page = 1,
    int pageSize = 200,
  }) async {
    final s = DateRangeFilter.dateOnly(start);
    final e = DateRangeFilter.dateOnly(end);
    final cacheKey =
        'account_tx:$accountId:${DateRangeFilter.formatYmd(s)}:${DateRangeFilter.formatYmd(e)}:$page';
    final startUtc = DateTime(s.year, s.month, s.day).toUtc().toIso8601String();
    final endUtc = DateTime(e.year, e.month, e.day, 23, 59, 59, 999)
        .toUtc()
        .toIso8601String();
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/transactions',
        queryParameters: <String, dynamic>{
          'account_id': accountId,
          'start': startUtc,
          'end': endUtc,
          'page': page,
          'page_size': pageSize,
        },
      );
      final data = resp.data ?? const <String, dynamic>{};
      await _db.putCache(
        cacheKey: cacheKey,
        category: _cacheCategory,
        payloadJson: jsonEncode(data),
        ttl: const Duration(minutes: 3),
      );
      return _parseTxPage(data, accountId, fromCache: false);
    } on DioException catch (err) {
      final apiErr = ApiException.fromDio(err);
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return _parseTxPage(cached, accountId, fromCache: true);
      }
      throw apiErr;
    } catch (_) {
      final cached = await _readJsonMap(cacheKey);
      if (cached != null) {
        return _parseTxPage(cached, accountId, fromCache: true);
      }
      throw const ApiException(message: '加载账户流水失败', code: 'UNKNOWN_ERROR');
    }
  }

  AccountTxPage _parseTxPage(
    Map<String, dynamic> data,
    String accountId, {
    required bool fromCache,
  }) {
    final raw = data['items'];
    final items = raw is List
        ? raw
            .whereType<Map<String, dynamic>>()
            .map(
              (m) => AccountTxSummary.fromJson(
                m,
                perspectiveAccountId: accountId,
              ),
            )
            .toList(growable: false)
        : const <AccountTxSummary>[];
    return AccountTxPage(
      items: items,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      baseCurrency: (data['base_currency']?.toString() ?? 'CNY').toUpperCase(),
      fromCache: fromCache,
    );
  }

  Future<void> invalidateCaches() async {
    await _db.invalidateCacheCategory(_cacheCategory);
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
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(message: fallback, code: 'UNKNOWN_ERROR');
    }
  }
}

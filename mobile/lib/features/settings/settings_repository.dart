import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';

import '../../core/money/money_utils.dart';
import '../../core/network/api_exception.dart';
import 'settings_models.dart';

/// 设置、2FA、交易所连接与运维工具仓库（严禁在日志或异常中输出任何敏感明文）。
class SettingsRepository {
  const SettingsRepository(this._dio);

  final Dio _dio;

  Future<UserSettingsData> fetchSettings() async {
    return _guard(() async {
      final resp = await _dio.get<Map<String, dynamic>>('/settings');
      return UserSettingsData.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '加载系统设置失败');
  }

  Future<UserSettingsData> updateSettings({
    String? baseCurrency,
    String? timezone,
    int? totpIdleTimeoutMinutes,
    UiPrefsData? uiPreferences,
  }) async {
    return _guard(() async {
      final body = <String, dynamic>{};
      if (baseCurrency != null) body['base_currency'] = baseCurrency;
      if (timezone != null) body['timezone'] = timezone;
      if (totpIdleTimeoutMinutes != null) {
        body['totp_idle_timeout_minutes'] = totpIdleTimeoutMinutes;
      }
      if (uiPreferences != null) {
        body['ui_preferences'] = uiPreferences.toJson();
      }
      final resp = await _dio.patch<Map<String, dynamic>>(
        '/settings',
        data: body,
      );
      return UserSettingsData.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '保存系统设置失败');
  }

  Future<TotpSetupData> setupTotp() async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>('/auth/totp/setup');
      return TotpSetupData.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '生成二次验证密钥失败');
  }

  Future<String> confirmTotp(String code) async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/auth/totp/confirm',
        data: <String, dynamic>{'code': code.trim()},
      );
      return resp.data?['message']?.toString() ?? '已开启 TOTP 二次验证';
    }, fallback: '开启二次验证失败');
  }

  /// 注意：后端 `/auth/totp/disable` 契约仅接收 `code`（6 位动态验证码）。
  Future<String> disableTotp(String code) async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/auth/totp/disable',
        data: <String, dynamic>{'code': code.trim()},
      );
      return resp.data?['message']?.toString() ?? '已关闭 TOTP 二次验证';
    }, fallback: '关闭二次验证失败');
  }

  Future<List<ExchangeConnectionData>> listExchangeConnections() async {
    return _guard(() async {
      final resp = await _dio.get<List<dynamic>>('/exchanges/connections');
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(ExchangeConnectionData.fromJson)
          .toList(growable: false);
    }, fallback: '加载交易所连接失败');
  }

  Future<ExchangeConnectionData> createExchangeConnection({
    required String label,
    required String accountMode,
    required String apiKey,
    required String apiSecret,
    String? proxyUrl,
    required bool syncSpot,
    required bool syncEarn,
    required bool syncFunding,
    required bool syncFuturesUm,
    required bool syncFuturesCm,
    required bool autoSyncEnabled,
    required Decimal dustThresholdUsd,
    bool syncNow = true,
  }) async {
    return _guard(() async {
      final body = <String, dynamic>{
        'exchange': 'binance',
        'label': label.trim(),
        'account_mode': accountMode,
        'api_key': apiKey.trim(),
        'api_secret': apiSecret.trim(),
        'sync_spot': syncSpot,
        'sync_earn': syncEarn,
        'sync_funding': syncFunding,
        'sync_futures_um': syncFuturesUm,
        'sync_futures_cm': syncFuturesCm,
        'auto_sync_enabled': autoSyncEnabled,
        'dust_threshold_usd':
            MoneyUtils.toApiString(dustThresholdUsd, maxFractionDigits: 2),
        'sync_now': syncNow,
      };
      final cleanedProxy = proxyUrl?.trim();
      if (cleanedProxy != null && cleanedProxy.isNotEmpty) {
        body['proxy_url'] = cleanedProxy;
      }
      final resp = await _dio.post<Map<String, dynamic>>(
        '/exchanges/connections',
        data: body,
      );
      return ExchangeConnectionData.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '绑定交易所连接失败');
  }

  Future<ExchangeConnectionData> updateExchangeConnection(
    String connectionId, {
    String? label,
    String? accountMode,
    String? apiKey,
    String? apiSecret,
    String? proxyUrl,
    bool? syncSpot,
    bool? syncEarn,
    bool? syncFunding,
    bool? syncFuturesUm,
    bool? syncFuturesCm,
    bool? autoSyncEnabled,
    Decimal? dustThresholdUsd,
  }) async {
    return _guard(() async {
      final body = <String, dynamic>{};
      if (label != null) body['label'] = label.trim();
      if (accountMode != null) body['account_mode'] = accountMode;
      if (apiKey != null && apiKey.trim().isNotEmpty) {
        body['api_key'] = apiKey.trim();
      }
      if (apiSecret != null && apiSecret.trim().isNotEmpty) {
        body['api_secret'] = apiSecret.trim();
      }
      if (proxyUrl != null) body['proxy_url'] = proxyUrl.trim();
      if (syncSpot != null) body['sync_spot'] = syncSpot;
      if (syncEarn != null) body['sync_earn'] = syncEarn;
      if (syncFunding != null) body['sync_funding'] = syncFunding;
      if (syncFuturesUm != null) body['sync_futures_um'] = syncFuturesUm;
      if (syncFuturesCm != null) body['sync_futures_cm'] = syncFuturesCm;
      if (autoSyncEnabled != null) body['auto_sync_enabled'] = autoSyncEnabled;
      if (dustThresholdUsd != null) {
        body['dust_threshold_usd'] =
            MoneyUtils.toApiString(dustThresholdUsd, maxFractionDigits: 2);
      }
      final resp = await _dio.patch<Map<String, dynamic>>(
        '/exchanges/connections/$connectionId',
        data: body,
      );
      return ExchangeConnectionData.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '更新交易所连接失败');
  }

  Future<void> deleteExchangeConnection(String connectionId) async {
    return _guard(() async {
      await _dio.delete<void>('/exchanges/connections/$connectionId');
    }, fallback: '删除交易所连接失败');
  }

  /// 注意：后端凭证测试路由为 `/exchanges/connections/test-credentials`。
  Future<ExchangeTestResult> testExchangeCredentials({
    required String accountMode,
    required String apiKey,
    required String apiSecret,
    String? proxyUrl,
  }) async {
    return _guard(() async {
      final body = <String, dynamic>{
        'account_mode': accountMode,
        'api_key': apiKey.trim(),
        'api_secret': apiSecret.trim(),
      };
      final cleanedProxy = proxyUrl?.trim();
      if (cleanedProxy != null && cleanedProxy.isNotEmpty) {
        body['proxy_url'] = cleanedProxy;
      }
      final resp = await _dio.post<Map<String, dynamic>>(
        '/exchanges/connections/test-credentials',
        data: body,
      );
      return ExchangeTestResult.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '测试交易所凭证失败');
  }

  Future<ExchangeTestResult> testExchangeConnection(String connectionId) async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/exchanges/connections/$connectionId/test',
      );
      return ExchangeTestResult.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '测试交易所连接失败');
  }

  Future<ExchangeSyncResult> syncExchangeConnection(String connectionId) async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/exchanges/connections/$connectionId/sync',
      );
      return ExchangeSyncResult.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '同步交易所数据失败');
  }

  Future<SnapshotBackfillResult> backfillSnapshots({
    required DateTime startDate,
    required DateTime endDate,
    bool fetchOfficialNav = true,
  }) async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/admin/snapshots/backfill',
        data: <String, dynamic>{
          'start_date': formatDateYmd(startDate),
          'end_date': formatDateYmd(endDate),
          'fetch_official_nav': fetchOfficialNav,
        },
      );
      return SnapshotBackfillResult.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '快照回补执行失败');
  }

  Future<List<BackupFileData>> listLocalBackups() async {
    return _guard(() async {
      final resp = await _dio.get<List<dynamic>>('/admin/backups');
      final list = resp.data ?? const <dynamic>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(BackupFileData.fromJson)
          .toList(growable: false);
    }, fallback: '加载本地备份列表失败');
  }

  Future<BackupNowResult> triggerBackupNow() async {
    return _guard(() async {
      final resp = await _dio.post<Map<String, dynamic>>('/admin/backup/now');
      return BackupNowResult.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '执行数据库备份失败');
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

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';

/// 后端 `ExchangeConnectionOut` 模型（全部金额/阈值使用 Decimal）。
@immutable
class ExchangeConnectionData {
  const ExchangeConnectionData({
    required this.id,
    required this.exchange,
    required this.label,
    required this.accountMode,
    required this.apiKeyMasked,
    this.hasApiSecret = true,
    required this.spotAccountId,
    required this.spotAccountName,
    this.proxyUrl,
    required this.syncSpot,
    required this.syncEarn,
    required this.syncFunding,
    required this.syncFuturesUm,
    required this.syncFuturesCm,
    required this.autoSyncEnabled,
    required this.dustThresholdUsd,
    required this.actualEquityUsd,
    required this.accountEquityUsd,
    this.uniMmr,
    this.accountStatus,
    required this.futuresUnrealizedUsd,
    this.securityWarnings = const <String>[],
    this.lastSyncedAt,
    required this.lastSyncStatus,
    this.lastSyncError,
    this.createdAt,
  });

  final String id;
  final String exchange;
  final String label;
  final String accountMode;
  final String apiKeyMasked;
  final bool hasApiSecret;
  final String spotAccountId;
  final String spotAccountName;
  final String? proxyUrl;
  final bool syncSpot;
  final bool syncEarn;
  final bool syncFunding;
  final bool syncFuturesUm;
  final bool syncFuturesCm;
  final bool autoSyncEnabled;
  final Decimal dustThresholdUsd;
  final Decimal actualEquityUsd;
  final Decimal accountEquityUsd;
  final Decimal? uniMmr;
  final String? accountStatus;
  final Decimal futuresUnrealizedUsd;
  final List<String> securityWarnings;
  final DateTime? lastSyncedAt;
  final String lastSyncStatus;
  final String? lastSyncError;
  final DateTime? createdAt;

  bool get isPortfolioMargin => accountMode == 'portfolio_margin';

  bool get hasHighRiskWarning => securityWarnings.any(
        (w) => w.startsWith('高危') || w.startsWith('警告'),
      );

  factory ExchangeConnectionData.fromJson(Map<String, dynamic> json) {
    final warningsRaw = json['security_warnings'];
    final uniMmrRaw = json['uni_mmr'];
    return ExchangeConnectionData(
      id: json['id']?.toString() ?? '',
      exchange: json['exchange']?.toString() ?? 'binance',
      label: json['label']?.toString() ?? '币安账户',
      accountMode: json['account_mode']?.toString() ?? 'portfolio_margin',
      apiKeyMasked: json['api_key_masked']?.toString() ?? '****',
      hasApiSecret: json['has_api_secret'] != false,
      spotAccountId: json['spot_account_id']?.toString() ?? '',
      spotAccountName: json['spot_account_name']?.toString() ?? '',
      proxyUrl: json['proxy_url']?.toString(),
      syncSpot: json['sync_spot'] != false,
      syncEarn: json['sync_earn'] != false,
      syncFunding: json['sync_funding'] != false,
      syncFuturesUm: json['sync_futures_um'] != false,
      syncFuturesCm: json['sync_futures_cm'] != false,
      autoSyncEnabled: json['auto_sync_enabled'] != false,
      dustThresholdUsd: MoneyUtils.parse(json['dust_threshold_usd']),
      actualEquityUsd: MoneyUtils.parse(json['actual_equity_usd']),
      accountEquityUsd: MoneyUtils.parse(json['account_equity_usd']),
      uniMmr:
          uniMmrRaw != null ? MoneyUtils.tryParse(uniMmrRaw.toString()) : null,
      accountStatus: json['account_status']?.toString(),
      futuresUnrealizedUsd: MoneyUtils.parse(json['futures_unrealized_usd']),
      securityWarnings: warningsRaw is List
          ? warningsRaw.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
      lastSyncedAt: DateTime.tryParse(json['last_synced_at']?.toString() ?? ''),
      lastSyncStatus: json['last_sync_status']?.toString() ?? 'never',
      lastSyncError: json['last_sync_error']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

/// 后端 `ExchangeTestResponse` 模型。
@immutable
class ExchangeTestResult {
  const ExchangeTestResult({
    required this.ok,
    required this.message,
    this.permissions = const <String, dynamic>{},
    this.securityWarnings = const <String>[],
    this.actualEquityUsd,
    this.accountStatus,
  });

  final bool ok;
  final String message;
  final Map<String, dynamic> permissions;
  final List<String> securityWarnings;
  final Decimal? actualEquityUsd;
  final String? accountStatus;

  factory ExchangeTestResult.fromJson(Map<String, dynamic> json) {
    final permsRaw = json['permissions'];
    final warnRaw = json['security_warnings'];
    final eqRaw = json['actual_equity_usd'];
    return ExchangeTestResult(
      ok: json['ok'] == true,
      message: json['message']?.toString() ?? '',
      permissions: permsRaw is Map<String, dynamic>
          ? permsRaw
          : const <String, dynamic>{},
      securityWarnings: warnRaw is List
          ? warnRaw.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
      actualEquityUsd:
          eqRaw != null ? MoneyUtils.tryParse(eqRaw.toString()) : null,
      accountStatus: json['account_status']?.toString(),
    );
  }
}

/// 后端 `ExchangeSyncResponse` 模型。
@immutable
class ExchangeSyncResult {
  const ExchangeSyncResult({
    required this.connectionId,
    required this.label,
    required this.status,
    required this.spotSyncedCount,
    required this.spotZeroedCount,
    required this.stablecoinUsd,
    required this.futuresPositionsCount,
    required this.actualEquityUsd,
    this.warnings = const <String>[],
    this.errorMessage,
    required this.syncedAt,
  });

  final String connectionId;
  final String label;
  final String status;
  final int spotSyncedCount;
  final int spotZeroedCount;
  final Decimal stablecoinUsd;
  final int futuresPositionsCount;
  final Decimal actualEquityUsd;
  final List<String> warnings;
  final String? errorMessage;
  final DateTime syncedAt;

  factory ExchangeSyncResult.fromJson(Map<String, dynamic> json) {
    final warnRaw = json['warnings'];
    return ExchangeSyncResult(
      connectionId: json['connection_id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      status: json['status']?.toString() ?? 'ok',
      spotSyncedCount: (json['spot_synced_count'] as num?)?.toInt() ?? 0,
      spotZeroedCount: (json['spot_zeroed_count'] as num?)?.toInt() ?? 0,
      stablecoinUsd: MoneyUtils.parse(json['stablecoin_usd']),
      futuresPositionsCount:
          (json['futures_positions_count'] as num?)?.toInt() ?? 0,
      actualEquityUsd: MoneyUtils.parse(json['actual_equity_usd']),
      warnings: warnRaw is List
          ? warnRaw.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
      errorMessage: json['error_message']?.toString(),
      syncedAt: DateTime.tryParse(json['synced_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// 后端 `BackupFileItem` 模型。
@immutable
class BackupFileData {
  const BackupFileData({
    required this.filename,
    required this.sizeBytes,
    required this.encrypted,
    required this.modifiedAt,
  });

  final String filename;
  final int sizeBytes;
  final bool encrypted;
  final DateTime modifiedAt;

  String get formattedSize => formatFileSizeBytes(sizeBytes);

  factory BackupFileData.fromJson(Map<String, dynamic> json) {
    return BackupFileData(
      filename: json['filename']?.toString() ?? '',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      encrypted: json['encrypted'] == true,
      modifiedAt: DateTime.tryParse(json['modified_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// 后端 `BackupNowResponse` 模型。
@immutable
class BackupNowResult {
  const BackupNowResult({
    required this.filename,
    required this.sizeBytes,
    required this.encrypted,
    required this.prunedCount,
    required this.remoteSynced,
    this.remoteTarget,
    this.remoteError,
    required this.createdAt,
  });

  final String filename;
  final int sizeBytes;
  final bool encrypted;
  final int prunedCount;
  final bool remoteSynced;
  final String? remoteTarget;
  final String? remoteError;
  final DateTime createdAt;

  factory BackupNowResult.fromJson(Map<String, dynamic> json) {
    return BackupNowResult(
      filename: json['filename']?.toString() ?? '',
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      encrypted: json['encrypted'] == true,
      prunedCount: (json['pruned_count'] as num?)?.toInt() ?? 0,
      remoteSynced: json['remote_synced'] == true,
      remoteTarget: json['remote_target']?.toString(),
      remoteError: json['remote_error']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// 后端 `SnapshotBackfillResponse` 模型。
@immutable
class SnapshotBackfillResult {
  const SnapshotBackfillResult({
    required this.startDate,
    required this.endDate,
    required this.datesProcessed,
    required this.navBarsUpserted,
    required this.snapshotsRecalculated,
  });

  final String startDate;
  final String endDate;
  final int datesProcessed;
  final int navBarsUpserted;
  final int snapshotsRecalculated;

  factory SnapshotBackfillResult.fromJson(Map<String, dynamic> json) {
    return SnapshotBackfillResult(
      startDate: json['start_date']?.toString() ?? '',
      endDate: json['end_date']?.toString() ?? '',
      datesProcessed: (json['dates_processed'] as num?)?.toInt() ?? 0,
      navBarsUpserted: (json['nav_bars_upserted'] as num?)?.toInt() ?? 0,
      snapshotsRecalculated:
          (json['snapshots_recalculated'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 纯 Decimal/整数文件大小格式化，避免 double 运算。
String formatFileSizeBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = MoneyUtils.safeDivide(
    Decimal.fromInt(bytes),
    Decimal.fromInt(1024),
    scale: 2,
  );
  if (bytes < 1024 * 1024) {
    return '${MoneyUtils.formatAmount(kb, fractionDigits: 1, withCommas: false)} KB';
  }
  final mb = MoneyUtils.safeDivide(
    Decimal.fromInt(bytes),
    Decimal.fromInt(1024 * 1024),
    scale: 2,
  );
  return '${MoneyUtils.formatAmount(mb, fractionDigits: 2, withCommas: false)} MB';
}

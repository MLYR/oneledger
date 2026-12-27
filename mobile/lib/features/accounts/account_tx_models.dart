import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';
import '../shared/date_range_state.dart';

/// 账户详情使用的轻量流水模型（对齐 `TransactionOut`）。
@immutable
class AccountTxSummary {
  const AccountTxSummary({
    required this.id,
    required this.txType,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.amount,
    required this.currency,
    this.toAmount,
    required this.occurredAt,
    this.note,
    required this.source,
    required this.signedDelta,
  });

  final String id;
  final String txType; // 流水类型：'expense'（支出）| 'income'（收入）| 'transfer'（转账）
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final Decimal amount;
  final String currency;
  final Decimal? toAmount;
  final DateTime occurredAt;
  final String? note;
  final String source;

  /// 对目标查看账户的净余额变化（流入为正，流出为负）。
  final Decimal signedDelta;

  DateTime get localDate => DateRangeFilter.dateOnly(occurredAt.toLocal());

  factory AccountTxSummary.fromJson(
    Map<String, dynamic> json, {
    required String perspectiveAccountId,
  }) {
    final txType = json['tx_type']?.toString() ?? 'expense';
    final accId = json['account_id']?.toString() ?? '';
    final toAccId = json['to_account_id']?.toString();
    final amount = MoneyUtils.parse(json['amount']);
    final toAmtRaw = json['to_amount'];
    final toAmount =
        toAmtRaw != null ? MoneyUtils.tryParse(toAmtRaw.toString()) : null;

    // 以查看账户为视角折算净变动；跨币种转入优先取 toAmount，同户自转归零。
    Decimal delta;
    if (txType == 'income') {
      delta = amount;
    } else if (txType == 'expense') {
      delta = -amount;
    } else {
      if (toAccId == perspectiveAccountId && accId != perspectiveAccountId) {
        delta = toAmount ?? amount;
      } else if (accId == perspectiveAccountId &&
          toAccId != perspectiveAccountId) {
        delta = -amount;
      } else {
        delta = Decimal.zero;
      }
    }

    return AccountTxSummary(
      id: json['id']?.toString() ?? '',
      txType: txType,
      accountId: accId,
      toAccountId: toAccId,
      categoryId: json['category_id']?.toString(),
      amount: amount,
      currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
      toAmount: toAmount,
      occurredAt:
          DateTime.tryParse(json['occurred_at']?.toString() ?? '') ??
              DateTime.now(),
      note: json['note']?.toString(),
      source: json['source']?.toString() ?? 'manual',
      signedDelta: delta,
    );
  }
}

/// 账户区间流水分页结果。
@immutable
class AccountTxPage {
  const AccountTxPage({
    required this.items,
    required this.total,
    required this.baseCurrency,
    this.fromCache = false,
  });

  final List<AccountTxSummary> items;
  final int total;
  final String baseCurrency;
  final bool fromCache;
}

/// 账户每日资金历史节点（对齐后端 `GET /accounts/{id}/daily-history`）。
@immutable
class AccountDailyPoint {
  const AccountDailyPoint({
    required this.date,
    required this.inflow,
    required this.outflow,
    required this.netChange,
    required this.closingBalance,
    required this.investMarketValueBase,
    required this.totalAssetBase,
    required this.totalAssetDeltaBase,
    required this.txCount,
  });

  final DateTime date;
  final Decimal inflow;
  final Decimal outflow;
  final Decimal netChange;
  final Decimal closingBalance;
  final Decimal investMarketValueBase;
  final Decimal totalAssetBase;
  final Decimal totalAssetDeltaBase;
  final int txCount;

  factory AccountDailyPoint.fromJson(Map<String, dynamic> json) {
    final parsed =
        DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now();
    return AccountDailyPoint(
      date: DateRangeFilter.dateOnly(parsed),
      inflow: MoneyUtils.parse(json['inflow']),
      outflow: MoneyUtils.parse(json['outflow']),
      netChange: MoneyUtils.parse(json['net_change']),
      closingBalance: MoneyUtils.parse(json['closing_balance']),
      investMarketValueBase: MoneyUtils.parse(json['invest_market_value_base']),
      totalAssetBase: MoneyUtils.parse(json['total_asset_base']),
      totalAssetDeltaBase: MoneyUtils.parse(json['total_asset_delta_base']),
      txCount: (json['tx_count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 后端单账户每日历史响应（`AccountDailyHistoryResponse`）。
@immutable
class AccountDailyHistoryData {
  const AccountDailyHistoryData({
    required this.accountId,
    required this.accountName,
    required this.accountType,
    required this.group,
    required this.currency,
    required this.baseCurrency,
    required this.startDate,
    required this.endDate,
    required this.currentBalance,
    required this.totalInflow,
    required this.totalOutflow,
    required this.netChange,
    required this.points,
    this.fromCache = false,
  });

  final String accountId;
  final String accountName;
  final String accountType;
  final String group;
  final String currency;
  final String baseCurrency;
  final DateTime startDate;
  final DateTime endDate;
  final Decimal currentBalance;
  final Decimal totalInflow;
  final Decimal totalOutflow;
  final Decimal netChange;
  final List<AccountDailyPoint> points;
  final bool fromCache;

  factory AccountDailyHistoryData.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    final rawPoints = json['points'];
    final points = rawPoints is List
        ? rawPoints
            .whereType<Map<String, dynamic>>()
            .map(AccountDailyPoint.fromJson)
            .toList(growable: false)
        : const <AccountDailyPoint>[];
    return AccountDailyHistoryData(
      accountId: json['account_id']?.toString() ?? '',
      accountName: json['account_name']?.toString() ?? '',
      accountType: json['account_type']?.toString() ?? 'cash',
      group: json['group']?.toString() ?? 'cash',
      currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
      baseCurrency: (json['base_currency']?.toString() ?? 'CNY').toUpperCase(),
      startDate: DateRangeFilter.dateOnly(
        DateTime.tryParse(json['start_date']?.toString() ?? '') ??
            DateTime.now(),
      ),
      endDate: DateRangeFilter.dateOnly(
        DateTime.tryParse(json['end_date']?.toString() ?? '') ?? DateTime.now(),
      ),
      currentBalance: MoneyUtils.parse(json['current_balance']),
      totalInflow: MoneyUtils.parse(json['total_inflow']),
      totalOutflow: MoneyUtils.parse(json['total_outflow']),
      netChange: MoneyUtils.parse(json['net_change']),
      points: points,
      fromCache: fromCache,
    );
  }
}

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';

export 'account_tx_models.dart';

/// 后端 `AccountSummaryItem` 模型（所有金融字段使用 [Decimal]）。
@immutable
class AccountSummaryItem {
  const AccountSummaryItem({
    required this.id,
    required this.name,
    required this.accountType,
    required this.group,
    required this.currency,
    required this.initialBalance,
    required this.currentBalance,
    this.creditLimit,
    required this.isArchived,
    required this.sortOrder,
    this.createdAt,
    required this.fxRateToBase,
    required this.cashBalanceBase,
    required this.investMarketValueBase,
    required this.totalAssetBase,
    required this.todayPnlBase,
    required this.unrealizedPnlBase,
    required this.positionCount,
    this.hasEstimated = false,
    this.isNegativeCash = false,
    required this.monthExpenseBase,
    required this.monthIncomeBase,
    required this.monthTxCount,
  });

  final String id;
  final String name;
  final String accountType;
  final String group; // 账户分组：'cash'（日常）| 'investment'（投资）| 'liability'（负债）
  final String currency;
  final Decimal initialBalance;
  final Decimal currentBalance;
  final Decimal? creditLimit;
  final bool isArchived;
  final int sortOrder;
  final DateTime? createdAt;
  final Decimal fxRateToBase;
  final Decimal cashBalanceBase;
  final Decimal investMarketValueBase;
  final Decimal totalAssetBase;
  final Decimal todayPnlBase;
  final Decimal unrealizedPnlBase;
  final int positionCount;
  final bool hasEstimated;
  final bool isNegativeCash;
  final Decimal monthExpenseBase;
  final Decimal monthIncomeBase;
  final int monthTxCount;

  bool get isLiability => group == 'liability' || accountType == 'credit_card';
  bool get isInvestment =>
      group == 'investment' ||
      accountType == 'brokerage_cash' ||
      accountType == 'exchange_cash';
  bool get isExchange => accountType == 'exchange_cash';

  /// 该账户当前是否存在活跃持仓或合约权益（跨分组识别，如支付宝内买的基金）。
  bool get hasActiveHoldings =>
      positionCount > 0 || investMarketValueBase > Decimal.zero;

  /// 是否应展示「总资产（资金 + 持仓）」视图与持仓入口。
  bool get showsHoldingsView => isInvestment || hasActiveHoldings;

  /// 信用卡当前待还金额（统一取正值，展示时加 `−` 号与「待还」徽标，禁混用涨跌色）。
  Decimal get debtAmount =>
      currentBalance < Decimal.zero ? currentBalance.abs() : Decimal.zero;

  factory AccountSummaryItem.fromJson(Map<String, dynamic> json) {
    final limitRaw = json['credit_limit'];
    return AccountSummaryItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      accountType: json['account_type']?.toString() ?? 'cash',
      group: json['group']?.toString() ?? 'cash',
      currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
      initialBalance: MoneyUtils.parse(json['initial_balance']),
      currentBalance: MoneyUtils.parse(json['current_balance']),
      creditLimit:
          limitRaw != null ? MoneyUtils.tryParse(limitRaw.toString()) : null,
      isArchived: json['is_archived'] == true,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      fxRateToBase: MoneyUtils.parse(
        json['fx_rate_to_base'],
        fallback: Decimal.one,
      ),
      cashBalanceBase: MoneyUtils.parse(json['cash_balance_base']),
      investMarketValueBase: MoneyUtils.parse(json['invest_market_value_base']),
      totalAssetBase: MoneyUtils.parse(json['total_asset_base']),
      todayPnlBase: MoneyUtils.parse(json['today_pnl_base']),
      unrealizedPnlBase: MoneyUtils.parse(json['unrealized_pnl_base']),
      positionCount: (json['position_count'] as num?)?.toInt() ?? 0,
      hasEstimated: json['has_estimated'] == true,
      isNegativeCash: json['is_negative_cash'] == true,
      monthExpenseBase: MoneyUtils.parse(json['month_expense_base']),
      monthIncomeBase: MoneyUtils.parse(json['month_income_base']),
      monthTxCount: (json['month_tx_count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 后端 `AccountsSummaryResponse` 模型。
@immutable
class AccountsSummaryResponse {
  const AccountsSummaryResponse({
    required this.baseCurrency,
    required this.totalCashBase,
    required this.totalInvestBase,
    required this.totalLiabilityBase,
    required this.netWorthBase,
    required this.totalTodayPnlBase,
    required this.items,
    this.quoteCacheStatus = 'live',
    this.staleQuoteCount = 0,
    this.quotesUpdatedAt,
    this.marketRefreshMode = 'auto',
    this.refreshTimedOut = false,
    this.fromCache = false,
  });

  final String baseCurrency;
  final Decimal totalCashBase;
  final Decimal totalInvestBase;
  final Decimal totalLiabilityBase;
  final Decimal netWorthBase;
  final Decimal totalTodayPnlBase;
  final List<AccountSummaryItem> items;
  final String quoteCacheStatus;
  final int staleQuoteCount;
  final DateTime? quotesUpdatedAt;
  final String marketRefreshMode;
  final bool refreshTimedOut;
  final bool fromCache;

  factory AccountsSummaryResponse.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    final rawItems = json['items'];
    return AccountsSummaryResponse(
      baseCurrency: (json['base_currency']?.toString() ?? 'CNY').toUpperCase(),
      totalCashBase: MoneyUtils.parse(json['total_cash_base']),
      totalInvestBase: MoneyUtils.parse(json['total_invest_base']),
      totalLiabilityBase: MoneyUtils.parse(json['total_liability_base']),
      netWorthBase: MoneyUtils.parse(json['net_worth_base']),
      totalTodayPnlBase: MoneyUtils.parse(json['total_today_pnl_base']),
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(AccountSummaryItem.fromJson)
              .toList(growable: false)
          : const <AccountSummaryItem>[],
      quoteCacheStatus: json['quote_cache_status']?.toString() ?? 'live',
      staleQuoteCount: (json['stale_quote_count'] as num?)?.toInt() ?? 0,
      quotesUpdatedAt:
          DateTime.tryParse(json['quotes_updated_at']?.toString() ?? ''),
      marketRefreshMode: json['market_refresh_mode']?.toString() ?? 'auto',
      refreshTimedOut: json['refresh_timed_out'] == true,
      fromCache: fromCache,
    );
  }
}

/// 账户余额校准审计记录模型（后端 `AccountCalibrationOut`）。
@immutable
class AccountCalibrationItem {
  const AccountCalibrationItem({
    required this.id,
    required this.accountId,
    required this.previousBalance,
    required this.newBalance,
    required this.delta,
    required this.currency,
    required this.source,
    this.note,
    required this.calibratedAt,
  });

  final String id;
  final String accountId;
  final Decimal previousBalance;
  final Decimal newBalance;
  final Decimal delta;
  final String currency;
  final String source;
  final String? note;
  final DateTime calibratedAt;

  String get sourceLabel => source == 'reconcile_fix' ? '对账修正' : '手动校准';

  factory AccountCalibrationItem.fromJson(Map<String, dynamic> json) {
    return AccountCalibrationItem(
      id: json['id']?.toString() ?? '',
      accountId: json['account_id']?.toString() ?? '',
      previousBalance: MoneyUtils.parse(json['previous_balance']),
      newBalance: MoneyUtils.parse(json['new_balance']),
      delta: MoneyUtils.parse(json['delta']),
      currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
      source: json['source']?.toString() ?? 'manual',
      note: json['note']?.toString(),
      calibratedAt:
          DateTime.tryParse(json['calibrated_at']?.toString() ?? '') ??
              DateTime.now(),
    );
  }
}

/// 后端 `AccountReconcileResponse` 模型。
@immutable
class AccountReconcileResult {
  const AccountReconcileResult({
    required this.accountId,
    required this.recordedBalance,
    required this.computedBalance,
    required this.diff,
    required this.isBalanced,
    required this.fixed,
  });

  final String accountId;
  final Decimal recordedBalance;
  final Decimal computedBalance;
  final Decimal diff;
  final bool isBalanced;
  final bool fixed;

  factory AccountReconcileResult.fromJson(Map<String, dynamic> json) {
    return AccountReconcileResult(
      accountId: json['account_id']?.toString() ?? '',
      recordedBalance: MoneyUtils.parse(json['recorded_balance']),
      computedBalance: MoneyUtils.parse(json['computed_balance']),
      diff: MoneyUtils.parse(json['diff']),
      isBalanced: json['is_balanced'] == true,
      fixed: json['fixed'] == true,
    );
  }
}

String accountTypeLabel(String type) => switch (type) {
      'cash' => '现金钱包',
      'bank' => '银行卡',
      'alipay' => '支付宝',
      'wechat' => '微信钱包',
      'credit_card' => '信用卡',
      'brokerage_cash' => '券商资金户',
      'exchange_cash' => '交易所资金户',
      _ => type,
    };

String accountGroupLabel(String group) => switch (group) {
      'cash' => '日常资金',
      'investment' => '投资账户',
      'liability' => '信用卡负债',
      _ => '全部账户',
    };

String formatLocalDateTimeShort(DateTime? dt) {
  if (dt == null) return '--';
  final local = dt.toLocal();
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final h = local.hour.toString().padLeft(2, '0');
  final min = local.minute.toString().padLeft(2, '0');
  return '$m-$d $h:$min';
}

const List<String> kSupportedCurrencies = <String>[
  'CNY',
  'USD',
  'HKD',
  'USDT',
  'EUR',
  'GBP',
  'JPY',
];

/// 分组账户总资金汇总（全部使用 [Decimal]，严禁使用 `double`）。
class AccountGroupTotals {
  const AccountGroupTotals({
    required this.totalAssetBase,
    required this.cashBase,
    required this.investBase,
  });

  /// 分组总资产（主币种；负债组为负向余额合计，与账面口径一致）。
  final Decimal totalAssetBase;

  /// 分组可用资金合计（主币种）。
  final Decimal cashBase;

  /// 分组持仓及合约权益合计（主币种）。
  final Decimal investBase;
}

/// 计算指定账户分组的汇总金额。
///
/// 若分组内含活跃账户（`!isArchived`），仅汇总活跃账户以与顶部总览口径严格一致；
/// 若整组均为已归档账户，则汇总组内全部账户。
AccountGroupTotals computeAccountGroupTotals(List<AccountSummaryItem> items) {
  final hasActive = items.any((a) => !a.isArchived);
  final effective = hasActive ? items.where((a) => !a.isArchived) : items;
  var total = Decimal.zero;
  var cash = Decimal.zero;
  var invest = Decimal.zero;
  for (final item in effective) {
    cash += item.cashBalanceBase;
    invest += item.investMarketValueBase;
    // 负债组严格取资金余额（待还欠款为负数），非负债组取资金 + 持仓总资产。
    total += item.isLiability ? item.cashBalanceBase : item.totalAssetBase;
  }
  return AccountGroupTotals(
    totalAssetBase: total,
    cashBase: cash,
    investBase: invest,
  );
}

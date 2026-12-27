import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';
import 'overview_expense_models.dart';

export 'overview_expense_models.dart';
export 'overview_trend_models.dart';

Decimal? _parseNullableDecimal(Object? value) {
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;
  return MoneyUtils.tryParse(raw);
}

DateTime? _parseDate(Object? value) {
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

/// 资产分布切片（对齐后端 `AssetAllocationItem`）。
@immutable
class AssetAllocationItem {
  const AssetAllocationItem({
    required this.category,
    required this.label,
    required this.amount,
    required this.ratio,
  });

  final String category;
  final String label;
  final Decimal amount;
  final Decimal ratio;

  factory AssetAllocationItem.fromJson(Map<String, dynamic> json) {
    return AssetAllocationItem(
      category: json['category']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      amount: MoneyUtils.parse(json['amount']),
      ratio: MoneyUtils.parse(json['ratio']),
    );
  }
}

/// 持仓异动 Top（对齐后端 `TopMoverItem`）。
@immutable
class TopMoverItem {
  const TopMoverItem({
    required this.assetId,
    this.positionId,
    required this.symbol,
    required this.name,
    required this.assetClass,
    required this.latestPrice,
    this.changePct,
    required this.todayPnlBase,
    this.livePnlBase,
    this.yesterdayPnlBase,
    this.yesterdayChangePct,
    this.liveStatus = 'live',
    this.priceDate,
    this.isEstimated = false,
    this.valuationDetail,
  });

  final String assetId;
  final String? positionId;
  final String symbol;
  final String name;
  final String assetClass;
  final Decimal latestPrice;
  final Decimal? changePct;
  final Decimal todayPnlBase;
  final Decimal? livePnlBase;
  final Decimal? yesterdayPnlBase;
  final Decimal? yesterdayChangePct;
  final String liveStatus;
  final DateTime? priceDate;
  final bool isEstimated;
  final String? valuationDetail;

  factory TopMoverItem.fromJson(Map<String, dynamic> json) {
    return TopMoverItem(
      assetId: json['asset_id']?.toString() ?? '',
      positionId: json['position_id']?.toString(),
      symbol: json['symbol']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      assetClass: json['asset_class']?.toString() ?? 'CN_STOCK',
      latestPrice: MoneyUtils.parse(json['latest_price']),
      changePct: _parseNullableDecimal(json['change_pct']),
      todayPnlBase: MoneyUtils.parse(json['today_pnl_base']),
      livePnlBase: _parseNullableDecimal(json['live_pnl_base']),
      yesterdayPnlBase: _parseNullableDecimal(json['yesterday_pnl_base']),
      yesterdayChangePct: _parseNullableDecimal(json['yesterday_change_pct']),
      liveStatus: json['live_status']?.toString() ?? 'live',
      priceDate: _parseDate(json['price_date']),
      isEstimated: json['is_estimated'] == true,
      valuationDetail: json['valuation_detail']?.toString(),
    );
  }
}

/// 迷你趋势点（对齐后端 `MiniTrendPoint`）。
@immutable
class MiniTrendPoint {
  const MiniTrendPoint({
    required this.date,
    required this.netWorth,
    required this.cumulativePnl,
    required this.dailyPnl,
    this.hasFullNetWorth = true,
  });

  final DateTime date;
  final Decimal netWorth;
  final Decimal cumulativePnl;
  final Decimal dailyPnl;
  final bool hasFullNetWorth;

  factory MiniTrendPoint.fromJson(Map<String, dynamic> json) {
    return MiniTrendPoint(
      date: _parseDate(json['date']) ?? DateTime.now(),
      netWorth: MoneyUtils.parse(json['net_worth']),
      cumulativePnl: MoneyUtils.parse(json['cumulative_pnl']),
      dailyPnl: MoneyUtils.parse(json['daily_pnl']),
      hasFullNetWorth: json['has_full_net_worth'] != false,
    );
  }
}

/// 本月脉搏汇总（对齐后端 `MonthPulseSummary`）。
@immutable
class MonthPulseSummary {
  const MonthPulseSummary({
    required this.month,
    required this.monthInvestPnl,
    required this.monthExpense,
    required this.monthIncome,
    required this.monthNetCashflow,
    this.monthSavingRatePct,
    this.monthBudgetLimit,
    required this.monthBudgetUsed,
    this.monthBudgetRatio,
  });

  final String month;
  final Decimal monthInvestPnl;
  final Decimal monthExpense;
  final Decimal monthIncome;
  final Decimal monthNetCashflow;
  final Decimal? monthSavingRatePct;
  final Decimal? monthBudgetLimit;
  final Decimal monthBudgetUsed;
  final Decimal? monthBudgetRatio;

  factory MonthPulseSummary.fromJson(Map<String, dynamic> json) {
    return MonthPulseSummary(
      month: json['month']?.toString() ?? '',
      monthInvestPnl: MoneyUtils.parse(json['month_invest_pnl']),
      monthExpense: MoneyUtils.parse(json['month_expense']),
      monthIncome: MoneyUtils.parse(json['month_income']),
      monthNetCashflow: MoneyUtils.parse(json['month_net_cashflow']),
      monthSavingRatePct: _parseNullableDecimal(json['month_saving_rate_pct']),
      monthBudgetLimit: _parseNullableDecimal(json['month_budget_limit']),
      monthBudgetUsed: MoneyUtils.parse(json['month_budget_used']),
      monthBudgetRatio: _parseNullableDecimal(json['month_budget_ratio']),
    );
  }
}

/// 待到期周期账单提醒（对齐后端 `UpcomingRecurringItem`）。
@immutable
class UpcomingRecurringItem {
  const UpcomingRecurringItem({
    required this.id,
    required this.name,
    required this.txType,
    required this.amount,
    required this.currency,
    required this.nextRunAt,
  });

  final String id;
  final String name;
  final String txType;
  final Decimal amount;
  final String currency;
  final DateTime nextRunAt;

  factory UpcomingRecurringItem.fromJson(Map<String, dynamic> json) {
    return UpcomingRecurringItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '周期账单',
      txType: json['tx_type']?.toString() ?? 'expense',
      amount: MoneyUtils.parse(json['amount']),
      currency: json['currency']?.toString() ?? 'CNY',
      nextRunAt: _parseDate(json['next_run_at']) ?? DateTime.now(),
    );
  }
}

/// 首页总览响应（对齐后端 `DashboardTodayResponse`）。
@immutable
class DashboardTodayData {
  const DashboardTodayData({
    required this.baseCurrency,
    required this.asOf,
    required this.netWorth,
    required this.totalAssets,
    required this.cashTotal,
    required this.investTotal,
    required this.liabilityTotal,
    this.estimatedNetWorth,
    this.estimatedTotalAssets,
    this.estimatedInvestTotal,
    required this.estimatedFundDelta,
    required this.todayPnl,
    this.todayPnlPct,
    required this.todayExpense,
    required this.todayIncome,
    this.hasEstimated = false,
    this.latestSettledDate,
    this.yesterdaySettledPnl,
    this.yesterdaySettledPct,
    this.yesterdayStockPnl,
    this.yesterdayFundPnl,
    this.todayLivePnl,
    this.pendingNavCount = 0,
    this.recentPoints = const <MiniTrendPoint>[],
    this.allocation = const <AssetAllocationItem>[],
    this.topMovers = const <TopMoverItem>[],
    this.monthPulse,
    this.recentTransactions = const <RecentTxItem>[],
    this.upcomingRecurring = const <UpcomingRecurringItem>[],
    this.overBudgetCount = 0,
    this.quoteCacheStatus = 'live',
    this.staleQuoteCount = 0,
    this.quotesUpdatedAt,
    this.marketRefreshMode = 'auto',
    this.refreshTimedOut = false,
  });

  final String baseCurrency;
  final DateTime asOf;
  final Decimal netWorth;
  final Decimal totalAssets;
  final Decimal cashTotal;
  final Decimal investTotal;
  final Decimal liabilityTotal;
  final Decimal? estimatedNetWorth;
  final Decimal? estimatedTotalAssets;
  final Decimal? estimatedInvestTotal;
  final Decimal estimatedFundDelta;
  final Decimal todayPnl;
  final Decimal? todayPnlPct;
  final Decimal todayExpense;
  final Decimal todayIncome;
  final bool hasEstimated;
  final DateTime? latestSettledDate;
  final Decimal? yesterdaySettledPnl;
  final Decimal? yesterdaySettledPct;
  final Decimal? yesterdayStockPnl;
  final Decimal? yesterdayFundPnl;
  final Decimal? todayLivePnl;
  final int pendingNavCount;
  final List<MiniTrendPoint> recentPoints;
  final List<AssetAllocationItem> allocation;
  final List<TopMoverItem> topMovers;
  final MonthPulseSummary? monthPulse;
  final List<RecentTxItem> recentTransactions;
  final List<UpcomingRecurringItem> upcomingRecurring;
  final int overBudgetCount;
  final String quoteCacheStatus;
  final int staleQuoteCount;
  final DateTime? quotesUpdatedAt;
  final String marketRefreshMode;
  final bool refreshTimedOut;

  factory DashboardTodayData.fromJson(Map<String, dynamic> json) {
    final pts = json['recent_points'] as List<dynamic>? ?? const <dynamic>[];
    final alloc = json['allocation'] as List<dynamic>? ?? const <dynamic>[];
    final movers = json['top_movers'] as List<dynamic>? ?? const <dynamic>[];
    final recents =
        json['recent_transactions'] as List<dynamic>? ?? const <dynamic>[];
    final upcoming =
        json['upcoming_recurring'] as List<dynamic>? ?? const <dynamic>[];
    final pulse = json['month_pulse'];
    return DashboardTodayData(
      baseCurrency: json['base_currency']?.toString() ?? 'CNY',
      asOf: _parseDate(json['as_of']) ?? DateTime.now(),
      netWorth: MoneyUtils.parse(json['net_worth']),
      totalAssets: MoneyUtils.parse(json['total_assets']),
      cashTotal: MoneyUtils.parse(json['cash_total']),
      investTotal: MoneyUtils.parse(json['invest_total']),
      liabilityTotal: MoneyUtils.parse(json['liability_total']),
      estimatedNetWorth: _parseNullableDecimal(json['estimated_net_worth']),
      estimatedTotalAssets:
          _parseNullableDecimal(json['estimated_total_assets']),
      estimatedInvestTotal:
          _parseNullableDecimal(json['estimated_invest_total']),
      estimatedFundDelta: MoneyUtils.parse(json['estimated_fund_delta']),
      todayPnl: MoneyUtils.parse(json['today_pnl']),
      todayPnlPct: _parseNullableDecimal(json['today_pnl_pct']),
      todayExpense: MoneyUtils.parse(json['today_expense']),
      todayIncome: MoneyUtils.parse(json['today_income']),
      hasEstimated: json['has_estimated'] == true,
      latestSettledDate: _parseDate(json['latest_settled_date']),
      yesterdaySettledPnl: _parseNullableDecimal(json['yesterday_settled_pnl']),
      yesterdaySettledPct: _parseNullableDecimal(json['yesterday_settled_pct']),
      yesterdayStockPnl: _parseNullableDecimal(json['yesterday_stock_pnl']),
      yesterdayFundPnl: _parseNullableDecimal(json['yesterday_fund_pnl']),
      todayLivePnl: _parseNullableDecimal(json['today_live_pnl']),
      pendingNavCount: (json['pending_nav_count'] as num?)?.toInt() ?? 0,
      recentPoints: pts
          .whereType<Map<String, dynamic>>()
          .map(MiniTrendPoint.fromJson)
          .toList(growable: false),
      allocation: alloc
          .whereType<Map<String, dynamic>>()
          .map(AssetAllocationItem.fromJson)
          .toList(growable: false),
      topMovers: movers
          .whereType<Map<String, dynamic>>()
          .map(TopMoverItem.fromJson)
          .toList(growable: false),
      monthPulse: pulse is Map<String, dynamic>
          ? MonthPulseSummary.fromJson(pulse)
          : null,
      recentTransactions: recents
          .whereType<Map<String, dynamic>>()
          .map(RecentTxItem.fromJson)
          .toList(growable: false),
      upcomingRecurring: upcoming
          .whereType<Map<String, dynamic>>()
          .map(UpcomingRecurringItem.fromJson)
          .toList(growable: false),
      overBudgetCount: (json['over_budget_count'] as num?)?.toInt() ?? 0,
      quoteCacheStatus: json['quote_cache_status']?.toString() ?? 'live',
      staleQuoteCount: (json['stale_quote_count'] as num?)?.toInt() ?? 0,
      quotesUpdatedAt: _parseDate(json['quotes_updated_at']),
      marketRefreshMode: json['market_refresh_mode']?.toString() ?? 'auto',
      refreshTimedOut: json['refresh_timed_out'] == true,
    );
  }
}

/// 趋势与统计子模型见 [overview_trend_models.dart]。

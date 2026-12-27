import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';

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

/// 单日单个持仓收益归因（对齐后端 `DailyHoldingPnlItem`）。
@immutable
class DailyHoldingPnlData {
  const DailyHoldingPnlData({
    required this.symbol,
    required this.name,
    required this.assetClass,
    required this.category,
    required this.pnlBase,
    this.changePct,
    this.marketValueBase,
  });

  final String symbol;
  final String name;
  final String assetClass;
  final String category; // 持仓品类：stock（股票）| fund（基金）| crypto（加密）
  final Decimal pnlBase;
  final Decimal? changePct;
  final Decimal? marketValueBase;

  factory DailyHoldingPnlData.fromJson(Map<String, dynamic> json) {
    return DailyHoldingPnlData(
      symbol: json['symbol']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      assetClass: json['asset_class']?.toString() ?? 'CN_STOCK',
      category: json['category']?.toString() ?? 'stock',
      pnlBase: MoneyUtils.parse(json['pnl_base']),
      changePct: _parseNullableDecimal(json['change_pct']),
      marketValueBase: _parseNullableDecimal(json['market_value_base']),
    );
  }
}

/// 资产与投资单日快照点（对齐后端 `TrendPointOut`）。
@immutable
class TrendPointData {
  const TrendPointData({
    required this.date,
    required this.netWorth,
    required this.cashTotal,
    required this.investTotal,
    required this.liabilityTotal,
    required this.dailyPnl,
    required this.dailyExpense,
    required this.dailyIncome,
    this.netWorthDelta,
    this.hasEstimated = false,
    this.dailyPnlPct,
    required this.stockPnl,
    required this.fundPnl,
    required this.cryptoPnl,
    required this.cumulativePnl,
    this.netValueIndex,
    this.settlementStatus = 'settled',
    this.hasFullNetWorth = true,
    this.note,
    this.items = const <DailyHoldingPnlData>[],
  });

  final DateTime date;
  final Decimal netWorth;
  final Decimal cashTotal;
  final Decimal investTotal;
  final Decimal liabilityTotal;
  final Decimal dailyPnl;
  final Decimal dailyExpense;
  final Decimal dailyIncome;
  final Decimal? netWorthDelta;
  final bool hasEstimated;
  final Decimal? dailyPnlPct;
  final Decimal stockPnl;
  final Decimal fundPnl;
  final Decimal cryptoPnl;
  final Decimal cumulativePnl;
  /// 累计净值指数（基准 1000.0，用于跨周期净值走势对比）。
  final Decimal? netValueIndex;
  /// 公布日结算状态（settled / intraday / non_trading / pending）。
  final String settlementStatus;
  /// 是否包含完整净资产快照（false 时仅具部分指标，不可直接计入净值增量）。
  final bool hasFullNetWorth;
  final String? note;
  final List<DailyHoldingPnlData> items;

  factory TrendPointData.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const <dynamic>[];
    return TrendPointData(
      date: _parseDate(json['date']) ?? DateTime.now(),
      netWorth: MoneyUtils.parse(json['net_worth']),
      cashTotal: MoneyUtils.parse(json['cash_total']),
      investTotal: MoneyUtils.parse(json['invest_total']),
      liabilityTotal: MoneyUtils.parse(json['liability_total']),
      dailyPnl: MoneyUtils.parse(json['daily_pnl']),
      dailyExpense: MoneyUtils.parse(json['daily_expense']),
      dailyIncome: MoneyUtils.parse(json['daily_income']),
      netWorthDelta: _parseNullableDecimal(json['net_worth_delta']),
      hasEstimated: json['has_estimated'] == true,
      dailyPnlPct: _parseNullableDecimal(json['daily_pnl_pct']),
      stockPnl: MoneyUtils.parse(json['stock_pnl']),
      fundPnl: MoneyUtils.parse(json['fund_pnl']),
      cryptoPnl: MoneyUtils.parse(json['crypto_pnl']),
      cumulativePnl: MoneyUtils.parse(json['cumulative_pnl']),
      netValueIndex: _parseNullableDecimal(json['net_value_index']),
      settlementStatus: json['settlement_status']?.toString() ?? 'settled',
      hasFullNetWorth: json['has_full_net_worth'] != false,
      note: json['note']?.toString(),
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(DailyHoldingPnlData.fromJson)
          .toList(growable: false),
    );
  }
}

/// 区间投资分析指标（对齐后端 `InvestmentPeriodAnalytics`）。
@immutable
class InvestmentPeriodAnalytics {
  const InvestmentPeriodAnalytics({
    required this.cumulativePnl,
    this.cumulativeRatePct,
    required this.netValueIndex,
    this.tradingDays = 0,
    this.winDays = 0,
    this.lossDays = 0,
    this.flatDays = 0,
    this.winRatePct,
    required this.maxDrawdownPct,
    this.profitLossRatio,
    required this.avgDailyPnl,
    this.bestDayDate,
    this.bestDayPnl,
    this.worstDayDate,
    this.worstDayPnl,
  });

  final Decimal cumulativePnl;
  final Decimal? cumulativeRatePct;
  final Decimal netValueIndex;
  final int tradingDays;
  final int winDays;
  final int lossDays;
  final int flatDays;
  final Decimal? winRatePct;
  final Decimal maxDrawdownPct;
  final Decimal? profitLossRatio;
  final Decimal avgDailyPnl;
  final DateTime? bestDayDate;
  final Decimal? bestDayPnl;
  final DateTime? worstDayDate;
  final Decimal? worstDayPnl;

  factory InvestmentPeriodAnalytics.fromJson(Map<String, dynamic> json) {
    return InvestmentPeriodAnalytics(
      cumulativePnl: MoneyUtils.parse(json['cumulative_pnl']),
      cumulativeRatePct: _parseNullableDecimal(json['cumulative_rate_pct']),
      netValueIndex: MoneyUtils.parse(
        json['net_value_index'],
        fallback: Decimal.fromInt(1000),
      ),
      tradingDays: (json['trading_days'] as num?)?.toInt() ?? 0,
      winDays: (json['win_days'] as num?)?.toInt() ?? 0,
      lossDays: (json['loss_days'] as num?)?.toInt() ?? 0,
      flatDays: (json['flat_days'] as num?)?.toInt() ?? 0,
      winRatePct: _parseNullableDecimal(json['win_rate_pct']),
      maxDrawdownPct: MoneyUtils.parse(json['max_drawdown_pct']),
      profitLossRatio: _parseNullableDecimal(json['profit_loss_ratio']),
      avgDailyPnl: MoneyUtils.parse(json['avg_daily_pnl']),
      bestDayDate: _parseDate(json['best_day_date']),
      bestDayPnl: _parseNullableDecimal(json['best_day_pnl']),
      worstDayDate: _parseDate(json['worst_day_date']),
      worstDayPnl: _parseNullableDecimal(json['worst_day_pnl']),
    );
  }
}

/// 持仓累计盈亏归因（对齐后端 `HoldingCumulativeAttributionItem`）。
@immutable
class HoldingAttributionItem {
  const HoldingAttributionItem({
    required this.symbol,
    required this.name,
    required this.assetClass,
    this.positionId,
    required this.cumulativePnl,
    this.winDays = 0,
    this.lossDays = 0,
    required this.latestPnl,
  });

  final String symbol;
  final String name;
  final String assetClass;
  final String? positionId;
  final Decimal cumulativePnl;
  final int winDays;
  final int lossDays;
  final Decimal latestPnl;

  factory HoldingAttributionItem.fromJson(Map<String, dynamic> json) {
    return HoldingAttributionItem(
      symbol: json['symbol']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      assetClass: json['asset_class']?.toString() ?? 'CN_STOCK',
      positionId: json['position_id']?.toString(),
      cumulativePnl: MoneyUtils.parse(json['cumulative_pnl']),
      winDays: (json['win_days'] as num?)?.toInt() ?? 0,
      lossDays: (json['loss_days'] as num?)?.toInt() ?? 0,
      latestPnl: MoneyUtils.parse(json['latest_pnl']),
    );
  }
}

/// 资产走势与投资统计响应（对齐后端 `DashboardTrendsResponse`）。
@immutable
class DashboardTrendsData {
  const DashboardTrendsData({
    required this.baseCurrency,
    required this.range,
    this.latestSettledDate,
    this.points = const <TrendPointData>[],
    required this.totalPnlInRange,
    required this.totalExpenseInRange,
    required this.analytics,
    this.holdingAttribution = const <HoldingAttributionItem>[],
  });

  final String baseCurrency;
  final String range;
  final DateTime? latestSettledDate;
  final List<TrendPointData> points;
  final Decimal totalPnlInRange;
  final Decimal totalExpenseInRange;
  final InvestmentPeriodAnalytics analytics;
  final List<HoldingAttributionItem> holdingAttribution;

  factory DashboardTrendsData.fromJson(Map<String, dynamic> json) {
    final pts = json['points'] as List<dynamic>? ?? const <dynamic>[];
    final attrs =
        json['holding_attribution'] as List<dynamic>? ?? const <dynamic>[];
    final analyticsJson = json['analytics'];
    return DashboardTrendsData(
      baseCurrency: json['base_currency']?.toString() ?? 'CNY',
      range: json['range']?.toString() ?? 'all',
      latestSettledDate: _parseDate(json['latest_settled_date']),
      points: pts
          .whereType<Map<String, dynamic>>()
          .map(TrendPointData.fromJson)
          .toList(growable: false),
      totalPnlInRange: MoneyUtils.parse(json['total_pnl_in_range']),
      totalExpenseInRange: MoneyUtils.parse(json['total_expense_in_range']),
      analytics: analyticsJson is Map<String, dynamic>
          ? InvestmentPeriodAnalytics.fromJson(analyticsJson)
          : InvestmentPeriodAnalytics.fromJson(const <String, dynamic>{}),
      holdingAttribution: attrs
          .whereType<Map<String, dynamic>>()
          .map(HoldingAttributionItem.fromJson)
          .toList(growable: false),
    );
  }
}

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';

/// 后端 `PositionItemOut` 模型（全链路 [Decimal]）。
@immutable
class PositionItem {
  const PositionItem({
    required this.positionId,
    required this.accountId,
    required this.accountName,
    required this.assetId,
    required this.assetClass,
    required this.symbol,
    required this.name,
    required this.currency,
    required this.quantity,
    required this.avgCost,
    required this.avgCostFx,
    required this.realizedPnl,
    required this.dividendTotal,
    required this.latestPrice,
    this.prevClose,
    this.changePct,
    this.priceDate,
    this.isEstimated = false,
    this.stale = false,
    this.quoteSource = '',
    this.valuationTier,
    this.valuationDetail,
    this.navDate,
    this.asOf,
    required this.baseCurrency,
    required this.currentFxRate,
    required this.costBasisBase,
    required this.marketValueNative,
    required this.marketValueBase,
    this.settledMarketValueBase,
    required this.unrealizedPnlBase,
    this.unrealizedPnlPct,
    required this.assetPnlBase,
    required this.fxPnlBase,
    required this.todayPnlBase,
    required this.realizedPnlBase,
    required this.dividendTotalBase,
    this.yesterdayPnlBase,
    this.yesterdayChangePct,
    this.settledDate,
    this.livePnlBase,
    this.liveChangePct,
    this.liveStatus = 'closed',
    required this.weightPct,
    this.breakevenGainPct,
    this.profitCushionPct,
    this.sparkline = const <Decimal>[],
    this.isClosed = false,
    this.roundCount = 1,
    this.closedAt,
    this.currentRoundStartDate,
  });

  final String positionId;
  final String accountId;
  final String accountName;
  final String assetId;
  final String assetClass;
  final String symbol;
  final String name;
  final String currency;
  final Decimal quantity;
  final Decimal avgCost;
  final Decimal avgCostFx;
  final Decimal realizedPnl;
  final Decimal dividendTotal;
  final Decimal latestPrice;
  final Decimal? prevClose;
  final Decimal? changePct;
  final String? priceDate;
  final bool isEstimated;
  final bool stale;
  final String quoteSource;
  final String? valuationTier;
  final String? valuationDetail;
  final String? navDate;
  final DateTime? asOf;
  final String baseCurrency;
  final Decimal currentFxRate;
  final Decimal costBasisBase;
  final Decimal marketValueNative;
  final Decimal marketValueBase;
  final Decimal? settledMarketValueBase;
  final Decimal unrealizedPnlBase;
  final Decimal? unrealizedPnlPct;
  /// 标的自身价格波动盈亏（剔除汇率变动，折算主币种）。
  final Decimal assetPnlBase;
  /// 汇率变动贡献的折算盈亏（主币种）。
  final Decimal fxPnlBase;
  final Decimal todayPnlBase;
  final Decimal realizedPnlBase;
  final Decimal dividendTotalBase;
  /// 昨日官方结算盈亏（与下方 `livePnlBase` 今日实时估值双行解耦展示）。
  final Decimal? yesterdayPnlBase;
  final Decimal? yesterdayChangePct;
  final String? settledDate;
  /// 今日盘中实时/估值盈亏。
  final Decimal? livePnlBase;
  final Decimal? liveChangePct;
  /// 实时态标识（live / closed / pending_nav / intraday 等）。
  final String liveStatus;
  final Decimal weightPct;
  final Decimal? breakevenGainPct;
  final Decimal? profitCushionPct;
  final List<Decimal> sparkline;
  final bool isClosed;
  final int roundCount;
  final String? closedAt;
  final String? currentRoundStartDate;

  /// 品类归类：`'stock' | 'fund' | 'crypto'`。
  String get holdingCategory => switch (assetClass) {
        'CN_STOCK' || 'HK_STOCK' || 'US_STOCK' => 'stock',
        'CN_FUND' || 'CN_QDII' => 'fund',
        'CRYPTO' => 'crypto',
        _ => 'stock',
      };

  /// 持有份额单位后缀（股票 `股` / 基金 `份` / 虚拟货币留空）。
  String get quantityUnitLabel => switch (holdingCategory) {
        'stock' => '股',
        'fund' => '份',
        _ => '',
      };

  /// 统一紧凑品类徽标文案。
  String get categoryBadge => switch (assetClass) {
        'CN_STOCK' => '股票·A股',
        'HK_STOCK' => '股票·港股',
        'US_STOCK' => '股票·美股',
        'CN_QDII' => '基金·QDII',
        'CN_FUND' => '基金·公募',
        'CRYPTO' => '虚拟货币',
        _ => assetClass,
      };

  /// 累计收益 = 持有收益 + 已实现 + 分红（纯 Decimal）。
  Decimal get cumulativePnlBase =>
      unrealizedPnlBase + realizedPnlBase + dividendTotalBase;

  /// 累计收益率（成本为 0 时返回 null）。
  Decimal? get cumulativePnlPct => costBasisBase > Decimal.zero
      ? MoneyUtils.percentOf(cumulativePnlBase, costBasisBase)
      : null;

  factory PositionItem.fromJson(Map<String, dynamic> json) {
    Decimal? optDec(String key) {
      final raw = json[key];
      return raw != null ? MoneyUtils.tryParse(raw.toString()) : null;
    }

    final sparkRaw = json['sparkline'];
    return PositionItem(
      positionId: json['position_id']?.toString() ?? '',
      accountId: json['account_id']?.toString() ?? '',
      accountName: json['account_name']?.toString() ?? '',
      assetId: json['asset_id']?.toString() ?? '',
      assetClass: json['asset_class']?.toString() ?? 'CN_STOCK',
      symbol: json['symbol']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
      quantity: MoneyUtils.parse(json['quantity']),
      avgCost: MoneyUtils.parse(json['avg_cost']),
      avgCostFx: MoneyUtils.parse(json['avg_cost_fx'], fallback: Decimal.one),
      realizedPnl: MoneyUtils.parse(json['realized_pnl']),
      dividendTotal: MoneyUtils.parse(json['dividend_total']),
      latestPrice: MoneyUtils.parse(json['latest_price']),
      prevClose: optDec('prev_close'),
      changePct: optDec('change_pct'),
      priceDate: json['price_date']?.toString(),
      isEstimated: json['is_estimated'] == true,
      stale: json['stale'] == true,
      quoteSource: json['quote_source']?.toString() ?? '',
      valuationTier: json['valuation_tier']?.toString(),
      valuationDetail: json['valuation_detail']?.toString(),
      navDate: json['nav_date']?.toString(),
      asOf: DateTime.tryParse(json['as_of']?.toString() ?? ''),
      baseCurrency: (json['base_currency']?.toString() ?? 'CNY').toUpperCase(),
      currentFxRate:
          MoneyUtils.parse(json['current_fx_rate'], fallback: Decimal.one),
      costBasisBase: MoneyUtils.parse(json['cost_basis_base']),
      marketValueNative: MoneyUtils.parse(json['market_value_native']),
      marketValueBase: MoneyUtils.parse(json['market_value_base']),
      settledMarketValueBase: optDec('settled_market_value_base'),
      unrealizedPnlBase: MoneyUtils.parse(json['unrealized_pnl_base']),
      unrealizedPnlPct: optDec('unrealized_pnl_pct'),
      assetPnlBase: MoneyUtils.parse(json['asset_pnl_base']),
      fxPnlBase: MoneyUtils.parse(json['fx_pnl_base']),
      todayPnlBase: MoneyUtils.parse(json['today_pnl_base']),
      realizedPnlBase: MoneyUtils.parse(json['realized_pnl_base']),
      dividendTotalBase: MoneyUtils.parse(json['dividend_total_base']),
      yesterdayPnlBase: optDec('yesterday_pnl_base'),
      yesterdayChangePct: optDec('yesterday_change_pct'),
      settledDate: json['settled_date']?.toString(),
      livePnlBase: optDec('live_pnl_base'),
      liveChangePct: optDec('live_change_pct'),
      liveStatus: json['live_status']?.toString() ?? 'closed',
      weightPct: MoneyUtils.parse(json['weight_pct']),
      breakevenGainPct: optDec('breakeven_gain_pct'),
      profitCushionPct: optDec('profit_cushion_pct'),
      sparkline: sparkRaw is List
          ? sparkRaw.map((e) => MoneyUtils.parse(e)).toList(growable: false)
          : const <Decimal>[],
      isClosed: json['is_closed'] == true,
      roundCount: (json['round_count'] as num?)?.toInt() ?? 1,
      closedAt: json['closed_at']?.toString(),
      currentRoundStartDate: json['current_round_start_date']?.toString(),
    );
  }
}

/// 后端 `PositionsSummaryOut` 模型。
@immutable
class PositionsSummary {
  const PositionsSummary({
    required this.baseCurrency,
    required this.totalMarketValue,
    required this.totalCostBasis,
    required this.totalUnrealizedPnl,
    this.totalUnrealizedPnlPct,
    required this.totalAssetPnl,
    required this.totalFxPnl,
    required this.totalTodayPnl,
    required this.totalRealizedPnl,
    required this.totalDividend,
    this.hasEstimated = false,
    required this.futuresEquityBase,
    required this.futuresUnrealizedPnlBase,
    required this.futuresTodayPnlBase,
    required this.futuresPositionCount,
    this.latestSettledDate,
    this.yesterdaySettledPnl,
    this.yesterdaySettledPct,
    this.todayLivePnl,
    this.todayLiveCount = 0,
    this.pendingNavCount = 0,
  });

  final String baseCurrency;
  final Decimal totalMarketValue;
  final Decimal totalCostBasis;
  final Decimal totalUnrealizedPnl;
  final Decimal? totalUnrealizedPnlPct;
  final Decimal totalAssetPnl;
  final Decimal totalFxPnl;
  final Decimal totalTodayPnl;
  final Decimal totalRealizedPnl;
  final Decimal totalDividend;
  final bool hasEstimated;
  final Decimal futuresEquityBase;
  final Decimal futuresUnrealizedPnlBase;
  final Decimal futuresTodayPnlBase;
  final int futuresPositionCount;
  final String? latestSettledDate;
  final Decimal? yesterdaySettledPnl;
  final Decimal? yesterdaySettledPct;
  final Decimal? todayLivePnl;
  final int todayLiveCount;
  final int pendingNavCount;

  factory PositionsSummary.fromJson(Map<String, dynamic> json) {
    Decimal? optDec(String key) {
      final raw = json[key];
      return raw != null ? MoneyUtils.tryParse(raw.toString()) : null;
    }

    return PositionsSummary(
      baseCurrency: (json['base_currency']?.toString() ?? 'CNY').toUpperCase(),
      totalMarketValue: MoneyUtils.parse(json['total_market_value']),
      totalCostBasis: MoneyUtils.parse(json['total_cost_basis']),
      totalUnrealizedPnl: MoneyUtils.parse(json['total_unrealized_pnl']),
      totalUnrealizedPnlPct: optDec('total_unrealized_pnl_pct'),
      totalAssetPnl: MoneyUtils.parse(json['total_asset_pnl']),
      totalFxPnl: MoneyUtils.parse(json['total_fx_pnl']),
      totalTodayPnl: MoneyUtils.parse(json['total_today_pnl']),
      totalRealizedPnl: MoneyUtils.parse(json['total_realized_pnl']),
      totalDividend: MoneyUtils.parse(json['total_dividend']),
      hasEstimated: json['has_estimated'] == true,
      futuresEquityBase: MoneyUtils.parse(json['futures_equity_base']),
      futuresUnrealizedPnlBase:
          MoneyUtils.parse(json['futures_unrealized_pnl_base']),
      futuresTodayPnlBase: MoneyUtils.parse(json['futures_today_pnl_base']),
      futuresPositionCount:
          (json['futures_position_count'] as num?)?.toInt() ?? 0,
      latestSettledDate: json['latest_settled_date']?.toString(),
      yesterdaySettledPnl: optDec('yesterday_settled_pnl'),
      yesterdaySettledPct: optDec('yesterday_settled_pct'),
      todayLivePnl: optDec('today_live_pnl'),
      todayLiveCount: (json['today_live_count'] as num?)?.toInt() ?? 0,
      pendingNavCount: (json['pending_nav_count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 后端 `PositionsResponse` 模型。
@immutable
class PositionsResponse {
  const PositionsResponse({
    required this.summary,
    required this.items,
    required this.fetchedAt,
    this.quoteCacheStatus = 'live',
    this.staleQuoteCount = 0,
    this.quotesUpdatedAt,
    this.fromCache = false,
  });

  final PositionsSummary summary;
  final List<PositionItem> items;
  final DateTime fetchedAt;
  final String quoteCacheStatus;
  final int staleQuoteCount;
  final DateTime? quotesUpdatedAt;
  final bool fromCache;

  factory PositionsResponse.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    final rawItems = json['items'];
    return PositionsResponse(
      summary: PositionsSummary.fromJson(
        (json['summary'] as Map<String, dynamic>?) ?? const {},
      ),
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(PositionItem.fromJson)
              .toList(growable: false)
          : const <PositionItem>[],
      fetchedAt: DateTime.tryParse(json['fetched_at']?.toString() ?? '') ??
          DateTime.now(),
      quoteCacheStatus: json['quote_cache_status']?.toString() ?? 'live',
      staleQuoteCount: (json['stale_quote_count'] as num?)?.toInt() ?? 0,
      quotesUpdatedAt:
          DateTime.tryParse(json['quotes_updated_at']?.toString() ?? ''),
      fromCache: fromCache,
    );
  }
}

/// 判断 `YYYY-MM-DD` 结算日期是否等于用户本地当天。
bool isSettledDateToday(String? ymd, [DateTime? now]) {
  final raw = ymd?.trim() ?? '';
  if (raw.isEmpty) return false;
  final local = (now ?? DateTime.now()).toLocal();
  final today =
      '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  return raw == today;
}

/// 动态生成已结算收益列/指标文案（当日已结算显示「已结 / 今日已结」，否则显示「昨日 / 昨日结算」）。
String settledMetricLabel(
  String? ymd, {
  bool short = false,
  bool footer = false,
  DateTime? now,
}) {
  if (isSettledDateToday(ymd, now)) {
    return short ? '已结' : '今日已结';
  }
  return (short || footer) ? '昨日' : '昨日结算';
}

/// 生成 `closed` 且暂无实时盈亏时的状态文案（工作日当日净值已结算的基金标为「待开盘」，避免误导为提前休市）。
String closedNoLiveLabel({
  required PositionItem item,
  String? latestSettledDate,
  DateTime? now,
}) {
  final localNow = (now ?? DateTime.now()).toLocal();
  if (localNow.weekday >= DateTime.saturday) return '休市';
  if (item.holdingCategory == 'fund' &&
      isSettledDateToday(item.settledDate ?? latestSettledDate, localNow)) {
    return '待开盘';
  }
  return '休市';
}

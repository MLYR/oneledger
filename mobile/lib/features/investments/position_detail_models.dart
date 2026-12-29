import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';
import 'investment_models.dart';
import 'position_round_models.dart';

export 'position_round_models.dart';

/// 后端 `PositionPricePoint` 模型。
@immutable
class PositionPricePoint {
  const PositionPricePoint({
    required this.tradeDate,
    required this.closePrice,
    this.isEstimated = false,
  });

  final String tradeDate;
  final Decimal closePrice;
  final bool isEstimated;

  factory PositionPricePoint.fromJson(Map<String, dynamic> json) =>
      PositionPricePoint(
        tradeDate: json['trade_date']?.toString() ?? '',
        closePrice: MoneyUtils.parse(json['close_price']),
        isEstimated: json['is_estimated'] == true,
      );
}

/// 后端 `PositionDailyPnlPoint` 模型。
@immutable
class PositionDailyPnlPoint {
  const PositionDailyPnlPoint({
    required this.date,
    required this.dailyPnl,
    this.changePct,
    required this.cumulativePnl,
    this.settlementStatus = 'settled',
  });

  final String date;
  final Decimal dailyPnl;
  final Decimal? changePct;
  final Decimal cumulativePnl;
  /// 公布日结算状态（如 settled / intraday / non_trading / pending）。
  final String settlementStatus;

  factory PositionDailyPnlPoint.fromJson(Map<String, dynamic> json) =>
      PositionDailyPnlPoint(
        date: json['date']?.toString() ?? '',
        dailyPnl: MoneyUtils.parse(json['daily_pnl']),
        changePct: json['change_pct'] != null
            ? MoneyUtils.tryParse(json['change_pct'].toString())
            : null,
        cumulativePnl: MoneyUtils.parse(json['cumulative_pnl']),
        settlementStatus: json['settlement_status']?.toString() ?? 'settled',
      );
}

/// 后端 `PositionDetailMetrics` 模型。
@immutable
class PositionDetailMetrics {
  const PositionDetailMetrics({
    required this.portfolioWeightPct,
    required this.totalAssetWeightPct,
    this.breakevenGainPct,
    this.profitCushionPct,
    required this.totalReturnBase,
    this.totalReturnPct,
    required this.holdingDays,
    this.firstTxDate,
    this.periodHighPrice,
    this.periodLowPrice,
    required this.winDays,
    required this.lossDays,
    required this.flatDays,
    this.winRatePct,
    this.bestDayDate,
    this.bestDayPnl,
    this.worstDayDate,
    this.worstDayPnl,
    required this.cumulativeDailyPnl,
    this.roundCount = 1,
    this.currentRoundHoldingDays = 0,
    this.currentRoundStartDate,
    this.currentRoundRealizedPnlBase,
    this.currentRoundDividendBase,
  });

  final Decimal portfolioWeightPct;
  final Decimal totalAssetWeightPct;
  final Decimal? breakevenGainPct;
  final Decimal? profitCushionPct;
  final Decimal totalReturnBase;
  final Decimal? totalReturnPct;
  final int holdingDays;
  final String? firstTxDate;
  final Decimal? periodHighPrice;
  final Decimal? periodLowPrice;
  final int winDays;
  final int lossDays;
  final int flatDays;
  final Decimal? winRatePct;
  final String? bestDayDate;
  final Decimal? bestDayPnl;
  final String? worstDayDate;
  final Decimal? worstDayPnl;
  final Decimal cumulativeDailyPnl;
  final int roundCount;
  final int currentRoundHoldingDays;
  final String? currentRoundStartDate;
  final Decimal? currentRoundRealizedPnlBase;
  final Decimal? currentRoundDividendBase;

  factory PositionDetailMetrics.fromJson(Map<String, dynamic> json) {
    Decimal? opt(String k) =>
        json[k] != null ? MoneyUtils.tryParse(json[k].toString()) : null;
    return PositionDetailMetrics(
      portfolioWeightPct: MoneyUtils.parse(json['portfolio_weight_pct']),
      totalAssetWeightPct: MoneyUtils.parse(json['total_asset_weight_pct']),
      breakevenGainPct: opt('breakeven_gain_pct'),
      profitCushionPct: opt('profit_cushion_pct'),
      totalReturnBase: MoneyUtils.parse(json['total_return_base']),
      totalReturnPct: opt('total_return_pct'),
      holdingDays: (json['holding_days'] as num?)?.toInt() ?? 0,
      firstTxDate: json['first_tx_date']?.toString(),
      periodHighPrice: opt('period_high_price'),
      periodLowPrice: opt('period_low_price'),
      winDays: (json['win_days'] as num?)?.toInt() ?? 0,
      lossDays: (json['loss_days'] as num?)?.toInt() ?? 0,
      flatDays: (json['flat_days'] as num?)?.toInt() ?? 0,
      winRatePct: opt('win_rate_pct'),
      bestDayDate: json['best_day_date']?.toString(),
      bestDayPnl: opt('best_day_pnl'),
      worstDayDate: json['worst_day_date']?.toString(),
      worstDayPnl: opt('worst_day_pnl'),
      cumulativeDailyPnl: MoneyUtils.parse(json['cumulative_daily_pnl']),
      roundCount: (json['round_count'] as num?)?.toInt() ?? 1,
      currentRoundHoldingDays:
          (json['current_round_holding_days'] as num?)?.toInt() ?? 0,
      currentRoundStartDate: json['current_round_start_date']?.toString(),
      currentRoundRealizedPnlBase: opt('current_round_realized_pnl_base'),
      currentRoundDividendBase: opt('current_round_dividend_base'),
    );
  }
}

/// 后端 `InvestmentTxOut` 模型。
@immutable
class InvestmentTxItem {
  const InvestmentTxItem({
    required this.id,
    required this.accountId,
    required this.accountName,
    required this.assetId,
    required this.assetClass,
    required this.symbol,
    required this.assetName,
    required this.eventType,
    required this.quantityDelta,
    required this.unitPrice,
    required this.fee,
    required this.currency,
    required this.fxRateUsed,
    this.linkedTxId,
    required this.occurredAt,
    this.note,
  });

  final String id;
  final String accountId;
  final String accountName;
  final String assetId;
  final String assetClass;
  final String symbol;
  final String assetName;
  final String eventType;
  final Decimal quantityDelta;
  final Decimal unitPrice;
  final Decimal fee;
  final String currency;
  final Decimal fxRateUsed;
  final String? linkedTxId;
  final DateTime occurredAt;
  final String? note;

  factory InvestmentTxItem.fromJson(Map<String, dynamic> json) =>
      InvestmentTxItem(
        id: json['id']?.toString() ?? '',
        accountId: json['account_id']?.toString() ?? '',
        accountName: json['account_name']?.toString() ?? '',
        assetId: json['asset_id']?.toString() ?? '',
        assetClass: json['asset_class']?.toString() ?? 'CN_STOCK',
        symbol: json['symbol']?.toString() ?? '',
        assetName: json['asset_name']?.toString() ?? '',
        eventType: json['event_type']?.toString() ?? 'BUY',
        quantityDelta: MoneyUtils.parse(json['quantity_delta']),
        unitPrice: MoneyUtils.parse(json['unit_price']),
        fee: MoneyUtils.parse(json['fee']),
        currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
        fxRateUsed:
            MoneyUtils.parse(json['fx_rate_used'], fallback: Decimal.one),
        linkedTxId: json['linked_tx_id']?.toString(),
        occurredAt: DateTime.tryParse(json['occurred_at']?.toString() ?? '') ??
            DateTime.now(),
        note: json['note']?.toString(),
      );
}

/// 后端 `PositionDetailResponse` 模型。
@immutable
class PositionDetailData {
  const PositionDetailData({
    required this.position,
    required this.metrics,
    required this.priceSeries,
    required this.dailyPnlSeries,
    required this.transactions,
    this.rounds = const <PositionRoundItem>[],
    this.fromCache = false,
  });

  final PositionItem position;
  final PositionDetailMetrics metrics;
  final List<PositionPricePoint> priceSeries;
  final List<PositionDailyPnlPoint> dailyPnlSeries;
  final List<InvestmentTxItem> transactions;
  final List<PositionRoundItem> rounds;
  final bool fromCache;

  factory PositionDetailData.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    final prices = json['price_series'];
    final pnls = json['daily_pnl_series'];
    final txs = json['transactions'];
    final rds = json['rounds'];
    return PositionDetailData(
      position: PositionItem.fromJson(
        (json['position'] as Map<String, dynamic>?) ?? const {},
      ),
      metrics: PositionDetailMetrics.fromJson(
        (json['metrics'] as Map<String, dynamic>?) ?? const {},
      ),
      priceSeries: prices is List
          ? prices
              .whereType<Map<String, dynamic>>()
              .map(PositionPricePoint.fromJson)
              .toList(growable: false)
          : const <PositionPricePoint>[],
      dailyPnlSeries: pnls is List
          ? pnls
              .whereType<Map<String, dynamic>>()
              .map(PositionDailyPnlPoint.fromJson)
              .toList(growable: false)
          : const <PositionDailyPnlPoint>[],
      transactions: txs is List
          ? txs
              .whereType<Map<String, dynamic>>()
              .map(InvestmentTxItem.fromJson)
              .toList(growable: false)
          : const <InvestmentTxItem>[],
      rounds: rds is List
          ? rds
              .whereType<Map<String, dynamic>>()
              .map(PositionRoundItem.fromJson)
              .toList(growable: false)
          : const <PositionRoundItem>[],
      fromCache: fromCache,
    );
  }
}

/// 后端 `QdiiPresetItem` 模型。
@immutable
class QdiiPresetItem {
  const QdiiPresetItem({
    required this.key,
    required this.label,
    required this.proxySymbol,
    required this.proxyMarket,
    required this.equityRatio,
    required this.fxPair,
  });

  final String key;
  final String label;
  final String proxySymbol;
  final String proxyMarket;
  final Decimal equityRatio;
  final String fxPair;

  factory QdiiPresetItem.fromJson(Map<String, dynamic> json) => QdiiPresetItem(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        proxySymbol: json['proxy_symbol']?.toString() ?? '',
        proxyMarket: json['proxy_market']?.toString() ?? 'US_STOCK',
        equityRatio: MoneyUtils.parse(
          json['equity_ratio'],
          fallback: Decimal.parse('0.9'),
        ),
        fxPair: json['fx_pair']?.toString() ?? 'USDCNY',
      );
}

/// 后端 `QdiiValuationConfigOut` 模型。
@immutable
class QdiiConfigData {
  const QdiiConfigData({
    required this.assetId,
    required this.symbol,
    required this.name,
    required this.mode,
    this.proxySymbol,
    this.proxyMarket,
    required this.equityRatio,
    required this.fxPair,
    this.reportQuarter,
    this.top10CoveredCount = 0,
    this.top10WeightSum,
    this.top10WeightedChangePct,
    this.top10EstimatedEquityPct,
    this.isPresetDefault = false,
    this.presets = const <QdiiPresetItem>[],
  });

  final String assetId;
  final String symbol;
  final String name;
  final String mode; // 估值模式：'auto' | 'proxy_index'（代理指数）| 'top10_holdings'（重仓股）
  final String? proxySymbol;
  final String? proxyMarket;
  final Decimal equityRatio;
  final String fxPair;
  final String? reportQuarter;
  final int top10CoveredCount;
  final Decimal? top10WeightSum;
  final Decimal? top10WeightedChangePct;
  final Decimal? top10EstimatedEquityPct;
  final bool isPresetDefault;
  final List<QdiiPresetItem> presets;

  factory QdiiConfigData.fromJson(Map<String, dynamic> json) {
    Decimal? opt(String k) =>
        json[k] != null ? MoneyUtils.tryParse(json[k].toString()) : null;
    final presetsRaw = json['presets'];
    return QdiiConfigData(
      assetId: json['asset_id']?.toString() ?? '',
      symbol: json['symbol']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      mode: json['mode']?.toString() ?? 'auto',
      proxySymbol: json['proxy_symbol']?.toString(),
      proxyMarket: json['proxy_market']?.toString(),
      equityRatio: MoneyUtils.parse(
        json['equity_ratio'],
        fallback: Decimal.parse('0.9'),
      ),
      fxPair: json['fx_pair']?.toString() ?? 'USDCNY',
      reportQuarter: json['report_quarter']?.toString(),
      top10CoveredCount: (json['top10_covered_count'] as num?)?.toInt() ?? 0,
      top10WeightSum: opt('top10_weight_sum'),
      top10WeightedChangePct: opt('top10_weighted_change_pct'),
      top10EstimatedEquityPct: opt('top10_estimated_equity_pct'),
      isPresetDefault: json['is_preset_default'] == true,
      presets: presetsRaw is List
          ? presetsRaw
              .whereType<Map<String, dynamic>>()
              .map(QdiiPresetItem.fromJson)
              .toList(growable: false)
          : const <QdiiPresetItem>[],
    );
  }
}

String investmentEventLabel(String eventType) => switch (eventType) {
      'INITIAL' => '初始建档',
      'BUY' => '买入加仓',
      'SELL' => '卖出减仓',
      'DIVIDEND_CASH' => '现金分红',
      'DIVIDEND_REINVEST' => '红利再投',
      'SPLIT' => '拆股/送股',
      'AIRDROP' => '空投',
      'ADJUST' => '手动调整',
      _ => eventType,
    };

/// 四舍五入至 [maxDecimals] 位后裁剪末尾多余零与小数点。
String trimDecimalText(Decimal value, {int maxDecimals = 4}) {
  final rounded = MoneyUtils.roundHalfUp(value, maxDecimals);
  final raw = rounded.toString();
  if (!raw.contains('.')) return raw;
  return raw.replaceFirst(RegExp(r'\.?0+$'), '');
}

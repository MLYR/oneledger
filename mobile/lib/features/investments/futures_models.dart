import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';

export 'futures_history_models.dart';

/// 后端 `ExchangeFuturesConnectionSummary` 模型。
@immutable
class FuturesConnectionSummary {
  const FuturesConnectionSummary({
    required this.id,
    required this.label,
    required this.accountMode,
    required this.spotAccountId,
    required this.actualEquityUsd,
    required this.actualEquityBase,
    this.uniMmr,
    this.accountStatus,
    required this.futuresUnrealizedUsd,
    required this.futuresUnrealizedBase,
    required this.futuresRealized24hUsd,
    required this.futuresFunding24hUsd,
    required this.futuresCommission24hUsd,
    required this.todayPnlUsd,
    required this.todayPnlBase,
    required this.openPositionCount,
    this.lastSyncedAt,
    required this.lastSyncStatus,
  });

  final String id;
  final String label;
  final String accountMode;
  final String spotAccountId;
  final Decimal actualEquityUsd;
  final Decimal actualEquityBase;
  final Decimal? uniMmr;
  final String? accountStatus;
  final Decimal futuresUnrealizedUsd;
  final Decimal futuresUnrealizedBase;
  final Decimal futuresRealized24hUsd;
  final Decimal futuresFunding24hUsd;
  final Decimal futuresCommission24hUsd;
  final Decimal todayPnlUsd;
  final Decimal todayPnlBase;
  final int openPositionCount;
  final DateTime? lastSyncedAt;
  final String lastSyncStatus;

  factory FuturesConnectionSummary.fromJson(Map<String, dynamic> json) =>
      FuturesConnectionSummary(
        id: json['id']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        accountMode: json['account_mode']?.toString() ?? 'portfolio_margin',
        spotAccountId: json['spot_account_id']?.toString() ?? '',
        actualEquityUsd: MoneyUtils.parse(json['actual_equity_usd']),
        actualEquityBase: MoneyUtils.parse(json['actual_equity_base']),
        uniMmr: json['uni_mmr'] != null
            ? MoneyUtils.tryParse(json['uni_mmr'].toString())
            : null,
        accountStatus: json['account_status']?.toString(),
        futuresUnrealizedUsd: MoneyUtils.parse(json['futures_unrealized_usd']),
        futuresUnrealizedBase:
            MoneyUtils.parse(json['futures_unrealized_base']),
        futuresRealized24hUsd:
            MoneyUtils.parse(json['futures_realized_24h_usd']),
        futuresFunding24hUsd: MoneyUtils.parse(json['futures_funding_24h_usd']),
        futuresCommission24hUsd:
            MoneyUtils.parse(json['futures_commission_24h_usd']),
        todayPnlUsd: MoneyUtils.parse(json['today_pnl_usd']),
        todayPnlBase: MoneyUtils.parse(json['today_pnl_base']),
        openPositionCount:
            (json['open_position_count'] as num?)?.toInt() ?? 0,
        lastSyncedAt:
            DateTime.tryParse(json['last_synced_at']?.toString() ?? ''),
        lastSyncStatus: json['last_sync_status']?.toString() ?? 'never',
      );
}

/// 后端 `FuturesPositionOut` 模型（含全部 7 项仓位明细）。
@immutable
class FuturesPositionItem {
  const FuturesPositionItem({
    required this.id,
    required this.connectionId,
    required this.connectionLabel,
    required this.marketType,
    required this.symbol,
    required this.positionSide,
    required this.positionAmt,
    required this.entryPrice,
    required this.markPrice,
    this.liquidationPrice,
    required this.leverage,
    required this.marginType,
    required this.notionalUsd,
    required this.unrealizedPnlUsd,
    required this.unrealizedPnlBase,
    required this.initialMarginUsd,
    required this.maintMarginUsd,
    this.roePct,
    this.breakEvenPrice,
    required this.openOrderInitialMarginUsd,
    required this.bidNotionalUsd,
    required this.askNotionalUsd,
    this.positionUpdatedAt,
    required this.marginAsset,
  });

  final String id;
  final String connectionId;
  final String connectionLabel;
  final String marketType;
  final String symbol;
  final String positionSide;
  final Decimal positionAmt;
  final Decimal entryPrice;
  final Decimal markPrice;
  final Decimal? liquidationPrice;
  final int leverage;
  final String marginType;
  final Decimal notionalUsd;
  final Decimal unrealizedPnlUsd;
  final Decimal unrealizedPnlBase;
  final Decimal initialMarginUsd;
  final Decimal maintMarginUsd;
  final Decimal? roePct;
  final Decimal? breakEvenPrice;
  final Decimal openOrderInitialMarginUsd;
  final Decimal bidNotionalUsd;
  final Decimal askNotionalUsd;
  final DateTime? positionUpdatedAt;
  final String marginAsset;

  bool get isLong =>
      positionSide == 'LONG' ||
      (positionSide == 'BOTH' && positionAmt >= Decimal.zero);

  factory FuturesPositionItem.fromJson(Map<String, dynamic> json) {
    Decimal? opt(String k) =>
        json[k] != null ? MoneyUtils.tryParse(json[k].toString()) : null;
    return FuturesPositionItem(
      id: json['id']?.toString() ?? '',
      connectionId: json['connection_id']?.toString() ?? '',
      connectionLabel: json['connection_label']?.toString() ?? '',
      marketType: json['market_type']?.toString() ?? 'UM',
      symbol: json['symbol']?.toString() ?? '',
      positionSide: json['position_side']?.toString() ?? 'BOTH',
      positionAmt: MoneyUtils.parse(json['position_amt']),
      entryPrice: MoneyUtils.parse(json['entry_price']),
      markPrice: MoneyUtils.parse(json['mark_price']),
      liquidationPrice: opt('liquidation_price'),
      leverage: (json['leverage'] as num?)?.toInt() ?? 1,
      marginType: json['margin_type']?.toString() ?? 'cross',
      notionalUsd: MoneyUtils.parse(json['notional_usd']),
      unrealizedPnlUsd: MoneyUtils.parse(json['unrealized_pnl_usd']),
      unrealizedPnlBase: MoneyUtils.parse(json['unrealized_pnl_base']),
      initialMarginUsd: MoneyUtils.parse(json['initial_margin_usd']),
      maintMarginUsd: MoneyUtils.parse(json['maint_margin_usd']),
      roePct: opt('roe_pct'),
      breakEvenPrice: opt('break_even_price'),
      openOrderInitialMarginUsd:
          MoneyUtils.parse(json['open_order_initial_margin_usd']),
      bidNotionalUsd: MoneyUtils.parse(json['bid_notional_usd']),
      askNotionalUsd: MoneyUtils.parse(json['ask_notional_usd']),
      positionUpdatedAt:
          DateTime.tryParse(json['position_updated_at']?.toString() ?? ''),
      marginAsset: json['margin_asset']?.toString() ?? 'USDT',
    );
  }
}

/// 后端 `ExchangeFuturesOverviewResponse` 模型。
@immutable
class FuturesOverviewData {
  const FuturesOverviewData({
    required this.baseCurrency,
    required this.usdToBaseFx,
    required this.connectionsCount,
    required this.totalActualEquityUsd,
    required this.totalActualEquityBase,
    required this.totalUnrealizedUsd,
    required this.totalUnrealizedBase,
    required this.totalTodayPnlUsd,
    required this.totalTodayPnlBase,
    required this.totalRealized24hUsd,
    required this.totalFunding24hUsd,
    required this.totalCommission24hUsd,
    required this.totalOpenPositions,
    required this.connections,
    required this.positions,
    this.fromCache = false,
  });

  final String baseCurrency;
  final Decimal usdToBaseFx;
  final int connectionsCount;
  final Decimal totalActualEquityUsd;
  final Decimal totalActualEquityBase;
  final Decimal totalUnrealizedUsd;
  final Decimal totalUnrealizedBase;
  final Decimal totalTodayPnlUsd;
  final Decimal totalTodayPnlBase;
  final Decimal totalRealized24hUsd;
  final Decimal totalFunding24hUsd;
  final Decimal totalCommission24hUsd;
  final int totalOpenPositions;
  final List<FuturesConnectionSummary> connections;
  final List<FuturesPositionItem> positions;
  final bool fromCache;

  Decimal? get primaryUniMmr {
    for (final c in connections) {
      if (c.uniMmr != null) return c.uniMmr;
    }
    return null;
  }

  String? get primaryAccountStatus {
    for (final c in connections) {
      if (c.accountStatus != null && c.accountStatus!.isNotEmpty) {
        return c.accountStatus;
      }
    }
    return null;
  }

  factory FuturesOverviewData.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    final conns = json['connections'];
    final pos = json['positions'];
    return FuturesOverviewData(
      baseCurrency: (json['base_currency']?.toString() ?? 'CNY').toUpperCase(),
      usdToBaseFx:
          MoneyUtils.parse(json['usd_to_base_fx'], fallback: Decimal.one),
      connectionsCount: (json['connections_count'] as num?)?.toInt() ?? 0,
      totalActualEquityUsd: MoneyUtils.parse(json['total_actual_equity_usd']),
      totalActualEquityBase: MoneyUtils.parse(json['total_actual_equity_base']),
      totalUnrealizedUsd: MoneyUtils.parse(json['total_unrealized_usd']),
      totalUnrealizedBase: MoneyUtils.parse(json['total_unrealized_base']),
      totalTodayPnlUsd: MoneyUtils.parse(json['total_today_pnl_usd']),
      totalTodayPnlBase: MoneyUtils.parse(json['total_today_pnl_base']),
      totalRealized24hUsd: MoneyUtils.parse(json['total_realized_24h_usd']),
      totalFunding24hUsd: MoneyUtils.parse(json['total_funding_24h_usd']),
      totalCommission24hUsd: MoneyUtils.parse(json['total_commission_24h_usd']),
      totalOpenPositions: (json['total_open_positions'] as num?)?.toInt() ?? 0,
      connections: conns is List
          ? conns
              .whereType<Map<String, dynamic>>()
              .map(FuturesConnectionSummary.fromJson)
              .toList(growable: false)
          : const <FuturesConnectionSummary>[],
      positions: pos is List
          ? pos
              .whereType<Map<String, dynamic>>()
              .map(FuturesPositionItem.fromJson)
              .toList(growable: false)
          : const <FuturesPositionItem>[],
      fromCache: fromCache,
    );
  }
}

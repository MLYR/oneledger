import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';

/// 后端 `FuturesTradeOut` / `FuturesTradePageOut` 模型。
@immutable
class FuturesTradeItem {
  const FuturesTradeItem({
    required this.id,
    required this.marketType,
    required this.symbol,
    required this.side,
    required this.positionSide,
    required this.price,
    required this.qty,
    required this.realizedPnlUsd,
    required this.commissionUsd,
    required this.isMaker,
    required this.tradedAt,
  });

  final String id;
  final String marketType;
  final String symbol;
  final String side;
  final String positionSide;
  final Decimal price;
  final Decimal qty;
  final Decimal realizedPnlUsd;
  final Decimal commissionUsd;
  final bool isMaker;
  final DateTime tradedAt;

  factory FuturesTradeItem.fromJson(Map<String, dynamic> json) =>
      FuturesTradeItem(
        id: json['id']?.toString() ?? '',
        marketType: json['market_type']?.toString() ?? 'UM',
        symbol: json['symbol']?.toString() ?? '',
        side: json['side']?.toString() ?? 'BUY',
        positionSide: json['position_side']?.toString() ?? 'BOTH',
        price: MoneyUtils.parse(json['price']),
        qty: MoneyUtils.parse(json['qty']),
        realizedPnlUsd: MoneyUtils.parse(json['realized_pnl_usd']),
        commissionUsd: MoneyUtils.parse(json['commission_usd']),
        isMaker: json['is_maker'] == true,
        tradedAt: DateTime.tryParse(json['traded_at']?.toString() ?? '') ??
            DateTime.now(),
      );
}

@immutable
class FuturesTradePage {
  const FuturesTradePage({
    required this.items,
    required this.total,
    required this.totalRealizedUsd,
    required this.totalCommissionUsd,
    this.fromCache = false,
  });

  final List<FuturesTradeItem> items;
  final int total;
  final Decimal totalRealizedUsd;
  final Decimal totalCommissionUsd;
  final bool fromCache;

  factory FuturesTradePage.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    final sum = (json['summary'] as Map<String, dynamic>?) ?? const {};
    final raw = json['items'];
    return FuturesTradePage(
      items: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(FuturesTradeItem.fromJson)
              .toList(growable: false)
          : const <FuturesTradeItem>[],
      total: (json['total'] as num?)?.toInt() ?? 0,
      totalRealizedUsd: MoneyUtils.parse(sum['total_realized_pnl_usd']),
      totalCommissionUsd: MoneyUtils.parse(sum['total_commission_usd']),
      fromCache: fromCache,
    );
  }
}

/// 后端 `FuturesIncomeOut` / `FuturesIncomePageOut` 模型。
@immutable
class FuturesIncomeItem {
  const FuturesIncomeItem({
    required this.id,
    required this.marketType,
    required this.symbol,
    required this.incomeType,
    required this.income,
    required this.asset,
    required this.incomeUsd,
    required this.occurredAt,
  });

  final String id;
  final String marketType;
  final String symbol;
  final String incomeType;
  final Decimal income;
  final String asset;
  final Decimal incomeUsd;
  final DateTime occurredAt;

  factory FuturesIncomeItem.fromJson(Map<String, dynamic> json) =>
      FuturesIncomeItem(
        id: json['id']?.toString() ?? '',
        marketType: json['market_type']?.toString() ?? 'UM',
        symbol: json['symbol']?.toString() ?? '',
        incomeType: json['income_type']?.toString() ?? '',
        income: MoneyUtils.parse(json['income']),
        asset: json['asset']?.toString() ?? 'USDT',
        incomeUsd: MoneyUtils.parse(json['income_usd']),
        occurredAt: DateTime.tryParse(json['occurred_at']?.toString() ?? '') ??
            DateTime.now(),
      );
}

@immutable
class FuturesIncomePage {
  const FuturesIncomePage({
    required this.items,
    required this.total,
    required this.fundingFeeUsd,
    required this.realizedPnlUsd,
    required this.netPnlUsd,
    this.fromCache = false,
  });

  final List<FuturesIncomeItem> items;
  final int total;
  final Decimal fundingFeeUsd;
  final Decimal realizedPnlUsd;
  final Decimal netPnlUsd;
  final bool fromCache;

  factory FuturesIncomePage.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    final sum = (json['summary'] as Map<String, dynamic>?) ?? const {};
    final raw = json['items'];
    return FuturesIncomePage(
      items: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(FuturesIncomeItem.fromJson)
              .toList(growable: false)
          : const <FuturesIncomeItem>[],
      total: (json['total'] as num?)?.toInt() ?? 0,
      fundingFeeUsd: MoneyUtils.parse(sum['funding_fee_usd']),
      realizedPnlUsd: MoneyUtils.parse(sum['realized_pnl_usd']),
      netPnlUsd: MoneyUtils.parse(sum['net_pnl_usd']),
      fromCache: fromCache,
    );
  }
}

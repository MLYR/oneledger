// 单个持仓轮次数据模型（独立拆分以保持 position_detail_models.dart 精简）。
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';

/// 后端 `PositionRoundOut` 模型（纯 Decimal）。
@immutable
class PositionRoundItem {
  const PositionRoundItem({
    required this.roundNo,
    required this.status,
    required this.startedAt,
    this.endedAt,
    required this.holdingDays,
    required this.buyCostBase,
    required this.realizedPnlBase,
    required this.dividendBase,
    required this.unrealizedPnlBase,
    required this.totalPnlBase,
    this.returnPct,
    required this.txCount,
    this.txIds = const <String>[],
  });

  final int roundNo;
  /// 轮次状态：`'open'`（当前持有）或 `'closed'`（已清仓）。
  final String status;
  final String startedAt;
  final String? endedAt;
  final int holdingDays;
  final Decimal buyCostBase;
  final Decimal realizedPnlBase;
  final Decimal dividendBase;
  final Decimal unrealizedPnlBase;
  final Decimal totalPnlBase;
  final Decimal? returnPct;
  final int txCount;
  final List<String> txIds;

  bool get isOpen => status == 'open';

  factory PositionRoundItem.fromJson(Map<String, dynamic> json) {
    Decimal? opt(String k) =>
        json[k] != null ? MoneyUtils.tryParse(json[k].toString()) : null;
    final rawIds = json['tx_ids'];
    return PositionRoundItem(
      roundNo: (json['round_no'] as num?)?.toInt() ?? 1,
      status: json['status']?.toString() ?? 'closed',
      startedAt: json['started_at']?.toString() ?? '',
      endedAt: json['ended_at']?.toString(),
      holdingDays: (json['holding_days'] as num?)?.toInt() ?? 0,
      buyCostBase: MoneyUtils.parse(json['buy_cost_base']),
      realizedPnlBase: MoneyUtils.parse(json['realized_pnl_base']),
      dividendBase: MoneyUtils.parse(json['dividend_base']),
      unrealizedPnlBase: MoneyUtils.parse(json['unrealized_pnl_base']),
      totalPnlBase: MoneyUtils.parse(json['total_pnl_base']),
      returnPct: opt('return_pct'),
      txCount: (json['tx_count'] as num?)?.toInt() ?? 0,
      txIds: rawIds is List
          ? rawIds.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
    );
  }
}

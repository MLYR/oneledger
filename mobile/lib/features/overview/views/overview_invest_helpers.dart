import 'package:decimal/decimal.dart';

import '../../../core/money/money_utils.dart';
import '../overview_trend_models.dart';

/// 投资统计市场筛选标签（0 全部 / 1 A股 / 2 美股 / 3 QDII / 4 虚拟币）。
const investMarketLabels = <String>['全部', 'A股', '美股', 'QDII', '虚拟币'];

bool matchesInvestMarket(String assetClass, int filter) {
  if (filter == 0) return true;
  final upper = assetClass.toUpperCase();
  return switch (filter) {
    1 => upper == 'CN_STOCK' || upper == 'HK_STOCK',
    2 => upper == 'US_STOCK',
    3 => upper == 'CN_QDII' || upper == 'CN_FUND',
    4 => upper == 'CRYPTO' || upper == 'CRYPTO_FUTURES',
    _ => true,
  };
}

/// 根据市场筛选计算某日盈亏（全部时直接取后端 `dailyPnl`）。
Decimal filteredPointPnl(TrendPointData point, int filter) {
  if (filter == 0) return point.dailyPnl;
  var sum = Decimal.zero;
  for (final item in point.items) {
    if (matchesInvestMarket(item.assetClass, filter)) {
      sum += item.pnlBase;
    }
  }
  return sum;
}

/// 计算某市场筛选下的累计曲线点位。
List<Decimal> buildCumulativeSeries(List<TrendPointData> points, int filter) {
  if (filter == 0) {
    return points.map((p) => p.cumulativePnl).toList(growable: false);
  }
  var running = Decimal.zero;
  final out = <Decimal>[];
  for (final p in points) {
    running += filteredPointPnl(p, filter);
    out.add(running);
  }
  return out;
}

/// 纯 Decimal 计算区间热度档位（0..3）。
int computeHeatIntensity(Decimal amount, Decimal maxAbs) {
  final abs = amount.abs();
  if (abs == Decimal.zero || maxAbs <= Decimal.zero) return 0;
  final ratio = MoneyUtils.safeDivide(abs, maxAbs, scale: 3);
  if (ratio >= Decimal.parse('0.66')) return 3;
  if (ratio >= Decimal.parse('0.33')) return 2;
  return 1;
}

/// 筛选后 4 项核心指标快照。
class FilteredInvestMetrics {
  const FilteredInvestMetrics({
    required this.cumulativePnl,
    required this.winRatePct,
    required this.profitLossRatio,
    required this.maxDrawdownPct,
    required this.tradingDays,
    required this.winDays,
  });

  final Decimal cumulativePnl;
  final Decimal? winRatePct;
  final Decimal? profitLossRatio;
  final Decimal? maxDrawdownPct;
  final int tradingDays;
  final int winDays;
}

FilteredInvestMetrics computeFilteredMetrics(
  DashboardTrendsData data,
  int filter,
) {
  if (filter == 0) {
    final a = data.analytics;
    return FilteredInvestMetrics(
      cumulativePnl: a.cumulativePnl,
      winRatePct: a.winRatePct,
      profitLossRatio: a.profitLossRatio,
      maxDrawdownPct: a.maxDrawdownPct,
      tradingDays: a.tradingDays,
      winDays: a.winDays,
    );
  }

  var cum = Decimal.zero;
  var winSum = Decimal.zero;
  var lossSum = Decimal.zero;
  var winDays = 0;
  var lossDays = 0;
  var tradingDays = 0;

  for (final p in data.points) {
    final hasEntry =
        p.items.any((it) => matchesInvestMarket(it.assetClass, filter));
    if (!hasEntry) continue;
    tradingDays++;
    final pnl = filteredPointPnl(p, filter);
    cum += pnl;
    if (pnl > Decimal.zero) {
      winDays++;
      winSum += pnl;
    } else if (pnl < Decimal.zero) {
      lossDays++;
      lossSum += pnl.abs();
    }
  }

  final winRate = tradingDays > 0
      ? MoneyUtils.percentOf(
          Decimal.fromInt(winDays),
          Decimal.fromInt(tradingDays),
          scale: 1,
        )
      : null;
  Decimal? plRatio;
  if (winDays > 0 && lossDays > 0 && lossSum > Decimal.zero) {
    final avgWin =
        MoneyUtils.safeDivide(winSum, Decimal.fromInt(winDays), scale: 4);
    final avgLoss =
        MoneyUtils.safeDivide(lossSum, Decimal.fromInt(lossDays), scale: 4);
    if (avgLoss > Decimal.zero) {
      plRatio = MoneyUtils.safeDivide(avgWin, avgLoss, scale: 2);
    }
  }
  return FilteredInvestMetrics(
    cumulativePnl: cum,
    winRatePct: winRate,
    profitLossRatio: plRatio,
    maxDrawdownPct: null,
    tradingDays: tradingDays,
    winDays: winDays,
  );
}

String settlementStatusLabel(String status) {
  return switch (status) {
    'intraday' => '盘中估',
    'pending_qdii' => '待净值',
    'non_trading' => '休市',
    _ => '已结算',
  };
}

import 'package:decimal/decimal.dart';

import '../../../core/money/money_utils.dart';
import '../../investments/investment_models.dart';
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

/// 筛选后 4 项大类盈亏核心指标快照（全链路纯 Decimal）。
class FilteredInvestMetrics {
  const FilteredInvestMetrics({
    required this.cumulativePnl,
    this.cumulativeRatePct,
    required this.stockPnl,
    required this.fundPnl,
    required this.cryptoPnl,
  });

  final Decimal cumulativePnl;
  final Decimal? cumulativeRatePct;
  final Decimal stockPnl;
  final Decimal fundPnl;
  final Decimal cryptoPnl;
}

FilteredInvestMetrics computeFilteredMetrics(
  DashboardTrendsData data,
  int filter,
) {
  var stock = Decimal.zero;
  var fund = Decimal.zero;
  var crypto = Decimal.zero;
  var cum = Decimal.zero;
  for (final p in data.points) {
    stock += p.stockPnl;
    fund += p.fundPnl;
    crypto += p.cryptoPnl;
    cum += filteredPointPnl(p, filter);
  }
  if (filter == 0) {
    return FilteredInvestMetrics(
      cumulativePnl: data.analytics.cumulativePnl,
      cumulativeRatePct: data.analytics.cumulativeRatePct,
      stockPnl: stock,
      fundPnl: fund,
      cryptoPnl: crypto,
    );
  }
  return FilteredInvestMetrics(
    cumulativePnl: cum,
    cumulativeRatePct: null,
    stockPnl: stock,
    fundPnl: fund,
    cryptoPnl: crypto,
  );
}

/// 当前各品类实时总市值（与时间范围无关；加密含现货 + 币安合约净权益）。
class CategoryCurrentMarketValues {
  const CategoryCurrentMarketValues({
    required this.stockMv,
    required this.fundMv,
    required this.cryptoMv,
  });

  final Decimal stockMv;
  final Decimal fundMv;
  final Decimal cryptoMv;
}

/// 基于活跃持仓与合约净权益汇总当前股票/基金/加密总市值（纯 Decimal）。
CategoryCurrentMarketValues computeCurrentCategoryMarketValues(
  PositionsResponse? resp,
) {
  if (resp == null) {
    return CategoryCurrentMarketValues(
      stockMv: Decimal.zero,
      fundMv: Decimal.zero,
      cryptoMv: Decimal.zero,
    );
  }
  var stock = Decimal.zero;
  var fund = Decimal.zero;
  var crypto = resp.summary.futuresEquityBase;
  for (final p in resp.items) {
    if (p.isClosed || p.quantity <= Decimal.zero) continue;
    switch (p.holdingCategory) {
      case 'fund':
        fund += p.marketValueBase;
      case 'crypto':
        crypto += p.marketValueBase;
      default:
        stock += p.marketValueBase;
    }
  }
  return CategoryCurrentMarketValues(
    stockMv: stock,
    fundMv: fund,
    cryptoMv: crypto,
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

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import 'futures_models.dart';
import 'investment_models.dart';
import 'investment_repository.dart';
import 'position_detail_models.dart';

/// 投资持仓与合约仓库 Provider。
final investmentRepositoryProvider = Provider<InvestmentRepository>((ref) {
  return InvestmentRepository(
    ref.watch(apiDioProvider),
    ref.watch(appDatabaseProvider),
  );
});

/// 全组合持仓列表 Provider（含已清仓元数据，供列表底部折叠区与组合战绩统计复用）。
final positionsProvider = FutureProvider<PositionsResponse>((ref) {
  return ref
      .watch(investmentRepositoryProvider)
      .fetchPositions(includeClosed: true);
});

/// 股票子页市场筛选：`'all' | 'CN_STOCK' | 'HK_STOCK' | 'US_STOCK'`。
final stockMarketFilterProvider = StateProvider<String>((ref) => 'all');

/// 单标的持仓详情 Provider（按 `positionId` 缓存）。
final positionDetailProvider =
    FutureProvider.family<PositionDetailData, String>((ref, positionId) {
  return ref
      .watch(investmentRepositoryProvider)
      .fetchPositionDetail(positionId);
});

/// 币安合约总览 Provider。
final futuresOverviewProvider = FutureProvider<FuturesOverviewData>((ref) {
  return ref.watch(investmentRepositoryProvider).fetchFuturesOverview();
});

/// 合约子视图：0 当前持仓 / 1 成交历史 / 2 资金费率/盈亏。
final futuresSubTabProvider = StateProvider<int>((ref) => 0);

/// 合约成交历史 Provider。
final futuresTradesProvider = FutureProvider<FuturesTradePage>((ref) {
  return ref.watch(investmentRepositoryProvider).fetchFuturesTrades();
});

/// 合约资金费率与盈亏流水 Provider。
final futuresIncomesProvider = FutureProvider<FuturesIncomePage>((ref) {
  return ref.watch(investmentRepositoryProvider).fetchFuturesIncomes();
});

/// 顶部摘要卡是否展开「标的涨跌 vs 汇率损益」拆解。
final showPnlSplitProvider = StateProvider<bool>((ref) => false);

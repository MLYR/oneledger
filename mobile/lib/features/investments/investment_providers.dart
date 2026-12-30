import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers/core_providers.dart';
import '../accounts/account_providers.dart';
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

/// 投资页统一刷新进行态（防止顶部按钮与下拉刷新并发重入）。
final investmentRefreshingProvider = StateProvider<bool>((ref) => false);

/// 静默失效持仓与合约快照（后端读接口走 SWR 秒开缓存，Riverpod 刷新期间保留旧值零闪屏）。
void invalidateInvestmentSnapshots(WidgetRef ref) {
  ref.invalidate(positionsProvider);
  ref.invalidate(futuresOverviewProvider);
}

/// 按交易所同步与行情强刷结果生成简短中文提示文案（纯函数便于单测）。
String formatInvestmentsRefreshFeedback({
  required int syncedCount,
  required bool quotesFromCache,
  String? exchangeError,
  String? quoteError,
}) {
  if (exchangeError == null && quoteError == null && !quotesFromCache) {
    return syncedCount > 0
        ? '行情与币安资产已刷新（已同步 $syncedCount 个交易所）'
        : '行情已刷新';
  }
  if (exchangeError != null && quoteError == null && !quotesFromCache) {
    return '行情已刷新，币安同步失败：$exchangeError';
  }
  if (exchangeError == null &&
      syncedCount > 0 &&
      (quoteError != null || quotesFromCache)) {
    return quoteError != null
        ? '币安资产已同步，行情刷新失败：$quoteError'
        : '币安资产已同步，行情刷新受限（当前展示离线缓存）';
  }
  if (quotesFromCache) {
    return '网络异常，刷新失败，当前展示离线缓存';
  }
  return quoteError != null ? '刷新失败：$quoteError' : '刷新失败，请稍后重试';
}

/// 统一刷新入口：先同步交易所（币安）资产，再强刷股票/基金/加密最新行情并失效全部关联视图。
Future<String?> refreshInvestmentsAll(WidgetRef ref) async {
  if (ref.read(investmentRefreshingProvider)) return null;
  ref.read(investmentRefreshingProvider.notifier).state = true;
  final repo = ref.read(investmentRepositoryProvider);
  var syncedCount = 0;
  var quotesFromCache = false;
  String? exchangeError;
  String? quoteError;

  try {
    try {
      syncedCount = await repo.syncAllExchanges();
    } on ApiException catch (err) {
      exchangeError = err.message;
    } catch (_) {
      exchangeError = '网络异常';
    }

    try {
      final resp =
          await repo.fetchPositions(includeClosed: true, forceRefresh: true);
      quotesFromCache = resp.fromCache;
    } on ApiException catch (err) {
      quoteError = err.message;
    } catch (_) {
      quoteError = '网络异常';
    }

    ref.invalidate(positionsProvider);
    ref.invalidate(futuresOverviewProvider);
    ref.invalidate(futuresTradesProvider);
    ref.invalidate(futuresIncomesProvider);
    ref.invalidate(accountsSummaryProvider);

    return formatInvestmentsRefreshFeedback(
      syncedCount: syncedCount,
      quotesFromCache: quotesFromCache,
      exchangeError: exchangeError,
      quoteError: quoteError,
    );
  } finally {
    ref.read(investmentRefreshingProvider.notifier).state = false;
  }
}

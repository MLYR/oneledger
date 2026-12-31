import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../accounts/account_providers.dart';
import '../investments/investment_providers.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_providers.dart';
import '../shared/date_range_state.dart';
import '../shell/shell_state.dart';
import 'overview_models.dart';
import 'overview_repository.dart';

/// 总览仓库 Provider。
final overviewRepositoryProvider = Provider<OverviewRepository>((ref) {
  return OverviewRepository(
    dio: ref.watch(apiDioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});

/// 三个统计子页各自独立的日期范围（默认本月）。
final assetRangeProvider = StateProvider<DateRangeFilter>(
  (ref) => DateRangeFilter.forCurrentMonth(),
);
final investRangeProvider = StateProvider<DateRangeFilter>(
  (ref) => DateRangeFilter.forCurrentMonth(),
);
final expenseRangeProvider = StateProvider<DateRangeFilter>(
  (ref) => DateRangeFilter.forCurrentMonth(),
);

/// 视图切换与筛选状态。
final assetViewModeProvider = StateProvider<int>((ref) => 0); // 0 日历 / 1 曲线
final assetMetricFilterProvider = StateProvider<int>((ref) => 0); // 0 全部 / 1 净资产 / 2 投资 / 3 现金
final investViewModeProvider = StateProvider<int>((ref) => 0); // 0 日历 / 1 曲线
final investMarketFilterProvider = StateProvider<int>((ref) => 0); // 0 全部 / 1 A股 / 2 美股 / 3 QDII / 4 虚拟币
final expenseViewModeProvider = StateProvider<int>((ref) => 0); // 0 日历 / 1 曲线
final expenseCurveModeProvider = StateProvider<int>((ref) => 0); // 0 对比 / 1 支出 / 2 收入 / 3 结余
final expenseDrillCategoryProvider = StateProvider<String?>((ref) => null);

/// 各子页当前选中的日期。
final selectedAssetDateProvider = StateProvider<DateTime?>(
  (ref) => DateRangeFilter.dateOnly(DateTime.now()),
);
final selectedInvestDateProvider = StateProvider<DateTime?>(
  (ref) => DateRangeFilter.dateOnly(DateTime.now()),
);
final selectedExpenseDateProvider = StateProvider<DateTime?>((ref) => null);

/// 收支统计区间全部流水 Provider（自动翻页拼齐最多 5 页 × 200 笔 = 1,000 笔）。
final expenseTransactionsProvider =
    FutureProvider<LedgerTransactionPage>((ref) async {
  ref.watch(expenseRangeProvider.select((r) => r.queryKey));
  final range = ref.read(expenseRangeProvider);
  final repo = ref.watch(ledgerRepositoryProvider);
  final first = await repo.fetchTransactions(
    start: range.isAll ? null : range.start,
    end: range.isAll ? null : range.end,
    page: 1,
    pageSize: 200,
  );
  if (first.total <= first.items.length) return first;

  final merged = List<LedgerTransaction>.from(first.items);
  var pageNum = 2;
  while (merged.length < first.total && pageNum <= 5) {
    final next = await repo.fetchTransactions(
      start: range.isAll ? null : range.start,
      end: range.isAll ? null : range.end,
      page: pageNum,
      pageSize: 200,
    );
    if (next.items.isEmpty) break;
    merged.addAll(next.items);
    pageNum++;
  }
  return LedgerTransactionPage(
    items: merged,
    total: first.total,
    page: 1,
    pageSize: merged.length,
    baseCurrency: first.baseCurrency,
    filteredExpenseBase: first.filteredExpenseBase,
    filteredIncomeBase: first.filteredIncomeBase,
    filteredNetBase: first.filteredNetBase,
    availableTags: first.availableTags,
  );
});

/// 是否正在执行手动强刷行情（用于 Hero 右上按钮旋转指示）。
final overviewRefreshingProvider = StateProvider<bool>((ref) => false);

/// 首页总览 Notifier：Drift 缓存首帧秒开，后台静默刷新，支持强制刷新。
class OverviewTodayNotifier extends AsyncNotifier<DashboardTodayData> {
  @override
  Future<DashboardTodayData> build() async {
    final repo = ref.watch(overviewRepositoryProvider);
    var alive = true;
    ref.onDispose(() => alive = false);

    // SWR 策略：有 Drift 缓存先秒开首帧再后台静默刷新，isAlive 防止组件销毁后写状态。
    final cached = await repo.readCachedToday();
    if (cached != null) {
      unawaited(_revalidate(repo, () => alive));
      return cached;
    }
    return repo.fetchToday(forceRefresh: false);
  }

  Future<void> _revalidate(
    OverviewRepository repo,
    bool Function() isAlive,
  ) async {
    try {
      final fresh = await repo.fetchToday(forceRefresh: false);
      if (isAlive()) state = AsyncData(fresh);
    } catch (_) {
      // 保留本地缓存展示，弱网不覆盖错误页
    }
  }

  Future<void> refresh({bool forceRefresh = false}) async {
    final repo = ref.read(overviewRepositoryProvider);
    final prev = state.valueOrNull;
    try {
      final fresh = await repo.fetchToday(forceRefresh: forceRefresh);
      state = AsyncData(fresh);
    } catch (e, st) {
      // 弱网失败时保留既有 prev 数据，避免用整页错误态覆盖可读缓存。
      if (prev != null) {
        state = AsyncData(prev);
      } else {
        state = AsyncError(e, st);
      }
    }
  }
}

final overviewTodayProvider =
    AsyncNotifierProvider<OverviewTodayNotifier, DashboardTodayData>(
  OverviewTodayNotifier.new,
);

/// 通用区间统计缓存优先 Notifier，仅按 queryKey 重建以避免「全部」模式切月触发请求。
abstract class _RangeStatsNotifier<T> extends AsyncNotifier<T> {
  DateRangeFilter watchRangeByQueryKey();
  DateRangeFilter readRange();
  Future<T?> readCache(OverviewRepository repo, DateRangeFilter range);
  Future<T> fetchRemote(OverviewRepository repo, DateRangeFilter range);

  @override
  Future<T> build() async {
    final repo = ref.watch(overviewRepositoryProvider);
    final range = watchRangeByQueryKey();
    var alive = true;
    ref.onDispose(() => alive = false);

    final cached = await readCache(repo, range);
    if (cached != null) {
      unawaited(() async {
        try {
          final fresh = await fetchRemote(repo, range);
          if (alive) state = AsyncData(fresh);
        } catch (_) {
          // 保留缓存兜底
        }
      }());
      return cached;
    }
    return fetchRemote(repo, range);
  }

  Future<void> refresh() async {
    final repo = ref.read(overviewRepositoryProvider);
    final range = readRange();
    final prev = state.valueOrNull;
    try {
      final fresh = await fetchRemote(repo, range);
      state = AsyncData(fresh);
    } catch (e, st) {
      // 弱网失败时保留既有 prev 数据，避免用整页错误态覆盖可读缓存。
      if (prev != null) {
        state = AsyncData(prev);
      } else {
        state = AsyncError(e, st);
      }
    }
  }
}

class AssetTrendsNotifier extends _RangeStatsNotifier<DashboardTrendsData> {
  @override
  DateRangeFilter watchRangeByQueryKey() {
    ref.watch(assetRangeProvider.select((r) => r.queryKey));
    return ref.read(assetRangeProvider);
  }

  @override
  DateRangeFilter readRange() => ref.read(assetRangeProvider);

  @override
  Future<DashboardTrendsData?> readCache(
    OverviewRepository repo,
    DateRangeFilter range,
  ) =>
      repo.readCachedTrends(range);

  @override
  Future<DashboardTrendsData> fetchRemote(
    OverviewRepository repo,
    DateRangeFilter range,
  ) =>
      repo.fetchTrends(range);
}

class InvestStatsNotifier extends _RangeStatsNotifier<DashboardTrendsData> {
  @override
  DateRangeFilter watchRangeByQueryKey() {
    ref.watch(investRangeProvider.select((r) => r.queryKey));
    return ref.read(investRangeProvider);
  }

  @override
  DateRangeFilter readRange() => ref.read(investRangeProvider);

  @override
  Future<DashboardTrendsData?> readCache(
    OverviewRepository repo,
    DateRangeFilter range,
  ) =>
      repo.readCachedInvestStats(range);

  @override
  Future<DashboardTrendsData> fetchRemote(
    OverviewRepository repo,
    DateRangeFilter range,
  ) =>
      repo.fetchInvestmentStats(range);
}

class ExpenseStatsNotifier extends _RangeStatsNotifier<DashboardExpensesData> {
  @override
  DateRangeFilter watchRangeByQueryKey() {
    ref.watch(expenseRangeProvider.select((r) => r.queryKey));
    return ref.read(expenseRangeProvider);
  }

  @override
  DateRangeFilter readRange() => ref.read(expenseRangeProvider);

  @override
  Future<DashboardExpensesData?> readCache(
    OverviewRepository repo,
    DateRangeFilter range,
  ) =>
      repo.readCachedExpenses(range);

  @override
  Future<DashboardExpensesData> fetchRemote(
    OverviewRepository repo,
    DateRangeFilter range,
  ) =>
      repo.fetchExpenses(range);
}

final assetTrendsProvider =
    AsyncNotifierProvider<AssetTrendsNotifier, DashboardTrendsData>(
  AssetTrendsNotifier.new,
);

final investStatsProvider =
    AsyncNotifierProvider<InvestStatsNotifier, DashboardTrendsData>(
  InvestStatsNotifier.new,
);

final expenseStatsProvider =
    AsyncNotifierProvider<ExpenseStatsNotifier, DashboardExpensesData>(
  ExpenseStatsNotifier.new,
);

/// 并发刷新总览与统计子页数据；[activeOnly] 为真时仅刷新首页与当前激活统计子页。
Future<void> refreshOverviewAll(
  WidgetRef ref, {
  bool forceRefresh = false,
  bool activeOnly = false,
  bool includeCatalog = true,
}) async {
  ref.read(overviewRefreshingProvider.notifier).state = true;
  try {
    final subTab = activeOnly ? ref.read(overviewSubTabProvider) : -1;
    await Future.wait<void>([
      ref
          .read(overviewTodayProvider.notifier)
          .refresh(forceRefresh: forceRefresh),
      if (!activeOnly || subTab == 1)
        ref.read(assetTrendsProvider.notifier).refresh(),
      if (!activeOnly || subTab == 2)
        ref.read(investStatsProvider.notifier).refresh(),
      if (!activeOnly || subTab == 3)
        ref.read(expenseStatsProvider.notifier).refresh(),
    ]);
    // 异步返回后页面可能已销毁，先守卫 mounted 避免误用失效的 ref。
    if (!ref.context.mounted) return;
    if (!activeOnly || subTab == 3) {
      ref.invalidate(expenseTransactionsProvider);
    }
    if (includeCatalog) {
      ref.invalidate(categoriesTreeProvider);
      ref.invalidate(accountsListProvider);
    }
    if (forceRefresh) {
      ref.invalidate(accountsSummaryProvider);
      invalidateInvestmentSnapshots(ref);
    }
  } finally {
    if (ref.context.mounted) {
      ref.read(overviewRefreshingProvider.notifier).state = false;
    }
  }
}

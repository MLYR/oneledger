import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../shared/date_range_state.dart';
import '../shell/shell_state.dart';
import 'ledger_models.dart';
import 'ledger_repository.dart';

export 'ledger_repository_ops.dart';

/// 消费账本仓库 Provider。
final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  return LedgerRepository(
    dio: ref.watch(apiDioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});

/// 账本日期范围状态（默认本月）。
final ledgerRangeProvider = StateProvider<DateRangeFilter>(
  (ref) => DateRangeFilter.forCurrentMonth(),
);

/// 流水类型筛选：`null` 全部 / `expense` / `income` / `transfer`。
final ledgerTxTypeFilterProvider = StateProvider<String?>((ref) => null);

/// 已折叠的周块 Key 集合（默认全部展开）。
final ledgerCollapsedWeeksProvider =
    StateProvider<Set<String>>((ref) => const <String>{});

/// 可选外部刷新钩子（由壳层在 Wave 3 注入，避免与总览/账户模块循环依赖）。
final ledgerExternalMutationHookProvider =
    StateProvider<VoidCallback?>((ref) => null);

/// 活跃账户列表。
final accountsListProvider = FutureProvider<List<AccountOption>>((ref) {
  return ref.watch(ledgerRepositoryProvider).fetchAccounts();
});

/// 全量两级分类树。
final categoriesTreeProvider = FutureProvider<List<CategoryNode>>((ref) {
  return ref.watch(ledgerRepositoryProvider).fetchCategories();
});

/// 消费账本流水列表（联动日期范围、类型与全局分类筛选）。
final ledgerTransactionsProvider =
    FutureProvider<LedgerTransactionPage>((ref) {
  final range = ref.watch(ledgerRangeProvider);
  final txType = ref.watch(ledgerTxTypeFilterProvider);
  final catFilter = ref.watch(ledgerCategoryFilterProvider);
  return ref.watch(ledgerRepositoryProvider).fetchTransactions(
        start: range.isAll ? null : range.start,
        end: range.isAll ? null : range.end,
        txType: txType,
        categoryId: catFilter?.id,
        pageSize: 200,
      );
});

/// 指定月份（`yyyy-MM`）的月度预算列表。
final ledgerBudgetsProvider =
    FutureProvider.family<List<BudgetItem>, String>((ref, yearMonth) {
  return ref.watch(ledgerRepositoryProvider).fetchBudgets(yearMonth);
});

/// 周期账单规则列表。
final ledgerRecurringProvider = FutureProvider<List<RecurringRuleItem>>((ref) {
  return ref.watch(ledgerRepositoryProvider).fetchRecurringRules();
});

/// 记账、编辑、删除、预算/周期或 CSV 导入变更后统一失效账本缓存与待发数。
void invalidateAfterLedgerMutation(WidgetRef ref) {
  ref.invalidate(accountsListProvider);
  ref.invalidate(categoriesTreeProvider);
  ref.invalidate(ledgerTransactionsProvider);
  ref.invalidate(ledgerBudgetsProvider);
  ref.invalidate(ledgerRecurringProvider);
  ref.invalidate(pendingOutboxCountProvider);
  ref.read(ledgerExternalMutationHookProvider)?.call();
}

/// 供 Notifier / Service（持有 [Ref]）使用的统一账本变更失效入口。
void invalidateAfterLedgerMutationRef(Ref ref) {
  ref.invalidate(accountsListProvider);
  ref.invalidate(categoriesTreeProvider);
  ref.invalidate(ledgerTransactionsProvider);
  ref.invalidate(ledgerBudgetsProvider);
  ref.invalidate(ledgerRecurringProvider);
  ref.invalidate(pendingOutboxCountProvider);
  ref.read(ledgerExternalMutationHookProvider)?.call();
}

/// 静默保鲜分类树与活跃账户列表（Riverpod 保留旧值渲染，零闪屏）。
void refreshCatalogProviders(WidgetRef ref) {
  ref.invalidate(categoriesTreeProvider);
  ref.invalidate(accountsListProvider);
}

/// 刷新账本目录（分类/账户）与账单相关缓存；[wait] 为真时用于下拉刷新等待远端完成。
Future<void> refreshLedgerCatalogAndBook(
  WidgetRef ref, {
  bool wait = false,
}) async {
  ref.invalidate(categoriesTreeProvider);
  ref.invalidate(accountsListProvider);
  ref.invalidate(ledgerTransactionsProvider);
  ref.invalidate(ledgerBudgetsProvider);
  ref.invalidate(ledgerRecurringProvider);
  if (!wait) return;
  await Future.wait<void>([
    ref
        .read(categoriesTreeProvider.future)
        .then<void>((_) {}, onError: (Object _) {}),
    ref
        .read(accountsListProvider.future)
        .then<void>((_) {}, onError: (Object _) {}),
    ref
        .read(ledgerTransactionsProvider.future)
        .then<void>((_) {}, onError: (Object _) {}),
  ]);
}

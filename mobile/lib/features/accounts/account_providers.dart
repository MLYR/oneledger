import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/core_providers.dart';
import '../shared/date_range_state.dart';
import 'account_models.dart';
import 'account_repository.dart';

/// 账户仓库 Provider。
final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return AccountRepository(
    ref.watch(apiDioProvider),
    ref.watch(appDatabaseProvider),
  );
});

/// 是否展示已归档账户开关。
final showArchivedAccountsProvider = StateProvider<bool>((ref) => false);

/// 账户分组筛选：`'all' | 'cash' | 'investment' | 'liability'`。
final accountGroupFilterProvider = StateProvider<String>((ref) => 'all');

/// 多账户资产摘要 Provider（自动响应归档开关）。
final accountsSummaryProvider =
    FutureProvider<AccountsSummaryResponse>((ref) async {
  final includeArchived = ref.watch(showArchivedAccountsProvider);
  return ref
      .watch(accountRepositoryProvider)
      .fetchSummary(includeArchived: includeArchived);
});

/// 账户详情页当前日期范围筛选（默认本月）。
final accountDetailRangeProvider = StateProvider<DateRangeFilter>(
  (ref) => DateRangeFilter.forCurrentMonth(),
);

/// 账户详情页视图模式：0 日历统计 / 1 曲线统计。
final accountDetailViewModeProvider = StateProvider<int>((ref) => 0);

/// 账户详情区间流水查询参数。
typedef AccountTxQuery = ({String accountId, DateTime start, DateTime end});

/// 账户详情每日历史 Provider（直连后端 `/accounts/{id}/daily-history`）。
final accountDailyHistoryProvider =
    FutureProvider.family<AccountDailyHistoryData, AccountTxQuery>(
        (ref, query) {
  return ref.watch(accountRepositoryProvider).fetchAccountDailyHistory(
        accountId: query.accountId,
        start: query.start,
        end: query.end,
      );
});

/// 账户详情区间流水 Provider。
final accountDetailTxProvider =
    FutureProvider.family<AccountTxPage, AccountTxQuery>((ref, query) {
  return ref.watch(accountRepositoryProvider).fetchAccountTransactions(
        accountId: query.accountId,
        start: query.start,
        end: query.end,
      );
});

/// 账户余额校准记录 Provider（倒序）。
final accountCalibrationsProvider =
    FutureProvider.family<List<AccountCalibrationItem>, String>(
        (ref, accountId) {
  return ref.watch(accountRepositoryProvider).fetchCalibrations(accountId);
});

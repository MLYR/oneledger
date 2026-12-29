import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../../ui/theme/theme_controller.dart';
import '../../ledger/ledger_models.dart';
import '../../ledger/ledger_providers.dart';
import '../../ledger/widgets/transaction_detail_sheet.dart';
import '../../shared/cross_month_calendar.dart';
import '../../shared/date_range_state.dart';
import '../../shared/line_curve_chart.dart';
import '../../shared/optical_state_widgets.dart';
import '../../shared/stats_date_range_bar.dart';
import '../../shell/shell_state.dart';
import '../overview_models.dart';
import '../overview_providers.dart';
import '../widgets/expense_grouped_tx_section.dart';
import '../widgets/overview_cards.dart';
import '../widgets/overview_expense_sections.dart';
import 'overview_expense_helpers.dart';

/// 总览 · 收支统计子页（纯曲线 + 跨月日历 + 分类环形图二级下钻 + 大额 Top 5）。
class OverviewExpenseView extends ConsumerWidget {
  const OverviewExpenseView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(expenseRangeProvider);
    final viewMode = ref.watch(expenseViewModeProvider);
    final curveMode = ref.watch(expenseCurveModeProvider);
    final drillCategory = ref.watch(expenseDrillCategoryProvider);
    final selectedDate = ref.watch(selectedExpenseDateProvider);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final asyncData = ref.watch(expenseStatsProvider);
    final data = asyncData.valueOrNull;
    final isRefreshing = asyncData.isLoading || asyncData.isRefreshing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsDateRangeBar(
          filter: range,
          onChanged: (next) {
            ref.read(expenseRangeProvider.notifier).state = next;
            ref.read(expenseDrillCategoryProvider.notifier).state = null;
            ref.read(selectedExpenseDateProvider.notifier).state = null;
          },
        ),
        const SizedBox(height: 12),
        OpticalFadeThrough(
          contentKey: ValueKey(
            data != null
                ? 'expense_ready'
                : (asyncData.hasError ? 'expense_error' : 'expense_loading'),
          ),
          child: data == null && asyncData.isLoading
              ? const OverviewStateBox.loading(message: '正在加载收支统计...')
              : data == null && asyncData.hasError
                  ? OverviewStateBox.error(
                      message: formatFriendlyError(asyncData.error!),
                      onRetry: () =>
                          ref.read(expenseStatsProvider.notifier).refresh(),
                    )
                  : data != null
                      ? _ExpenseBody(
                          data: data,
                          range: range,
                          viewMode: viewMode,
                          curveMode: curveMode,
                          drillCategory: drillCategory,
                          selectedDate: selectedDate,
                          privacyMode: privacy,
                          isRefreshing: isRefreshing,
                        )
                      : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _ExpenseBody extends ConsumerWidget {
  const _ExpenseBody({
    required this.data,
    required this.range,
    required this.viewMode,
    required this.curveMode,
    required this.drillCategory,
    required this.selectedDate,
    required this.privacyMode,
    required this.isRefreshing,
  });

  final DashboardExpensesData data;
  final DateRangeFilter range;
  final int viewMode;
  final int curveMode;
  final String? drillCategory;
  final DateTime? selectedDate;
  final bool privacyMode;
  final bool isRefreshing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final daily = data.dailySeries;
    final txAsync = ref.watch(expenseTransactionsProvider);
    final accounts =
        ref.watch(accountsListProvider).valueOrNull ?? const <AccountOption>[];
    final categories =
        ref.watch(categoriesTreeProvider).valueOrNull ?? const <CategoryNode>[];
    final accountNames = <String, String>{
      for (final a in accounts) a.id: a.name,
    };
    final byYmd = <String, DailyExpensePoint>{
      for (final p in daily) DateRangeFilter.formatYmd(p.date): p,
    };
    final activePoint = selectedDate != null
        ? byYmd[DateRangeFilter.formatYmd(selectedDate!)]
        : null;
    final allTxs = txAsync.valueOrNull?.items ?? const <LedgerTransaction>[];
    final dayTxs = selectedDate == null
        ? const <LedgerTransaction>[]
        : allTxs
            .where(
              (tx) =>
                  DateRangeFilter.dateOnly(tx.occurredAt.toLocal()) ==
                  DateRangeFilter.dateOnly(selectedDate!),
            )
            .toList(growable: false);
    final shownCategories = selectedDate == null
        ? data.byCategory
        : aggregateDayExpenseCategories(dayTxs, categories);
    final unit = resolveExpenseGroupingUnit(range);
    final spanDays = data.spanDays > 0 ? data.spanDays : daily.length;

    Future<void> openTxDetail(LedgerTransaction tx) async {
      final changed = await TransactionDetailSheet.show(context, transaction: tx);
      if (changed == true) {
        await refreshOverviewAll(ref);
      }
    }

    Future<void> openTopItem(RecentTxItem item) async {
      final resolvedAccId = item.accountId ??
          accounts.where((a) => a.name == item.accountName).firstOrNull?.id ??
          '';
      await openTxDetail(
        LedgerTransaction(
          id: item.id,
          txType: item.txType,
          accountId: resolvedAccId,
          toAccountId: item.toAccountId,
          categoryId: item.categoryId,
          amount: item.amount.abs(),
          currency: item.currency,
          occurredAt: item.occurredAt.toLocal(),
          note: item.note,
          source: item.source,
          createdAt: item.occurredAt.toLocal(),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverviewKpiGrid(
          items: [
            OverviewKpiItem(
              label: '总支出',
              value: MoneyUtils.formatCurrency(
                data.totalExpense,
                currency: data.baseCurrency,
                fractionDigits: 0,
                privacyMode: privacyMode,
              ),
              rollingAmount: data.totalExpense,
              rollingCurrency: data.baseCurrency,
              privacyMode: privacyMode,
              subtitle: '共 ${data.txCount} 笔',
            ),
            OverviewKpiItem(
              label: '总收入',
              value: MoneyUtils.formatCurrency(
                data.totalIncome,
                currency: data.baseCurrency,
                fractionDigits: 0,
                privacyMode: privacyMode,
              ),
              rollingAmount: data.totalIncome,
              rollingCurrency: data.baseCurrency,
              privacyMode: privacyMode,
              valueColor: theme.finance.income,
            ),
            OverviewKpiItem(
              label: '净结余',
              value: MoneyUtils.formatCurrency(
                data.netCashflow,
                currency: data.baseCurrency,
                fractionDigits: 0,
                showPlus: true,
                privacyMode: privacyMode,
              ),
              rollingAmount: data.netCashflow,
              rollingCurrency: data.baseCurrency,
              rollingShowPlus: true,
              privacyMode: privacyMode,
              valueColor: data.netCashflow >= Decimal.zero
                  ? theme.finance.income
                  : theme.text,
            ),
            OverviewKpiItem(
              label: '日均支出',
              value: MoneyUtils.formatCurrency(
                data.avgDailyExpense,
                currency: data.baseCurrency,
                fractionDigits: 0,
                privacyMode: privacyMode,
              ),
              rollingAmount: data.avgDailyExpense,
              rollingCurrency: data.baseCurrency,
              privacyMode: privacyMode,
              subtitle: spanDays > 0 ? '共 $spanDays 天' : null,
            ),
          ],
        ),
        const SizedBox(height: 10),
        OpticalFadeThrough(
          contentKey: ValueKey('expense_view_$viewMode'),
          child: viewMode == 0
              ? OpticalSurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  child: CrossMonthCalendar(
                    year: range.calendarYear,
                    month: range.calendarMonth,
                    selectedDate: selectedDate,
                    maxMonth: DateTime.now(),
                    privacyMode: privacyMode,
                    isLoading: isRefreshing,
                    cells: buildExpenseCalendarCells(daily),
                    onShiftMonth: (delta) {
                      final next = range.shiftMonth(delta);
                      ref.read(expenseRangeProvider.notifier).state = next;
                      if (!next.isAll) {
                        ref.read(expenseDrillCategoryProvider.notifier).state =
                            null;
                        ref.read(selectedExpenseDateProvider.notifier).state =
                            null;
                      }
                    },
                    onSelectDate: (date, isOtherMonth) {
                      final cur = selectedDate != null
                          ? DateRangeFilter.dateOnly(selectedDate!)
                          : null;
                      final tapped = DateRangeFilter.dateOnly(date);
                      ref.read(expenseDrillCategoryProvider.notifier).state =
                          null;
                      ref.read(selectedExpenseDateProvider.notifier).state =
                          cur == tapped ? null : tapped;
                      if (isOtherMonth) {
                        ref.read(expenseRangeProvider.notifier).state =
                            range.isAll
                                ? range.copyWith(
                                    calendarYear: date.year,
                                    calendarMonth: date.month,
                                  )
                                : DateRangeFilter.forMonth(
                                    date.year,
                                    date.month,
                                  );
                      }
                    },
                  ),
                )
              : OpticalSurfaceCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final entry in const [
                              (0, '收支对比'),
                              (1, '仅看支出'),
                              (2, '仅看收入'),
                              (3, '日结余'),
                            ]) ...[
                              if (entry.$1 > 0) const SizedBox(width: 6),
                              OverviewPillChip(
                                label: entry.$2,
                                selected: curveMode == entry.$1,
                                onTap: () => ref
                                    .read(expenseCurveModeProvider.notifier)
                                    .state = entry.$1,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      OpticalLineCurveChart(
                        height: 196,
                        privacyMode: privacyMode,
                        labels: daily
                            .map((p) => DateRangeFilter.formatMd(p.date))
                            .toList(growable: false),
                        series: buildExpenseCurveSeries(theme, daily, curveMode),
                        refLine: curveMode == 3
                            ? CurveRefLine(value: Decimal.zero, label: '0')
                            : null,
                        selectedIndex: selectedDate != null
                            ? findExpenseDayIndex(
                                daily,
                                DateRangeFilter.formatYmd(selectedDate!),
                              )
                            : null,
                        onSelectIndex: (idx) {
                          if (idx >= 0 && idx < daily.length) {
                            ref.read(expenseDrillCategoryProvider.notifier).state =
                                null;
                            ref
                                .read(selectedExpenseDateProvider.notifier)
                                .state = daily[idx].date;
                          }
                        },
                      ),
                    ],
                  ),
                ),
        ),
        if (selectedDate != null) ...[
          const SizedBox(height: 10),
          ExpenseSelectedDayCard(
            date: selectedDate!,
            point: activePoint,
            baseCurrency: data.baseCurrency,
            privacyMode: privacyMode,
            onClearSelectedDay: () {
              ref.read(expenseDrillCategoryProvider.notifier).state = null;
              ref.read(selectedExpenseDateProvider.notifier).state = null;
            },
            onBackfillDay: () {
              ref.read(openQuickEntryCallbackProvider)?.call(
                    QuickEntryPrefill(
                      txType: 'expense',
                      occurredAt: DateTime(
                        selectedDate!.year,
                        selectedDate!.month,
                        selectedDate!.day,
                        12,
                        0,
                      ),
                    ),
                  );
            },
          ),
        ],
        const SizedBox(height: 10),
        ExpenseCategoryDrillCard(
          categories: shownCategories,
          drillCategoryName: drillCategory,
          privacyMode: privacyMode,
        ),
        if (selectedDate == null) ...[
          const SizedBox(height: 10),
          ExpenseTopExpensesCard(
            items: data.topExpenses,
            privacyMode: privacyMode,
            onTapItem: openTopItem,
          ),
        ],
        const SizedBox(height: 10),
        ExpenseGroupedTxSection(
          txAsync: txAsync,
          unit: unit,
          baseCurrency: data.baseCurrency,
          accountNames: accountNames,
          categories: categories,
          privacyMode: privacyMode,
          filterDate: selectedDate,
          range: range,
          onRetry: () => ref.invalidate(expenseTransactionsProvider),
          onTapTransaction: openTxDetail,
        ),
      ],
    );
  }
}

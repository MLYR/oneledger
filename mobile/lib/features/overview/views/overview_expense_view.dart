import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../../ui/theme/theme_controller.dart';
import '../../shared/cross_month_calendar.dart';
import '../../shared/date_range_state.dart';
import '../../shared/line_curve_chart.dart';
import '../../shared/optical_state_widgets.dart';
import '../../shared/stats_date_range_bar.dart';
import '../../shell/shell_state.dart';
import '../overview_models.dart';
import '../overview_providers.dart';
import '../widgets/overview_cards.dart';
import '../widgets/overview_expense_sections.dart';
import 'overview_invest_helpers.dart';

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
            if (selectedDate == null ||
                selectedDate.isBefore(next.start) ||
                selectedDate.isAfter(next.end)) {
              ref.read(selectedExpenseDateProvider.notifier).state = next.end;
            }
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
    final byYmd = <String, DailyExpensePoint>{
      for (final p in daily) DateRangeFilter.formatYmd(p.date): p,
    };
    final activeDate =
        selectedDate ?? (daily.isNotEmpty ? daily.last.date : range.end);
    final activeYmd = DateRangeFilter.formatYmd(activeDate);
    final activePoint = byYmd[activeYmd];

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
              label: '储蓄率',
              value: data.savingRatePct != null
                  ? MoneyUtils.formatPercent(
                      data.savingRatePct!,
                      fractionDigits: 1,
                      showPlus: false,
                    )
                  : '—',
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
                    selectedDate: activeDate,
                    maxMonth: DateTime.now(),
                    privacyMode: privacyMode,
                    isLoading: isRefreshing,
                    cells: _buildCalendarCells(daily),
                    onShiftMonth: (delta) {
                      final next = range.shiftMonth(delta);
                      ref.read(expenseRangeProvider.notifier).state = next;
                      if (!next.isAll) {
                        ref.read(expenseDrillCategoryProvider.notifier).state =
                            null;
                        ref.read(selectedExpenseDateProvider.notifier).state =
                            next.end;
                      }
                    },
                    onSelectDate: (date, isOtherMonth) {
                      ref.read(selectedExpenseDateProvider.notifier).state =
                          date;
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
                        if (!range.isAll) {
                          ref
                              .read(expenseDrillCategoryProvider.notifier)
                              .state = null;
                        }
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
                        series: _buildSeries(theme, daily),
                        refLine: curveMode == 3
                            ? CurveRefLine(value: Decimal.zero, label: '0')
                            : null,
                        selectedIndex: _selectedIndex(daily, activeYmd),
                        onSelectIndex: (idx) {
                          if (idx >= 0 && idx < daily.length) {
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
        const SizedBox(height: 10),
        ExpenseSelectedDayCard(
          date: activeDate,
          point: activePoint,
          baseCurrency: data.baseCurrency,
          privacyMode: privacyMode,
          onBackfillDay: () {
            ref.read(openQuickEntryCallbackProvider)?.call(
                  QuickEntryPrefill(
                    txType: 'expense',
                    occurredAt: DateTime(
                      activeDate.year,
                      activeDate.month,
                      activeDate.day,
                      12,
                      0,
                    ),
                  ),
                );
          },
        ),
        const SizedBox(height: 10),
        ExpenseCategoryDrillCard(
          categories: data.byCategory,
          drillCategoryName: drillCategory,
          privacyMode: privacyMode,
        ),
        const SizedBox(height: 10),
        ExpenseTopExpensesCard(
          items: data.topExpenses,
          privacyMode: privacyMode,
        ),
      ],
    );
  }

  Map<String, CalendarCellData> _buildCalendarCells(
    List<DailyExpensePoint> daily,
  ) {
    var maxAbsNet = Decimal.zero;
    for (final p in daily) {
      final abs = p.netAmount.abs();
      if (abs > maxAbsNet) maxAbsNet = abs;
    }
    final map = <String, CalendarCellData>{};
    for (final p in daily) {
      final hasExp = p.amount > Decimal.zero;
      final hasInc = p.incomeAmount > Decimal.zero;
      final net = p.netAmount;
      // 统一按净收支正负映射涨跌语义色（CN 红正绿负 / Global 绿正红负）。
      final tone = (hasExp || hasInc)
          ? (net > Decimal.zero
              ? CalendarValueTone.up
              : (net < Decimal.zero
                  ? CalendarValueTone.down
                  : CalendarValueTone.neutral))
          : CalendarValueTone.none;
      final primary = hasExp
          ? overviewCompactAmount(-p.amount)
          : (hasInc
              ? overviewCompactAmount(p.incomeAmount, showPlus: true)
              : null);
      final secondary = hasExp && hasInc
          ? overviewCompactAmount(p.incomeAmount, showPlus: true)
          : null;
      map[DateRangeFilter.formatYmd(p.date)] = CalendarCellData(
        date: p.date,
        primaryText: primary,
        secondaryText: secondary,
        valueTone: tone,
        backgroundIntensity:
            tone == CalendarValueTone.up || tone == CalendarValueTone.down
                ? computeHeatIntensity(net, maxAbsNet)
                : 0,
      );
    }
    return map;
  }

  List<CurveSeries> _buildSeries(
    OpticalThemeData theme,
    List<DailyExpensePoint> daily,
  ) {
    final exp = CurveSeries(
      label: '支出',
      color: theme.primary,
      values: daily.map((p) => p.amount).toList(growable: false),
    );
    final inc = CurveSeries(
      label: '收入',
      color: theme.finance.income,
      values: daily.map((p) => p.incomeAmount).toList(growable: false),
    );
    final net = CurveSeries(
      label: '日结余',
      color: theme.accent,
      values: daily.map((p) => p.netAmount).toList(growable: false),
    );
    return switch (curveMode) {
      1 => [exp],
      2 => [inc],
      3 => [net],
      _ => [exp, inc],
    };
  }

  int? _selectedIndex(List<DailyExpensePoint> daily, String ymd) {
    for (var i = 0; i < daily.length; i++) {
      if (DateRangeFilter.formatYmd(daily[i].date) == ymd) return i;
    }
    return null;
  }
}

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
import '../overview_providers.dart';
import '../overview_trend_models.dart';
import '../widgets/overview_asset_snapshot.dart';
import '../widgets/overview_cards.dart';
import 'overview_invest_helpers.dart';

/// 总览 · 资产总览子页（日历/曲线 + 4-KPI + 当日快照联动）。
class OverviewAssetView extends ConsumerWidget {
  const OverviewAssetView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(assetRangeProvider);
    final viewMode = ref.watch(assetViewModeProvider);
    final metricFilter = ref.watch(assetMetricFilterProvider);
    final selectedDate = ref.watch(selectedAssetDateProvider);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final asyncData = ref.watch(assetTrendsProvider);
    final data = asyncData.valueOrNull;
    final isRefreshing = asyncData.isLoading || asyncData.isRefreshing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsDateRangeBar(
          filter: range,
          onChanged: (next) {
            ref.read(assetRangeProvider.notifier).state = next;
            if (selectedDate == null ||
                selectedDate.isBefore(next.start) ||
                selectedDate.isAfter(next.end)) {
              ref.read(selectedAssetDateProvider.notifier).state = next.end;
            }
          },
        ),
        const SizedBox(height: 12),
        OpticalFadeThrough(
          contentKey: ValueKey(
            data != null
                ? 'asset_ready'
                : (asyncData.hasError ? 'asset_error' : 'asset_loading'),
          ),
          child: data == null && asyncData.isLoading
              ? const OverviewStateBox.loading(message: '正在加载资产走势...')
              : data == null && asyncData.hasError
                  ? OverviewStateBox.error(
                      message: formatFriendlyError(asyncData.error!),
                      onRetry: () =>
                          ref.read(assetTrendsProvider.notifier).refresh(),
                    )
                  : data != null
                      // 保持内容与日历组件始终挂载，切月期间不退回骨架屏杜绝闪烁。
                      ? _AssetBody(
                          data: data,
                          range: range,
                          viewMode: viewMode,
                          metricFilter: metricFilter,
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

class _AssetBody extends ConsumerWidget {
  const _AssetBody({
    required this.data,
    required this.range,
    required this.viewMode,
    required this.metricFilter,
    required this.selectedDate,
    required this.privacyMode,
    required this.isRefreshing,
  });

  final DashboardTrendsData data;
  final DateRangeFilter range;
  final int viewMode;
  final int metricFilter;
  final DateTime? selectedDate;
  final bool privacyMode;
  final bool isRefreshing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final points = data.points;
    final fullPoints =
        points.where((p) => p.hasFullNetWorth).toList(growable: false);
    final basePoints = fullPoints.isNotEmpty ? fullPoints : points;
    final endNw = basePoints.isNotEmpty ? basePoints.last.netWorth : Decimal.zero;
    final startNw =
        basePoints.isNotEmpty ? basePoints.first.netWorth : Decimal.zero;
    final periodDelta = endNw - startNw;
    var maxNw = startNw;
    var minNw = startNw;
    for (final p in basePoints) {
      if (p.netWorth > maxNw) maxNw = p.netWorth;
      if (p.netWorth < minNw) minNw = p.netWorth;
    }

    final byYmd = <String, TrendPointData>{
      for (final p in points) DateRangeFilter.formatYmd(p.date): p,
    };
    final activeDate =
        selectedDate ?? (points.isNotEmpty ? points.last.date : range.end);
    final activeYmd = DateRangeFilter.formatYmd(activeDate);
    final activePoint =
        byYmd[activeYmd] ?? (points.isNotEmpty ? points.last : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverviewKpiGrid(
          items: [
            OverviewKpiItem(
              label: '期末净资产',
              value: MoneyUtils.formatCurrency(
                endNw,
                currency: data.baseCurrency,
                fractionDigits: 0,
                privacyMode: privacyMode,
              ),
              rollingAmount: endNw,
              rollingCurrency: data.baseCurrency,
              privacyMode: privacyMode,
            ),
            OverviewKpiItem(
              label: '区间净增',
              value: MoneyUtils.formatCurrency(
                periodDelta,
                currency: data.baseCurrency,
                fractionDigits: 0,
                showPlus: true,
                privacyMode: privacyMode,
              ),
              rollingAmount: periodDelta,
              rollingCurrency: data.baseCurrency,
              rollingShowPlus: true,
              privacyMode: privacyMode,
              valueColor: overviewPnlColor(theme, periodDelta),
            ),
            OverviewKpiItem(
              label: '区间最高',
              value: MoneyUtils.formatCurrency(
                maxNw,
                currency: data.baseCurrency,
                fractionDigits: 0,
                privacyMode: privacyMode,
              ),
            ),
            OverviewKpiItem(
              label: '区间最低',
              value: MoneyUtils.formatCurrency(
                minNw,
                currency: data.baseCurrency,
                fractionDigits: 0,
                privacyMode: privacyMode,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OpticalFadeThrough(
          contentKey: ValueKey('asset_view_$viewMode'),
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
                    cells: _buildCalendarCells(points),
                    onShiftMonth: (delta) {
                      final next = range.shiftMonth(delta);
                      ref.read(assetRangeProvider.notifier).state = next;
                      if (!next.isAll) {
                        ref.read(selectedAssetDateProvider.notifier).state =
                            next.end;
                      }
                    },
                    onSelectDate: (date, isOtherMonth) {
                      ref.read(selectedAssetDateProvider.notifier).state = date;
                      if (isOtherMonth) {
                        ref.read(assetRangeProvider.notifier).state = range.isAll
                            ? range.copyWith(
                                calendarYear: date.year,
                                calendarMonth: date.month,
                              )
                            : DateRangeFilter.forMonth(date.year, date.month);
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
                              (0, '全部对比'),
                              (1, '净资产'),
                              (2, '投资'),
                              (3, '现金'),
                            ]) ...[
                              if (entry.$1 > 0) const SizedBox(width: 6),
                              OverviewPillChip(
                                label: entry.$2,
                                selected: metricFilter == entry.$1,
                                onTap: () => ref
                                    .read(assetMetricFilterProvider.notifier)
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
                        labels: points
                            .map((p) => DateRangeFilter.formatMd(p.date))
                            .toList(growable: false),
                        series: _buildSeries(theme, points),
                        selectedIndex: _selectedIndex(points, activeYmd),
                        onSelectIndex: (idx) {
                          if (idx >= 0 && idx < points.length) {
                            ref.read(selectedAssetDateProvider.notifier).state =
                                points[idx].date;
                          }
                        },
                      ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 10),
        if (activePoint != null)
          AssetSnapshotDetailCard(
            point: activePoint,
            baseCurrency: data.baseCurrency,
            privacyMode: privacyMode,
            onOpenInvest: () {
              ref.read(investRangeProvider.notifier).state = range;
              ref.read(selectedInvestDateProvider.notifier).state =
                  activePoint.date;
              navigateInShell(ref, branchIndex: 0, overviewSubTab: 2);
            },
            onOpenExpense: () {
              ref.read(expenseRangeProvider.notifier).state = range;
              ref.read(selectedExpenseDateProvider.notifier).state =
                  activePoint.date;
              navigateInShell(ref, branchIndex: 0, overviewSubTab: 3);
            },
          )
        else
          const OverviewStateBox.empty(message: '当前区间暂无资产快照记录'),
      ],
    );
  }

  Map<String, CalendarCellData> _buildCalendarCells(
    List<TrendPointData> points,
  ) {
    var maxAbs = Decimal.zero;
    for (final p in points) {
      final abs = (p.netWorthDelta ?? p.dailyPnl).abs();
      if (abs > maxAbs) maxAbs = abs;
    }
    final map = <String, CalendarCellData>{};
    for (final p in points) {
      final delta = p.netWorthDelta ?? p.dailyPnl;
      final tone = delta > Decimal.zero
          ? CalendarValueTone.up
          : (delta < Decimal.zero
              ? CalendarValueTone.down
              : CalendarValueTone.neutral);
      map[DateRangeFilter.formatYmd(p.date)] = CalendarCellData(
        date: p.date,
        primaryText: overviewCompactAmount(p.netWorth),
        secondaryText: overviewCompactAmount(delta, showPlus: true),
        valueTone: tone,
        backgroundIntensity: computeHeatIntensity(delta, maxAbs),
        badge: p.hasEstimated ? '估' : null,
      );
    }
    return map;
  }

  List<CurveSeries> _buildSeries(
    OpticalThemeData theme,
    List<TrendPointData> points,
  ) {
    final nw = CurveSeries(
      label: '净资产',
      color: theme.primary,
      values: points.map((p) => p.netWorth).toList(growable: false),
    );
    final inv = CurveSeries(
      label: '投资市值',
      color: theme.accent,
      values: points.map((p) => p.investTotal).toList(growable: false),
    );
    final cash = CurveSeries(
      label: '可用现金',
      color: theme.finance.income,
      values: points.map((p) => p.cashTotal).toList(growable: false),
    );
    return switch (metricFilter) {
      1 => [nw],
      2 => [inv],
      3 => [cash],
      _ => [nw, inv, cash],
    };
  }

  int? _selectedIndex(List<TrendPointData> points, String ymd) {
    for (var i = 0; i < points.length; i++) {
      if (DateRangeFilter.formatYmd(points[i].date) == ymd) return i;
    }
    return null;
  }
}

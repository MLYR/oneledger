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
import '../overview_providers.dart';
import '../overview_trend_models.dart';
import '../widgets/overview_cards.dart';
import '../widgets/overview_invest_sections.dart';
import 'overview_invest_helpers.dart';

/// 总览 · 投资统计子页（纯曲线 + 收益日历 + 持仓盈亏排行）。
class OverviewInvestView extends ConsumerWidget {
  const OverviewInvestView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(investRangeProvider);
    final viewMode = ref.watch(investViewModeProvider);
    final marketFilter = ref.watch(investMarketFilterProvider);
    final selectedDate = ref.watch(selectedInvestDateProvider);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final asyncData = ref.watch(investStatsProvider);
    final data = asyncData.valueOrNull;
    final isRefreshing = asyncData.isLoading || asyncData.isRefreshing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsDateRangeBar(
          filter: range,
          onChanged: (next) {
            ref.read(investRangeProvider.notifier).state = next;
            if (selectedDate == null ||
                selectedDate.isBefore(next.start) ||
                selectedDate.isAfter(next.end)) {
              ref.read(selectedInvestDateProvider.notifier).state = next.end;
            }
          },
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < investMarketLabels.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                OverviewPillChip(
                  label: investMarketLabels[i],
                  selected: marketFilter == i,
                  onTap: () =>
                      ref.read(investMarketFilterProvider.notifier).state = i,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        OpticalFadeThrough(
          contentKey: ValueKey(
            data != null
                ? 'invest_ready'
                : (asyncData.hasError ? 'invest_error' : 'invest_loading'),
          ),
          child: data == null && asyncData.isLoading
              ? const OverviewStateBox.loading(message: '正在加载投资统计...')
              : data == null && asyncData.hasError
                  ? OverviewStateBox.error(
                      message: formatFriendlyError(asyncData.error!),
                      onRetry: () =>
                          ref.read(investStatsProvider.notifier).refresh(),
                    )
                  : data != null
                      ? _InvestBody(
                          data: data,
                          range: range,
                          viewMode: viewMode,
                          marketFilter: marketFilter,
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

class _InvestBody extends ConsumerWidget {
  const _InvestBody({
    required this.data,
    required this.range,
    required this.viewMode,
    required this.marketFilter,
    required this.selectedDate,
    required this.privacyMode,
    required this.isRefreshing,
  });

  final DashboardTrendsData data;
  final DateRangeFilter range;
  final int viewMode;
  final int marketFilter;
  final DateTime? selectedDate;
  final bool privacyMode;
  final bool isRefreshing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final metrics = computeFilteredMetrics(data, marketFilter);
    final points = data.points;
    final byYmd = <String, TrendPointData>{
      for (final p in points) DateRangeFilter.formatYmd(p.date): p,
    };
    final activeDate =
        selectedDate ?? (points.isNotEmpty ? points.last.date : range.end);
    final activeYmd = DateRangeFilter.formatYmd(activeDate);
    final activePoint =
        byYmd[activeYmd] ?? (points.isNotEmpty ? points.last : null);
    final posIdBySym = <String, String>{
      for (final h in data.holdingAttribution)
        if (h.positionId != null && h.positionId!.isNotEmpty)
          h.symbol.toUpperCase(): h.positionId!,
    };
    final ranked = data.holdingAttribution
        .where(
          (h) =>
              matchesInvestMarket(h.assetClass, marketFilter) &&
              (h.cumulativePnl != Decimal.zero ||
                  h.winDays > 0 ||
                  h.lossDays > 0),
        )
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverviewKpiGrid(
          items: [
            OverviewKpiItem(
              label: '区间收益',
              value: MoneyUtils.formatCurrency(
                metrics.cumulativePnl,
                currency: data.baseCurrency,
                fractionDigits: 0,
                showPlus: true,
                privacyMode: privacyMode,
              ),
              rollingAmount: metrics.cumulativePnl,
              rollingCurrency: data.baseCurrency,
              rollingShowPlus: true,
              privacyMode: privacyMode,
              valueColor: overviewPnlColor(theme, metrics.cumulativePnl),
            ),
            OverviewKpiItem(
              label: '盈利日占比',
              value: metrics.winRatePct != null
                  ? MoneyUtils.formatPercent(
                      metrics.winRatePct!,
                      fractionDigits: 1,
                      showPlus: false,
                    )
                  : '—',
              subtitle: '${metrics.winDays}/${metrics.tradingDays} 日',
            ),
            OverviewKpiItem(
              label: '赚亏比',
              value: metrics.profitLossRatio != null
                  ? '${MoneyUtils.roundHalfUp(metrics.profitLossRatio!, 2)}'
                  : '—',
            ),
            OverviewKpiItem(
              label: '最大回撤',
              value: metrics.maxDrawdownPct != null
                  ? MoneyUtils.formatPercent(
                      metrics.maxDrawdownPct!,
                      fractionDigits: 2,
                      showPlus: false,
                    )
                  : '—',
            ),
          ],
        ),
        const SizedBox(height: 10),
        OpticalFadeThrough(
          contentKey: ValueKey('invest_view_$viewMode'),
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
                      ref.read(investRangeProvider.notifier).state = next;
                      if (!next.isAll) {
                        ref.read(selectedInvestDateProvider.notifier).state =
                            next.end;
                      }
                    },
                    onSelectDate: (date, isOtherMonth) {
                      ref.read(selectedInvestDateProvider.notifier).state =
                          date;
                      if (isOtherMonth) {
                        ref.read(investRangeProvider.notifier).state =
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
                  child: OpticalLineCurveChart(
                    height: 196,
                    privacyMode: privacyMode,
                    labels: points
                        .map((p) => DateRangeFilter.formatMd(p.date))
                        .toList(growable: false),
                    series: [
                      CurveSeries(
                        label: '累计收益（${investMarketLabels[marketFilter]}）',
                        color: overviewPnlColor(theme, metrics.cumulativePnl),
                        values: buildCumulativeSeries(points, marketFilter),
                      ),
                    ],
                    refLine: CurveRefLine(value: Decimal.zero, label: '0'),
                    selectedIndex: _selectedIndex(points, activeYmd),
                    onSelectIndex: (idx) {
                      if (idx >= 0 && idx < points.length) {
                        ref.read(selectedInvestDateProvider.notifier).state =
                            points[idx].date;
                      }
                    },
                  ),
                ),
        ),
        const SizedBox(height: 10),
        if (activePoint != null)
          InvestDailyPnlDetailCard(
            point: activePoint,
            marketFilter: marketFilter,
            baseCurrency: data.baseCurrency,
            privacyMode: privacyMode,
            posIdBySym: posIdBySym,
          ),
        const SizedBox(height: 10),
        InvestHoldingRankingCard(
          items: ranked,
          baseCurrency: data.baseCurrency,
          privacyMode: privacyMode,
          rangeLabel: range.rangeLabel,
        ),
      ],
    );
  }

  Map<String, CalendarCellData> _buildCalendarCells(
    List<TrendPointData> points,
  ) {
    var maxAbs = Decimal.zero;
    for (final p in points) {
      final abs = filteredPointPnl(p, marketFilter).abs();
      if (abs > maxAbs) maxAbs = abs;
    }
    final map = <String, CalendarCellData>{};
    for (final p in points) {
      final pnl = filteredPointPnl(p, marketFilter);
      final isWeekend = p.date.weekday >= DateTime.saturday;
      final isNonTrading = p.settlementStatus == 'non_trading';
      final badge = isWeekend && p.cryptoPnl != Decimal.zero
          ? '币'
          : isNonTrading
              ? '休'
              : p.settlementStatus == 'pending_qdii'
                  ? '待'
                  : (p.hasEstimated || p.settlementStatus == 'intraday'
                      ? '估'
                      : null);
      final tone = pnl > Decimal.zero
          ? CalendarValueTone.up
          : (pnl < Decimal.zero
              ? CalendarValueTone.down
              : CalendarValueTone.neutral);
      map[DateRangeFilter.formatYmd(p.date)] = CalendarCellData(
        date: p.date,
        primaryText: isNonTrading && pnl == Decimal.zero
            ? '休市'
            : overviewCompactAmount(pnl, showPlus: true),
        valueTone: isNonTrading && pnl == Decimal.zero
            ? CalendarValueTone.none
            : tone,
        backgroundIntensity: computeHeatIntensity(pnl, maxAbs),
        isNonTrading: isNonTrading,
        badge: badge,
      );
    }
    return map;
  }

  int? _selectedIndex(List<TrendPointData> points, String ymd) {
    for (var i = 0; i < points.length; i++) {
      if (DateRangeFilter.formatYmd(points[i].date) == ymd) return i;
    }
    return null;
  }
}

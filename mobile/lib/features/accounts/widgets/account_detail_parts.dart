import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/cross_month_calendar.dart';
import '../../shared/date_range_state.dart';
import '../../shared/line_curve_chart.dart';
import '../../shared/optical_state_widgets.dart';
import '../account_models.dart';

/// 账户详情页 3 格区间统计（流入 / 流出 / 净变动）。
class AccountIntervalStats extends StatelessWidget {
  const AccountIntervalStats({
    super.key,
    required this.inflow,
    required this.outflow,
    required this.currency,
    required this.privacyMode,
  });

  final Decimal inflow;
  final Decimal outflow;
  final String currency;
  final bool privacyMode;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    final net = inflow - outflow;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        color: theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.45 : 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _Well(
                label: '流入',
                value: MoneyUtils.formatCurrency(
                  inflow,
                  currency: currency,
                  showPlus: true,
                  privacyMode: privacyMode,
                ),
                color: theme.finance.income,
                dimInk: dimInk,
              ),
            ),
            VerticalDivider(width: 1, thickness: 0.7, color: theme.divider),
            Expanded(
              child: _Well(
                label: '流出',
                value: outflow > Decimal.zero
                    ? '−${MoneyUtils.formatCurrency(outflow, currency: currency, privacyMode: privacyMode)}'
                    : MoneyUtils.formatCurrency(
                        Decimal.zero,
                        currency: currency,
                        privacyMode: privacyMode,
                      ),
                color: theme.text,
                dimInk: dimInk,
              ),
            ),
            VerticalDivider(width: 1, thickness: 0.7, color: theme.divider),
            Expanded(
              child: _Well(
                label: '净变动',
                value: MoneyUtils.formatCurrency(
                  net,
                  currency: currency,
                  showPlus: true,
                  privacyMode: privacyMode,
                ),
                color: net > Decimal.zero
                    ? theme.finance.income
                    : (net < Decimal.zero ? theme.text : dimInk),
                dimInk: dimInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Well extends StatelessWidget {
  const _Well({
    required this.label,
    required this.value,
    required this.color,
    required this.dimInk,
  });

  final String label;
  final String value;
  final Color color;
  final Color dimInk;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: TextStyle(fontSize: 10.5, color: dimInk)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.monoStyle(fontSize: 12.5, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// 账户详情跨月日历与余额曲线卡片。
class AccountStatsCard extends StatelessWidget {
  const AccountStatsCard({
    super.key,
    required this.viewMode,
    required this.range,
    required this.series,
    required this.selectedDate,
    required this.isInvestment,
    required this.currency,
    required this.baseCurrency,
    required this.privacyMode,
    this.isLoading = false,
    required this.onSelectDate,
    required this.onShiftMonth,
  });

  final int viewMode;
  final DateRangeFilter range;
  final List<AccountDailyPoint> series;
  final DateTime? selectedDate;
  final bool isInvestment;
  final String currency;
  final String baseCurrency;
  final bool privacyMode;
  final bool isLoading;
  final void Function(DateTime date, bool isOtherMonth) onSelectDate;
  final ValueChanged<int> onShiftMonth;

  Map<String, CalendarCellData> _buildCells() {
    final map = <String, CalendarCellData>{};
    for (final p in series) {
      final key = DateRangeFilter.formatYmd(p.date);
      final delta = isInvestment ? p.totalAssetDeltaBase : p.netChange;
      final absDelta = delta.abs();
      final intensity = absDelta == Decimal.zero
          ? 0
          : (absDelta >= Decimal.fromInt(2000)
              ? 3
              : (absDelta >= Decimal.fromInt(300) ? 2 : 1));
      final formattedDelta = delta == Decimal.zero
          ? null
          : (delta > Decimal.zero
              ? '+${OpticalLineCurveChart.defaultFormatValue(delta)}'
              : OpticalLineCurveChart.defaultFormatValue(delta));
      // 所有账户日历统一跟随设置中的涨跌语义色（CN 正红负绿 / Global 正绿负红）。
      map[key] = CalendarCellData(
        date: p.date,
        primaryText: formattedDelta,
        secondaryText: p.txCount > 0 ? '${p.txCount}笔' : null,
        valueTone: delta > Decimal.zero
            ? CalendarValueTone.up
            : (delta < Decimal.zero
                ? CalendarValueTone.down
                : CalendarValueTone.none),
        backgroundIntensity: intensity,
      );
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    if (isLoading && series.isEmpty) {
      return const OpticalSkeletonView(
        preset: OpticalSkeletonPreset.inlineCard,
        caption: '正在加载每日统计...',
      );
    }
    if (viewMode == 0) {
      return OpticalSurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: CrossMonthCalendar(
          year: range.calendarYear,
          month: range.calendarMonth,
          cells: _buildCells(),
          selectedDate: selectedDate,
          maxMonth: DateTime.now(),
          privacyMode: privacyMode,
          isLoading: isLoading,
          onSelectDate: onSelectDate,
          onShiftMonth: onShiftMonth,
        ),
      );
    }

    final labels = series
        .map((p) => DateRangeFilter.formatMd(p.date))
        .toList(growable: false);
    final curveSeries = isInvestment
        ? [
            CurveSeries(
              label: '总资产 ($baseCurrency)',
              color: theme.primary,
              values: series.map((p) => p.totalAssetBase).toList(growable: false),
            ),
            CurveSeries(
              label: '持仓市值 ($baseCurrency)',
              color: theme.accent,
              values: series
                  .map((p) => p.investMarketValueBase)
                  .toList(growable: false),
            ),
          ]
        : [
            CurveSeries(
              label: '日终余额 ($currency)',
              color: theme.primary,
              values:
                  series.map((p) => p.closingBalance).toList(growable: false),
            ),
          ];

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(12),
      child: OpticalLineCurveChart(
        labels: labels,
        series: curveSeries,
        privacyMode: privacyMode,
      ),
    );
  }
}

/// 账户详情页单条流水行。
class AccountTxRow extends StatelessWidget {
  const AccountTxRow({
    super.key,
    required this.tx,
    required this.privacyMode,
    this.onTap,
  });

  final AccountTxSummary tx;
  final bool privacyMode;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final typeLabel = switch (tx.txType) {
      'income' => '收入',
      'expense' => '支出',
      'transfer' => tx.signedDelta >= Decimal.zero ? '转入' : '转出',
      _ => tx.txType,
    };
    final amountColor = tx.signedDelta > Decimal.zero
        ? theme.finance.income
        : theme.text;
    final icon = switch (tx.txType) {
      'income' => LucideIcons.arrowDownLeft,
      'expense' => LucideIcons.arrowUpRight,
      _ => LucideIcons.arrowLeftRight,
    };

    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: amountColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 15, color: amountColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (tx.note != null && tx.note!.trim().isNotEmpty)
                      ? tx.note!.trim()
                      : typeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$typeLabel · ${formatLocalDateTimeShort(tx.occurredAt)}',
                  style: theme.monoStyle(fontSize: 10.5, color: theme.textDim),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            MoneyUtils.formatCurrency(
              tx.signedDelta,
              currency: tx.currency,
              showPlus: true,
              privacyMode: privacyMode,
            ),
            style: theme.monoStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: amountColor,
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 2),
            Icon(LucideIcons.chevronRight, size: 14, color: theme.textDim),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: row,
      ),
    );
  }
}

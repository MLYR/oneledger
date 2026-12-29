import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/cross_month_calendar.dart';
import '../../shared/line_curve_chart.dart';
import '../position_detail_models.dart';

/// 持仓详情顶部操作栏（买入 / 卖出 / 分红 / 迁移账户 / QDII估值设置）。
class PositionActionBar extends StatelessWidget {
  const PositionActionBar({
    super.key,
    required this.isQdii,
    this.isClosed = false,
    required this.onBuy,
    required this.onSell,
    required this.onDividend,
    required this.onMoveAccount,
    required this.onConfigureQdii,
  });

  final bool isQdii;
  final bool isClosed;
  final VoidCallback onBuy;
  final VoidCallback onSell;
  final VoidCallback onDividend;
  final VoidCallback onMoveAccount;
  final VoidCallback onConfigureQdii;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          OpticalButton(
            label: isClosed ? '再次买入' : '买入',
            icon: LucideIcons.plus,
            variant: OpticalButtonVariant.tonal,
            size: OpticalButtonSize.xs,
            pill: true,
            onPressed: onBuy,
          ),
          if (!isClosed) ...[
            const SizedBox(width: 6),
            OpticalButton(
              label: '卖出',
              icon: LucideIcons.minus,
              variant: OpticalButtonVariant.secondary,
              size: OpticalButtonSize.xs,
              pill: true,
              onPressed: onSell,
            ),
          ],
          const SizedBox(width: 6),
          OpticalButton(
            label: '分红',
            icon: LucideIcons.coins,
            variant: OpticalButtonVariant.secondary,
            size: OpticalButtonSize.xs,
            pill: true,
            onPressed: onDividend,
          ),
          const SizedBox(width: 6),
          OpticalButton(
            label: '迁移账户',
            icon: LucideIcons.arrowLeftRight,
            variant: OpticalButtonVariant.secondary,
            size: OpticalButtonSize.xs,
            pill: true,
            onPressed: onMoveAccount,
          ),
          if (isQdii) ...[
            const SizedBox(width: 6),
            OpticalButton(
              label: 'QDII估值设置',
              icon: LucideIcons.slidersHorizontal,
              variant: OpticalButtonVariant.secondary,
              size: OpticalButtonSize.xs,
              pill: true,
              onPressed: onConfigureQdii,
            ),
          ],
        ],
      ),
    );
  }
}

/// 单标的收益跨月日历卡片（附最佳/最差单日摘要）。
class PositionCalendarCard extends StatelessWidget {
  const PositionCalendarCard({
    super.key,
    required this.year,
    required this.month,
    required this.detail,
    required this.selectedDate,
    required this.privacyMode,
    required this.onSelectDate,
    required this.onShiftMonth,
  });

  final int year;
  final int month;
  final PositionDetailData detail;
  final DateTime? selectedDate;
  final bool privacyMode;
  final void Function(DateTime date, bool isOtherMonth) onSelectDate;
  final ValueChanged<int> onShiftMonth;

  Map<String, CalendarCellData> _buildCells() {
    final map = <String, CalendarCellData>{};
    for (final d in detail.dailyPnlSeries) {
      final parsed = DateTime.tryParse(d.date);
      if (parsed == null) continue;
      final isNonTrading = d.settlementStatus == 'non_trading';
      final isPending = d.settlementStatus == 'pending_qdii';
      final abs = d.dailyPnl.abs();
      final intensity = abs == Decimal.zero
          ? 0
          : (abs >= Decimal.fromInt(1000)
              ? 3
              : (abs >= Decimal.fromInt(200) ? 2 : 1));
      map[d.date] = CalendarCellData(
        date: parsed,
        primaryText: isPending
            ? '待'
            : OpticalLineCurveChart.defaultFormatValue(d.dailyPnl),
        secondaryText: d.changePct != null
            ? MoneyUtils.formatPercent(d.changePct!, fractionDigits: 1)
            : null,
        valueTone: d.dailyPnl > Decimal.zero
            ? CalendarValueTone.up
            : (d.dailyPnl < Decimal.zero
                ? CalendarValueTone.down
                : CalendarValueTone.none),
        backgroundIntensity: intensity,
        isNonTrading: isNonTrading,
      );
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final m = detail.metrics;
    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '单标的收益日历',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: theme.text,
            ),
          ),
          if (m.bestDayPnl != null || m.worstDayPnl != null) ...[
            const SizedBox(height: 3),
            Text(
              '最佳 ${MoneyUtils.formatAmount(m.bestDayPnl ?? Decimal.zero, showPlus: true, privacyMode: privacyMode)} · 最差 ${MoneyUtils.formatAmount(m.worstDayPnl ?? Decimal.zero, showPlus: true, privacyMode: privacyMode)}',
              style: theme.monoStyle(fontSize: 10.5, color: dimInk),
            ),
          ],
          const SizedBox(height: 8),
          CrossMonthCalendar(
            year: year,
            month: month,
            cells: _buildCells(),
            selectedDate: selectedDate,
            privacyMode: privacyMode,
            onSelectDate: onSelectDate,
            onShiftMonth: onShiftMonth,
          ),
        ],
      ),
    );
  }
}

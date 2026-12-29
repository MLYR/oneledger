// 收支统计页日历热力与曲线序列构建辅助函数（纯 Decimal）。
import 'package:decimal/decimal.dart';

import '../../../ui/theme/optical_theme.dart';
import '../../shared/cross_month_calendar.dart';
import '../../shared/date_range_state.dart';
import '../../shared/line_curve_chart.dart';
import '../overview_models.dart';
import '../widgets/overview_cards.dart';
import 'overview_invest_helpers.dart';

/// 根据每日收支点位构建跨月日历单元格着色映射。
Map<String, CalendarCellData> buildExpenseCalendarCells(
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

/// 根据当前曲线筛选模式构造收支对比/单指标曲线序列。
List<CurveSeries> buildExpenseCurveSeries(
  OpticalThemeData theme,
  List<DailyExpensePoint> daily,
  int curveMode,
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

/// 查找指定 `yyyy-MM-dd` 在日序列中的索引位置。
int? findExpenseDayIndex(List<DailyExpensePoint> daily, String ymd) {
  for (var i = 0; i < daily.length; i++) {
    if (DateRangeFilter.formatYmd(daily[i].date) == ymd) return i;
  }
  return null;
}

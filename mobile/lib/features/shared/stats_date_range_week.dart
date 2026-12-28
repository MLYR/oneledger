// 统计时间范围抽屉「按周」选择视图：月历网格整行高亮自然周（周一~周日）。
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import 'cross_month_calendar.dart';
import 'date_range_state.dart';
import 'stats_date_range_periods.dart';

/// 按周选择视图：月历网格中整行高亮一个自然周（周一~周日），点击任意周行即选整周。
class StatsWeekGridTab extends StatefulWidget {
  const StatsWeekGridTab({
    super.key,
    required this.current,
    required this.firstDate,
    required this.lastDate,
    required this.onPick,
  });

  final DateRangeFilter current;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateRangeFilter> onPick;

  @override
  State<StatsWeekGridTab> createState() => _StatsWeekGridTabState();
}

class _StatsWeekGridTabState extends State<StatsWeekGridTab> {
  static const _weekHeaders = <String>['一', '二', '三', '四', '五', '六', '日'];
  late int _viewYear;
  late int _viewMonth;
  int _slideDir = 1;

  @override
  void initState() {
    super.initState();
    _viewYear = widget.current.calendarYear;
    _viewMonth = widget.current.calendarMonth;
  }

  bool _canShift(int delta) {
    final target = DateTime(_viewYear, _viewMonth + delta, 1);
    final minMonth = DateTime(widget.firstDate.year, widget.firstDate.month, 1);
    final maxMonth = DateTime(widget.lastDate.year, widget.lastDate.month, 1);
    return !target.isBefore(minMonth) && !target.isAfter(maxMonth);
  }

  void _shift(int delta) {
    if (!_canShift(delta)) return;
    HapticFeedback.selectionClick();
    final target = DateTime(_viewYear, _viewMonth + delta, 1);
    setState(() {
      _slideDir = delta >= 0 ? 1 : -1;
      _viewYear = target.year;
      _viewMonth = target.month;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk =
        OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    final dates = CrossMonthCalendar.buildGridDates(_viewYear, _viewMonth);
    final weekCount = dates.length ~/ 7;
    final selectedMonday = widget.current.preset == DateRangePreset.week
        ? DateRangeFilter.weekStartMonday(widget.current.start)
        : null;
    final allowSpatial = OpticalMotion.spatialAllowed(context);
    final monthKey = ValueKey('week_$_viewYear-$_viewMonth');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        StatsPeriodStepHeader(
          label: '$_viewYear年$_viewMonth月',
          canPrev: _canShift(-1),
          canNext: _canShift(1),
          onPrev: () => _shift(-1),
          onNext: () => _shift(1),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < _weekHeaders.length; i++)
              Expanded(
                child: Text(
                  _weekHeaders[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: i >= 5 ? theme.primaryOnSurface : dimInk,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v < -200) _shift(1);
            if (v > 200) _shift(-1);
          },
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: OpticalMotion.resolveAxisIn(context),
              reverseDuration: OpticalMotion.resolveAxisOut(context),
              switchInCurve: OpticalMotion.enterCurve,
              switchOutCurve: OpticalMotion.exitCurve,
              transitionBuilder: (child, anim) {
                if (!allowSpatial) {
                  return FadeTransition(opacity: anim, child: child);
                }
                final incoming = child.key == monthKey;
                final offset = incoming
                    ? Offset(0.18 * _slideDir, 0)
                    : Offset(-0.18 * _slideDir, 0);
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: offset, end: Offset.zero)
                        .animate(anim),
                    child: child,
                  ),
                );
              },
              child: Column(
                key: monthKey,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var r = 0; r < weekCount; r++) ...[
                    if (r > 0) const SizedBox(height: 4),
                    _buildWeekRow(
                      theme,
                      dimInk,
                      dates.sublist(r * 7, r * 7 + 7),
                      selectedMonday,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWeekRow(
    OpticalThemeData theme,
    Color dimInk,
    List<DateTime> rowDates,
    DateTime? selectedMonday,
  ) {
    final monday = rowDates.first;
    final sunday = rowDates.last;
    final disabled =
        monday.isAfter(widget.lastDate) || sunday.isBefore(widget.firstDate);
    final isSelected = selectedMonday != null && selectedMonday == monday;

    return Semantics(
      button: true,
      selected: isSelected,
      label:
          '${DateRangeFilter.formatDotYmd(monday)} 至 ${DateRangeFilter.formatDotYmd(sunday)}',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('week_row_${DateRangeFilter.formatYmd(monday)}'),
          borderRadius: BorderRadius.circular(12),
          onTap: disabled
              ? null
              : () => widget.onPick(
                    DateRangeFilter.forWeek(monday, today: widget.lastDate),
                  ),
          child: Container(
            height: 40,
            decoration: BoxDecoration(
              color: isSelected ? theme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: isSelected
                  ? null
                  : Border.all(
                      color: theme.divider.withValues(alpha: 0.25),
                      width: 0.6,
                    ),
            ),
            child: Row(
              children: [
                for (final d in rowDates)
                  Expanded(
                    child: Center(
                      child: Text(
                        '${d.day}',
                        style: theme.monoStyle(
                          fontSize: 13.5,
                          fontWeight: isSelected || d.month == _viewMonth
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: isSelected
                              ? theme.onPrimary
                              : disabled
                                  ? dimInk.withValues(alpha: 0.30)
                                  : d.month == _viewMonth
                                      ? theme.text
                                      : dimInk.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/surfaces/optical_surface_card.dart';
import '../../ui/theme/optical_theme.dart';
import 'date_range_state.dart';

part 'cross_month_calendar_tile.dart';

/// 日历单元格语义色调。
enum CalendarValueTone { up, down, income, neutral, none }

/// 跨月完整周日历单元格展示数据。
@immutable
class CalendarCellData {
  const CalendarCellData({
    required this.date,
    this.primaryText,
    this.secondaryText,
    this.valueTone = CalendarValueTone.none,
    this.backgroundIntensity = 0,
    this.isNonTrading = false,
    this.badge,
  });

  final DateTime date;
  final String? primaryText;
  final String? secondaryText;
  final CalendarValueTone valueTone;
  final int backgroundIntensity; // 0..3
  final bool isNonTrading;
  final String? badge;
}

/// 完整周（周一~周日）跨月日历：首尾补全邻月日期，点击跨月日期触发跳月回调。
class CrossMonthCalendar extends StatelessWidget {
  const CrossMonthCalendar({
    super.key,
    required this.year,
    required this.month,
    required this.cells,
    this.selectedDate,
    this.today,
    this.minMonth,
    this.maxMonth,
    this.privacyMode = false,
    this.onSelectDate,
    this.onShiftMonth,
  });

  final int year;
  final int month;
  final Map<String, CalendarCellData> cells;
  final DateTime? selectedDate;
  final DateTime? today;
  final DateTime? minMonth;
  final DateTime? maxMonth;
  final bool privacyMode;
  final void Function(DateTime date, bool isOtherMonth)? onSelectDate;
  final ValueChanged<int>? onShiftMonth;

  static const _weekHeaders = <String>['一', '二', '三', '四', '五', '六', '日'];

  /// 生成覆盖完整周（周一~周日）的日期网格，首尾补全上月尾与下月初。
  static List<DateTime> buildGridDates(int year, int month) {
    final firstDay = DateTime(year, month, 1);
    final leadBlanks = firstDay.weekday - DateTime.monday;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final totalCells = ((leadBlanks + daysInMonth + 6) ~/ 7) * 7;
    return List<DateTime>.generate(
      totalCells,
      (i) => DateTime(year, month, 1 - leadBlanks + i),
      growable: false,
    );
  }

  bool _canShift(int delta, DateTime? limit) {
    if (onShiftMonth == null) return false;
    if (limit == null) return true;
    final target = DateTime(year, month + delta, 1);
    final bound = DateTime(limit.year, limit.month, 1);
    return delta < 0 ? !target.isBefore(bound) : !target.isAfter(bound);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final refToday = DateRangeFilter.dateOnly(today ?? DateTime.now());
    final selected =
        selectedDate != null ? DateRangeFilter.dateOnly(selectedDate!) : null;
    final gridDates = buildGridDates(year, month);
    final weekCount = gridDates.length ~/ 7;
    final canPrev = _canShift(-1, minMonth);
    final canNext = _canShift(1, maxMonth);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _NavButton(
              icon: LucideIcons.chevronLeft,
              tooltip: '上个月',
              enabled: canPrev,
              onTap: () => onShiftMonth?.call(-1),
            ),
            Text(
              '$year年$month月',
              style: theme.monoStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            _NavButton(
              icon: LucideIcons.chevronRight,
              tooltip: '下个月',
              enabled: canNext,
              onTap: () => onShiftMonth?.call(1),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final label in _weekHeaders)
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: dimInk,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
        for (var row = 0; row < weekCount; row++) ...[
          if (row > 0) const SizedBox(height: 4),
          Row(
            children: [
              for (var col = 0; col < 7; col++) ...[
                if (col > 0) const SizedBox(width: 3.5),
                Expanded(
                  child: _buildDayTile(
                    theme: theme,
                    dimInk: dimInk,
                    date: gridDates[row * 7 + col],
                    refToday: refToday,
                    selected: selected,
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildDayTile({
    required OpticalThemeData theme,
    required Color dimInk,
    required DateTime date,
    required DateTime refToday,
    required DateTime? selected,
  }) {
    final isOtherMonth = date.year != year || date.month != month;
    final isFuture = date.isAfter(refToday);
    final isToday = date.year == refToday.year &&
        date.month == refToday.month &&
        date.day == refToday.day;
    final isSelected = selected != null &&
        date.year == selected.year &&
        date.month == selected.month &&
        date.day == selected.day;
    // 未来日期禁止点击，邻月有效日期回传 isOtherMonth=true 供外层自动切月。
    return _CalendarDayTile(
      date: date,
      isOtherMonth: isOtherMonth,
      isFuture: isFuture,
      isToday: isToday,
      isSelected: isSelected,
      data: cells[DateRangeFilter.formatYmd(date)],
      privacyMode: privacyMode,
      theme: theme,
      dimInk: dimInk,
      onTap: isFuture || onSelectDate == null
          ? null
          : () => onSelectDate!(date, isOtherMonth),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.35,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: enabled ? onTap : null,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.surfaceRaised.withValues(
                        alpha: theme.isDark ? 0.58 : 0.78,
                      ),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: theme.rimBorder, width: 0.8),
                    ),
                    child: Icon(icon, size: 17, color: theme.text),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

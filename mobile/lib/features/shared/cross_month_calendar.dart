import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/motion/motion_tokens.dart';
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

/// 完整周（周一~周日）跨月日历：首尾补全邻月日期，支持左右滑动平滑切换月份。
class CrossMonthCalendar extends StatefulWidget {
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
    this.isLoading = false,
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
  final bool isLoading;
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

  @override
  State<CrossMonthCalendar> createState() => _CrossMonthCalendarState();
}

class _CrossMonthCalendarState extends State<CrossMonthCalendar> {
  int _slideDir = 1;

  @override
  void didUpdateWidget(CrossMonthCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final prevOrd = oldWidget.year * 12 + oldWidget.month;
    final nextOrd = widget.year * 12 + widget.month;
    if (nextOrd != prevOrd) {
      _slideDir = nextOrd > prevOrd ? 1 : -1;
    }
  }

  bool _canShift(int delta, DateTime? limit) {
    if (widget.onShiftMonth == null) return false;
    if (limit == null) return true;
    final target = DateTime(widget.year, widget.month + delta, 1);
    final bound = DateTime(limit.year, limit.month, 1);
    return delta < 0 ? !target.isBefore(bound) : !target.isAfter(bound);
  }

  void _triggerShift(int delta) {
    final limit = delta < 0 ? widget.minMonth : widget.maxMonth;
    if (!_canShift(delta, limit)) return;
    HapticFeedback.selectionClick();
    setState(() => _slideDir = delta >= 0 ? 1 : -1);
    widget.onShiftMonth?.call(delta);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final allowSpatial = OpticalMotion.spatialAllowed(context);
    final refToday = DateRangeFilter.dateOnly(widget.today ?? DateTime.now());
    final selected = widget.selectedDate != null
        ? DateRangeFilter.dateOnly(widget.selectedDate!)
        : null;
    final canPrev = _canShift(-1, widget.minMonth);
    final canNext = _canShift(1, widget.maxMonth);
    final monthKey = ValueKey('${widget.year}-${widget.month}');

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
              onTap: () => _triggerShift(-1),
            ),
            AnimatedSwitcher(
              duration: OpticalMotion.resolveAxisIn(context),
              reverseDuration: OpticalMotion.resolveAxisOut(context),
              switchInCurve: OpticalMotion.enterCurve,
              switchOutCurve: OpticalMotion.exitCurve,
              transitionBuilder: (child, anim) => !allowSpatial
                  ? FadeTransition(opacity: anim, child: child)
                  : FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: Offset(0.12 * _slideDir, 0),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    ),
              child: Text(
                '${widget.year}年${widget.month}月',
                key: monthKey,
                style: theme.monoStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _NavButton(
              icon: LucideIcons.chevronRight,
              tooltip: '下个月',
              enabled: canNext,
              onTap: () => _triggerShift(1),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final label in CrossMonthCalendar._weekHeaders)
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
        const SizedBox(height: 3),
        // 顶部 2px 静默进度条：非加载态卸载 LinearProgressIndicator 杜绝闲置帧耗电。
        SizedBox(
          height: 2,
          child: AnimatedSwitcher(
            duration: OpticalMotion.resolveFeedback(context),
            child: widget.isLoading
                ? ClipRRect(
                    key: const ValueKey('cal_loading'),
                    borderRadius: BorderRadius.circular(1),
                    child: LinearProgressIndicator(
                      backgroundColor: Colors.transparent,
                      color: theme.primary,
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('cal_idle')),
          ),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (v < -220) {
              _triggerShift(1);
            } else if (v > 220) {
              _triggerShift(-1);
            }
          },
          child: ClipRect(
            child: AnimatedSize(
              duration: allowSpatial ? OpticalMotion.axisIn : Duration.zero,
              curve: OpticalMotion.enterCurve,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: OpticalMotion.resolveAxisIn(context),
                reverseDuration: OpticalMotion.resolveAxisOut(context),
                switchInCurve: OpticalMotion.enterCurve,
                switchOutCurve: OpticalMotion.exitCurve,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    ...previousChildren,
                    ?currentChild,
                  ],
                ),
                transitionBuilder: (child, anim) {
                  if (!allowSpatial) {
                    return FadeTransition(opacity: anim, child: child);
                  }
                  final incoming = child.key == monthKey;
                  final begin = incoming
                      ? Offset(0.24 * _slideDir, 0)
                      : Offset(-0.24 * _slideDir, 0);
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(begin: begin, end: Offset.zero)
                          .animate(anim),
                      child: child,
                    ),
                  );
                },
                child: _buildMonthGrid(
                  key: monthKey,
                  theme: theme,
                  dimInk: dimInk,
                  refToday: refToday,
                  selected: selected,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMonthGrid({
    required Key key,
    required OpticalThemeData theme,
    required Color dimInk,
    required DateTime refToday,
    required DateTime? selected,
  }) {
    final gridDates = CrossMonthCalendar.buildGridDates(widget.year, widget.month);
    final weekCount = gridDates.length ~/ 7;
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var row = 0; row < weekCount; row++) ...[
          if (row > 0) const SizedBox(height: 3.5),
          Row(
            children: [
              for (var col = 0; col < 7; col++) ...[
                if (col > 0) const SizedBox(width: 2.0),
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
    final isOtherMonth = date.year != widget.year || date.month != widget.month;
    final isFuture = date.isAfter(refToday);
    final isToday = date.year == refToday.year &&
        date.month == refToday.month &&
        date.day == refToday.day;
    final isSelected = selected != null &&
        date.year == selected.year &&
        date.month == selected.month &&
        date.day == selected.day;
    return _CalendarDayTile(
      date: date,
      isOtherMonth: isOtherMonth,
      isFuture: isFuture,
      isToday: isToday,
      isSelected: isSelected,
      data: widget.cells[DateRangeFilter.formatYmd(date)],
      privacyMode: widget.privacyMode,
      theme: theme,
      dimInk: dimInk,
      onTap: isFuture || widget.onSelectDate == null
          ? null
          : () => widget.onSelectDate!(date, isOtherMonth),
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

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import 'date_range_state.dart';

/// 居中光学玻璃日期范围选择弹窗（双点选 + 左右滑动切月，不再跳转全屏页面）。
Future<DateTimeRange?> showOpticalDateRangeDialog({
  required BuildContext context,
  required DateTime initialStart,
  required DateTime initialEnd,
  DateTime? firstDate,
  DateTime? lastDate,
  String title = '选择日期范围',
}) {
  return showOpticalDialog<DateTimeRange>(
    context: context,
    builder: (_) => _OpticalCalendarDialog(
      title: title,
      isRange: true,
      initialStart: DateRangeFilter.dateOnly(initialStart),
      initialEnd: DateRangeFilter.dateOnly(initialEnd),
      firstDate: DateRangeFilter.dateOnly(firstDate ?? DateTime(2015, 1, 1)),
      lastDate: DateRangeFilter.dateOnly(lastDate ?? DateTime.now()),
    ),
  );
}

/// 居中光学玻璃单日期选择弹窗（左右滑动切月）。
Future<DateTime?> showOpticalSingleDateDialog({
  required BuildContext context,
  required DateTime initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
  String title = '选择日期',
}) async {
  final res = await showOpticalDialog<DateTimeRange>(
    context: context,
    builder: (_) => _OpticalCalendarDialog(
      title: title,
      isRange: false,
      initialStart: DateRangeFilter.dateOnly(initialDate),
      initialEnd: DateRangeFilter.dateOnly(initialDate),
      firstDate: DateRangeFilter.dateOnly(firstDate ?? DateTime(2015, 1, 1)),
      lastDate: DateRangeFilter.dateOnly(
        lastDate ?? DateTime.now().add(const Duration(days: 365)),
      ),
    ),
  );
  return res?.start;
}

class _OpticalCalendarDialog extends StatefulWidget {
  const _OpticalCalendarDialog({
    required this.title,
    required this.isRange,
    required this.initialStart,
    required this.initialEnd,
    required this.firstDate,
    required this.lastDate,
  });

  final String title;
  final bool isRange;
  final DateTime initialStart;
  final DateTime initialEnd;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<_OpticalCalendarDialog> createState() => _OpticalCalendarDialogState();
}

class _OpticalCalendarDialogState extends State<_OpticalCalendarDialog> {
  static const _weekHeaders = <String>['一', '二', '三', '四', '五', '六', '日'];

  late int _year = widget.initialEnd.year;
  late int _month = widget.initialEnd.month;
  int _slideDir = 1;
  DateTime? _start;
  DateTime? _end;

  @override
  void initState() {
    super.initState();
    _start = widget.initialStart;
    _end = widget.isRange ? widget.initialEnd : widget.initialStart;
  }

  bool _canShift(int delta) {
    final target = DateTime(_year, _month + delta, 1);
    final minM = DateTime(widget.firstDate.year, widget.firstDate.month, 1);
    final maxM = DateTime(widget.lastDate.year, widget.lastDate.month, 1);
    return delta < 0 ? !target.isBefore(minM) : !target.isAfter(maxM);
  }

  void _shiftMonth(int delta) {
    if (!_canShift(delta)) return;
    HapticFeedback.selectionClick();
    final next = DateTime(_year, _month + delta, 1);
    setState(() {
      _slideDir = delta >= 0 ? 1 : -1;
      _year = next.year;
      _month = next.month;
    });
  }

  void _onTapDay(DateTime date) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!widget.isRange) {
        _start = date;
        _end = date;
        return;
      }
      if (_start == null || (_start != null && _end != null)) {
        _start = date;
        _end = null;
      } else if (date.isBefore(_start!)) {
        _end = _start;
        _start = date;
      } else {
        _end = date;
      }
    });
  }

  List<DateTime> _gridDates(int year, int month) {
    final first = DateTime(year, month, 1);
    final lead = first.weekday - DateTime.monday;
    final days = DateTime(year, month + 1, 0).day;
    final total = ((lead + days + 6) ~/ 7) * 7;
    return List<DateTime>.generate(
      total,
      (i) => DateTime(year, month, 1 - lead + i),
      growable: false,
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    final today = DateRangeFilter.dateOnly(DateTime.now());
    final preview = widget.isRange
        ? (_start == null
            ? '请选择开始日期'
            : _end == null
                ? '${DateRangeFilter.formatMd(_start!)} ~ 请选结束'
                : '${DateRangeFilter.formatMd(_start!)} ~ ${DateRangeFilter.formatMd(_end!)}')
        : DateRangeFilter.formatYmd(_start ?? today);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: OpticalSurfaceCard(
          heroHighlight: true,
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ),
                  Text(
                    preview,
                    style: theme.monoStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.primaryOnSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _navBtn(
                    theme,
                    icon: LucideIcons.chevronLeft,
                    enabled: _canShift(-1),
                    tooltip: '上个月',
                    onTap: () => _shiftMonth(-1),
                  ),
                  Text(
                    '$_year年$_month月',
                    style: theme.monoStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  _navBtn(
                    theme,
                    icon: LucideIcons.chevronRight,
                    enabled: _canShift(1),
                    tooltip: '下个月',
                    onTap: () => _shiftMonth(1),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final w in _weekHeaders)
                    Expanded(
                      child: Text(
                        w,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: dimInk,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              GestureDetector(
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -200) _shiftMonth(1);
                  if (v > 200) _shiftMonth(-1);
                },
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: OpticalMotion.resolveAxisIn(context),
                    reverseDuration: OpticalMotion.resolveAxisOut(context),
                    switchInCurve: OpticalMotion.enterCurve,
                    switchOutCurve: OpticalMotion.exitCurve,
                    transitionBuilder: (child, anim) {
                      if (!OpticalMotion.spatialAllowed(context)) {
                        return FadeTransition(opacity: anim, child: child);
                      }
                      final isIncoming = child.key == ValueKey('$_year-$_month');
                      final offset = isIncoming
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
                    child: _buildGrid(theme, dimInk, today),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(84, 44)),
                    onPressed: _start == null
                        ? null
                        : () {
                            final s = _start!;
                            final e = widget.isRange ? (_end ?? s) : s;
                            Navigator.of(context).pop(DateTimeRange(start: s, end: e));
                          },
                    child: Text(widget.isRange ? '应用' : '确定'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGrid(OpticalThemeData theme, Color dimInk, DateTime today) {
    final dates = _gridDates(_year, _month);
    final rows = dates.length ~/ 7;
    return Column(
      key: ValueKey('$_year-$_month'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: _buildDayCell(
                    dates[r * 7 + c],
                    theme,
                    dimInk,
                    today,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildDayCell(
    DateTime date,
    OpticalThemeData theme,
    Color dimInk,
    DateTime today,
  ) {
    final inMonth = date.year == _year && date.month == _month;
    final disabled =
        date.isBefore(widget.firstDate) || date.isAfter(widget.lastDate);
    final isStart = _start != null && _sameDay(date, _start!);
    final isEnd = _end != null && _sameDay(date, _end!);
    final isToday = _sameDay(date, today);
    final inRange = widget.isRange &&
        _start != null &&
        _end != null &&
        date.isAfter(_start!) &&
        date.isBefore(_end!);
    final isEndpoint = isStart || isEnd;

    final stripColor = inRange
        ? theme.primary.withValues(alpha: theme.isDark ? 0.22 : 0.14)
        : Colors.transparent;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: disabled ? null : () => _onTapDay(date),
      child: Container(
        height: 40,
        margin: const EdgeInsets.symmetric(vertical: 1.5),
        decoration: BoxDecoration(color: stripColor),
        child: Center(
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isEndpoint ? theme.primary : Colors.transparent,
              shape: BoxShape.circle,
              border: !isEndpoint && isToday
                  ? Border.all(color: theme.primary.withValues(alpha: 0.65), width: 1.2)
                  : null,
            ),
            child: Opacity(
              opacity: disabled ? 0.28 : (inMonth ? 1.0 : 0.42),
              child: Text(
                '${date.day}',
                style: theme.monoStyle(
                  fontSize: 13,
                  fontWeight: isEndpoint || isToday ? FontWeight.w700 : FontWeight.w500,
                  color: isEndpoint ? theme.onPrimary : theme.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
  Widget _navBtn(
    OpticalThemeData theme, {
    required IconData icon,
    required bool enabled,
    required String tooltip,
    required VoidCallback onTap,
  }) =>
      Tooltip(
        message: tooltip,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.3,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: enabled ? onTap : null,
            child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 18, color: theme.text)),
          ),
        ),
      );
}

// 统计时间范围抽屉的「按月 / 按年」网格视图与共享区间控件。
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import 'date_range_state.dart';

export 'stats_date_range_week.dart';

/// 按月选择视图：年份切换 + 4×3 自然月网格。
class StatsMonthGridTab extends StatefulWidget {
  const StatsMonthGridTab({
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
  State<StatsMonthGridTab> createState() => _StatsMonthGridTabState();
}

class _StatsMonthGridTabState extends State<StatsMonthGridTab> {
  late int _viewYear;

  @override
  void initState() {
    super.initState();
    _viewYear = widget.current.end.year;
  }

  void _shiftYear(int delta) {
    final next = _viewYear + delta;
    if (next < widget.firstDate.year || next > widget.lastDate.year) return;
    HapticFeedback.selectionClick();
    setState(() => _viewYear = next);
  }

  @override
  Widget build(BuildContext context) {
    final isMonthMode = widget.current.isSingleFullMonth;
    final selYear = isMonthMode ? widget.current.start.year : null;
    final selMonth = isMonthMode ? widget.current.start.month : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        StatsPeriodStepHeader(
          label: '$_viewYear年',
          canPrev: _viewYear > widget.firstDate.year,
          canNext: _viewYear < widget.lastDate.year,
          onPrev: () => _shiftYear(-1),
          onNext: () => _shiftYear(1),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.0,
          ),
          itemCount: 12,
          itemBuilder: (context, idx) {
            final month = idx + 1;
            final firstOfMonth = DateTime(_viewYear, month, 1);
            final endOfMonth = DateTime(_viewYear, month + 1, 0);
            final disabled = firstOfMonth.isAfter(widget.lastDate) ||
                endOfMonth.isBefore(widget.firstDate);
            final selected = selYear == _viewYear && selMonth == month;
            return StatsPeriodCellButton(
              key: ValueKey('month_cell_${_viewYear}_$month'),
              label: '$month月',
              selected: selected,
              disabled: disabled,
              onTap: () => widget.onPick(
                DateRangeFilter.forMonth(
                  _viewYear,
                  month,
                  today: widget.lastDate,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// 按年选择视图：可选年份倒序 3 列网格。
class StatsYearGridTab extends StatelessWidget {
  const StatsYearGridTab({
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
  Widget build(BuildContext context) {
    final years = [
      for (var y = lastDate.year; y >= firstDate.year; y--) y,
    ];
    final selYear =
        current.preset == DateRangePreset.year ? current.start.year : null;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.3,
      ),
      itemCount: years.length,
      itemBuilder: (context, i) {
        final y = years[i];
        return StatsPeriodCellButton(
          key: ValueKey('year_cell_$y'),
          label: '$y年',
          selected: selYear == y,
          disabled: false,
          onTap: () => onPick(DateRangeFilter.forYear(y, today: lastDate)),
        );
      },
    );
  }
}

/// 时间区间左右步进标题栏。
class StatsPeriodStepHeader extends StatelessWidget {
  const StatsPeriodStepHeader({
    super.key,
    required this.label,
    required this.canPrev,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
  });

  final String label;
  final bool canPrev;
  final bool canNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: '上一区间',
          visualDensity: VisualDensity.compact,
          onPressed: canPrev ? onPrev : null,
          icon: Icon(
            LucideIcons.chevronLeft,
            size: 20,
            color: canPrev ? theme.text : theme.textDim.withValues(alpha: 0.35),
          ),
        ),
        Text(
          label,
          style: theme.monoStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        IconButton(
          tooltip: '下一区间',
          visualDensity: VisualDensity.compact,
          onPressed: canNext ? onNext : null,
          icon: Icon(
            LucideIcons.chevronRight,
            size: 20,
            color: canNext ? theme.text : theme.textDim.withValues(alpha: 0.35),
          ),
        ),
      ],
    );
  }
}

/// 月份/年份网格通用光学按钮。
class StatsPeriodCellButton extends StatelessWidget {
  const StatsPeriodCellButton({
    super.key,
    required this.label,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk =
        OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: disabled ? null : onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? theme.primary : theme.surfaceRaised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? theme.primary : theme.rimBorder,
              width: 0.85,
            ),
          ),
          child: Text(
            label,
            style: theme.monoStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected
                  ? theme.onPrimary
                  : disabled
                      ? dimInk.withValues(alpha: 0.35)
                      : theme.text,
            ),
          ),
        ),
      ),
    );
  }
}

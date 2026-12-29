// 统计时间范围抽屉「自定义」子面板：支持起止年月日双卡切换、三列滚轮与快捷区间。
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/buttons/optical_button.dart';
import '../../ui/surfaces/optical_surface_card.dart';
import '../../ui/theme/optical_theme.dart';
import 'date_range_state.dart';

/// 自定义起止年月日选择器（开始年月日 — 结束年月日，带快捷胶囊与滚轮精调）。
class StatsCustomDateRangeTab extends StatefulWidget {
  const StatsCustomDateRangeTab({
    super.key,
    required this.initialStart,
    required this.initialEnd,
    required this.firstDate,
    required this.lastDate,
    required this.onConfirm,
  });

  final DateTime initialStart;
  final DateTime initialEnd;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateRangeFilter> onConfirm;

  @override
  State<StatsCustomDateRangeTab> createState() =>
      _StatsCustomDateRangeTabState();
}

class _StatsCustomDateRangeTabState extends State<StatsCustomDateRangeTab> {
  late DateTime _start;
  late DateTime _end;
  // true 表示当前滚轮编辑「开始日期」，false 表示编辑「结束日期」。
  bool _editingStart = true;

  late FixedExtentScrollController _yearCtrl;
  late FixedExtentScrollController _monthCtrl;
  late FixedExtentScrollController _dayCtrl;

  List<int> get _years => [
        for (var y = widget.firstDate.year; y <= widget.lastDate.year; y++) y,
      ];

  DateTime get _activeDate => _editingStart ? _start : _end;

  @override
  void initState() {
    super.initState();
    _start = _clamp(widget.initialStart);
    _end = _clamp(widget.initialEnd);
    if (_start.isAfter(_end)) {
      final tmp = _start;
      _start = _end;
      _end = tmp;
    }
    _yearCtrl = FixedExtentScrollController(
      initialItem: (_activeDate.year - widget.firstDate.year)
          .clamp(0, _years.length - 1),
    );
    _monthCtrl = FixedExtentScrollController(initialItem: _activeDate.month - 1);
    _dayCtrl = FixedExtentScrollController(initialItem: _activeDate.day - 1);
  }

  @override
  void dispose() {
    _yearCtrl.dispose();
    _monthCtrl.dispose();
    _dayCtrl.dispose();
    super.dispose();
  }

  DateTime _clamp(DateTime raw) {
    final d = DateRangeFilter.dateOnly(raw);
    if (d.isBefore(widget.firstDate)) return widget.firstDate;
    if (d.isAfter(widget.lastDate)) return widget.lastDate;
    return d;
  }

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  void _syncWheelsTo(DateTime target) {
    final yIdx =
        (target.year - widget.firstDate.year).clamp(0, _years.length - 1);
    final mIdx = (target.month - 1).clamp(0, 11);
    final dIdx = (target.day - 1).clamp(0, _daysInMonth(target.year, target.month) - 1);
    if (_yearCtrl.hasClients) _yearCtrl.jumpToItem(yIdx);
    if (_monthCtrl.hasClients) _monthCtrl.jumpToItem(mIdx);
    if (_dayCtrl.hasClients) _dayCtrl.jumpToItem(dIdx);
  }

  void _setEditingSide(bool isStart) {
    if (_editingStart == isStart) return;
    HapticFeedback.selectionClick();
    setState(() => _editingStart = isStart);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncWheelsTo(_activeDate);
    });
  }

  void _updateActive({int? year, int? month, int? day}) {
    final cur = _activeDate;
    final nextYear = year ?? cur.year;
    final nextMonth = month ?? cur.month;
    final nextDay = (day ?? cur.day).clamp(1, _daysInMonth(nextYear, nextMonth));
    final clamped = _clamp(DateTime(nextYear, nextMonth, nextDay));
    setState(() => _editingStart ? _start = clamped : _end = clamped);
    if (clamped.day != nextDay || clamped.month != nextMonth || clamped.year != nextYear) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncWheelsTo(clamped);
      });
    }
  }

  void _applyQuick(DateTime start, DateTime end) {
    HapticFeedback.selectionClick();
    setState(() {
      _start = _clamp(start);
      _end = _clamp(end);
    });
    _syncWheelsTo(_activeDate);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim, hero: true);
    final active = _activeDate;
    final maxDay = _daysInMonth(active.year, active.month);
    final days = [for (var d = 1; d <= maxDay; d++) d];
    final today = widget.lastDate;
    final yearIdx = (active.year - widget.firstDate.year).clamp(0, _years.length - 1);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _dateTile(
                key: const ValueKey('custom_range_start_tile'),
                theme: theme,
                dimInk: dimInk,
                label: '开始日期',
                value: DateRangeFilter.formatDotYmd(_start),
                active: _editingStart,
                onTap: () => _setEditingSide(true),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('至', style: TextStyle(fontSize: 12, color: dimInk)),
            ),
            Expanded(
              child: _dateTile(
                key: const ValueKey('custom_range_end_tile'),
                theme: theme,
                dimInk: dimInk,
                label: '结束日期',
                value: DateRangeFilter.formatDotYmd(_end),
                active: !_editingStart,
                onTap: () => _setEditingSide(false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 162,
          child: Stack(
            alignment: Alignment.center,
            children: [
              IgnorePointer(
                child: Container(
                  height: 36,
                  decoration: BoxDecoration(
                    color: theme.primaryContainer.withValues(alpha: theme.isDark ? 0.42 : 0.65),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: theme.primary.withValues(alpha: 0.35), width: 0.8),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    flex: 12,
                    child: _wheel(theme, dimInk, _yearCtrl, _years.map((y) => '$y年').toList(growable: false), yearIdx, (i) => _updateActive(year: _years[i])),
                  ),
                  Expanded(
                    flex: 9,
                    child: _wheel(theme, dimInk, _monthCtrl, [for (var m = 1; m <= 12; m++) '$m月'], active.month - 1, (i) => _updateActive(month: i + 1)),
                  ),
                  Expanded(
                    flex: 9,
                    child: _wheel(theme, dimInk, _dayCtrl, days.map((d) => '$d日').toList(growable: false), (active.day - 1).clamp(0, days.length - 1), (i) => _updateActive(day: days[i])),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _quickPill(theme, dimInk, '当日', () => widget.onConfirm(DateRangeFilter.forCurrentMonth(today).withPreset(DateRangePreset.today, now: today))),
            _quickPill(theme, dimInk, '昨日', () => widget.onConfirm(DateRangeFilter.forCurrentMonth(today).withPreset(DateRangePreset.yesterday, now: today))),
            _quickPill(theme, dimInk, '近7天', () => _applyQuick(DateTime(today.year, today.month, today.day - 6), today)),
            _quickPill(theme, dimInk, '近30天', () => _applyQuick(DateTime(today.year, today.month, today.day - 29), today)),
          ],
        ),
        const SizedBox(height: 12),
        OpticalButton(
          key: const ValueKey('custom_range_confirm_btn'),
          label: '确定区间',
          variant: OpticalButtonVariant.primary,
          size: OpticalButtonSize.lg,
          expand: true,
          onPressed: () {
            widget.onConfirm(DateRangeFilter.forCurrentMonth(today).withCustom(_start, _end));
          },
        ),
      ],
    );
  }

  Widget _dateTile({
    required Key key,
    required OpticalThemeData theme,
    required Color dimInk,
    required String label,
    required String value,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? theme.primaryContainer.withValues(alpha: theme.isDark ? 0.50 : 0.72)
                : theme.surfaceRaised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? theme.primary : theme.rimBorder,
              width: active ? 1.2 : 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  color: active ? theme.primaryOnContainer : dimInk,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.monoStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: active ? theme.primaryOnContainer : theme.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wheel(
    OpticalThemeData theme,
    Color dimInk,
    FixedExtentScrollController controller,
    List<String> items,
    int selectedIndex,
    ValueChanged<int> onSelected,
  ) {
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: 36,
      perspective: 0.002,
      diameterRatio: 1.5,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: (idx) {
        HapticFeedback.selectionClick();
        onSelected(idx);
      },
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: items.length,
        builder: (context, index) {
          final isSel = index == selectedIndex;
          return Center(
            child: Text(
              items[index],
              style: theme.monoStyle(
                fontSize: isSel ? 14.5 : 13,
                fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                color: isSel ? theme.primaryOnContainer : dimInk,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _quickPill(
    OpticalThemeData theme,
    Color dimInk,
    String label,
    VoidCallback onTap,
  ) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: theme.surfaceRaised,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: theme.rimBorder, width: 0.8),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: dimInk),
          ),
        ),
      ),
    );
  }
}

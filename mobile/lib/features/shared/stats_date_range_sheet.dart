// 光学玻璃底部时间范围选择抽屉：支持「按周 / 按月 / 按年 / 自定义」及一键「全部历史」。
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import 'date_range_state.dart';
import 'stats_date_range_custom.dart';
import 'stats_date_range_periods.dart';

/// 弹出统计页时间范围选择底部抽屉（按周整行高亮 / 按月 4×3 / 按年网格 / 自定义起止年月日）。
Future<DateRangeFilter?> showStatsDateRangeSheet({
  required BuildContext context,
  required DateRangeFilter current,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  final today = DateRangeFilter.dateOnly(lastDate ?? DateTime.now());
  final minDate = DateRangeFilter.dateOnly(firstDate ?? DateTime(2020, 1, 1));
  return showOpticalBottomSheet<DateRangeFilter>(
    context: context,
    builder: (_) => _StatsDateRangeSheet(
      current: current,
      firstDate: minDate,
      lastDate: today,
    ),
  );
}

class _StatsDateRangeSheet extends StatefulWidget {
  const _StatsDateRangeSheet({
    required this.current,
    required this.firstDate,
    required this.lastDate,
  });

  final DateRangeFilter current;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<_StatsDateRangeSheet> createState() => _StatsDateRangeSheetState();
}

class _StatsDateRangeSheetState extends State<_StatsDateRangeSheet> {
  static const _tabLabels = <String>['按周', '按月', '按年', '自定义'];
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    final cur = widget.current;
    _tabIndex = cur.preset == DateRangePreset.week
        ? 0
        : (cur.isSingleFullMonth || cur.isAll
            ? 1
            : (cur.preset == DateRangePreset.year ? 2 : 3));
  }

  void _pick(DateRangeFilter next) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final padBottom = opticalSheetBottomPadding(context, extra: 12);

    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, padBottom),
      child: OpticalSurfaceCard(
        borderRadius: theme.cornerRadius + 6,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.textDim.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    '选择时间范围',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  const Spacer(),
                  _AllHistoryChip(
                    selected: widget.current.isAll,
                    onTap: () => _pick(
                      widget.current.withPreset(
                        DateRangePreset.all,
                        now: widget.lastDate,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: '关闭',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(LucideIcons.x, size: 18, color: theme.textDim),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TravelingGlassTabs(
                compact: true,
                labels: _tabLabels,
                itemKeys: const [
                  ValueKey('range_tab_week'),
                  ValueKey('range_tab_month'),
                  ValueKey('range_tab_year'),
                  ValueKey('range_tab_custom'),
                ],
                selectedIndex: _tabIndex,
                onSelected: (i) => setState(() => _tabIndex = i),
              ),
              const SizedBox(height: 14),
              OpticalAxisSwitcher(
                index: _tabIndex,
                child: switch (_tabIndex) {
                  0 => StatsWeekGridTab(
                      current: widget.current,
                      firstDate: widget.firstDate,
                      lastDate: widget.lastDate,
                      onPick: _pick,
                    ),
                  1 => StatsMonthGridTab(
                      current: widget.current,
                      firstDate: widget.firstDate,
                      lastDate: widget.lastDate,
                      onPick: _pick,
                    ),
                  2 => StatsYearGridTab(
                      current: widget.current,
                      firstDate: widget.firstDate,
                      lastDate: widget.lastDate,
                      onPick: _pick,
                    ),
                  _ => StatsCustomDateRangeTab(
                      initialStart: widget.current.start,
                      initialEnd: widget.current.end,
                      firstDate: widget.firstDate,
                      lastDate: widget.lastDate,
                      onConfirm: _pick,
                    ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllHistoryChip extends StatelessWidget {
  const _AllHistoryChip({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: const ValueKey('range_all_history_btn'),
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? theme.primary : theme.primaryContainer,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: theme.primary.withValues(alpha: 0.4),
              width: 0.8,
            ),
          ),
          child: Text(
            '全部历史',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: selected ? theme.onPrimary : theme.primaryOnContainer,
            ),
          ),
        ),
      ),
    );
  }
}

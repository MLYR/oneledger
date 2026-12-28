// 统计页紧凑时钟时间范围栏：展示点号日期区间与时钟触发钮，点击打开按周/月/年/自定义抽屉。
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/surfaces/optical_surface_card.dart';
import '../../ui/theme/optical_theme.dart';
import 'date_range_state.dart';
import 'stats_date_range_sheet.dart';

/// 总览 / 投资 / 收支统计页专用时间范围触发栏。
///
/// 布局：左侧当前维度短胶囊 + 中间醒目等宽日期区间（如 `2026.12.01-2026.12.28`）
/// + 右侧时钟图标入口；点击整栏或时钟图标即弹出底部光学玻璃时间范围选择抽屉。
class StatsDateRangeBar extends StatelessWidget {
  const StatsDateRangeBar({
    super.key,
    required this.filter,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
  });

  final DateRangeFilter filter;
  final ValueChanged<DateRangeFilter> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;

  Future<void> _openPicker(BuildContext context) async {
    HapticFeedback.selectionClick();
    final picked = await showStatsDateRangeSheet(
      context: context,
      current: filter,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked != null) {
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final radius = (theme.cardCornerRadius - 4).clamp(10.0, 16.0);

    return Semantics(
      button: true,
      label: '选择时间范围，当前${filter.modeBadge} ${filter.fullRangeLabel}',
      child: OpticalSurfaceCard(
        key: const ValueKey('stats_date_range_bar'),
        flat: true,
        borderRadius: radius,
        padding: EdgeInsets.zero,
        onTap: () => _openPicker(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: theme.primary.withValues(alpha: 0.35),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  filter.modeBadge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.primaryOnContainer,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    filter.fullRangeLabel,
                    maxLines: 1,
                    style: theme.monoStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                key: const ValueKey('stats_date_clock_btn'),
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.primary.withValues(
                    alpha: theme.isDark ? 0.18 : 0.12,
                  ),
                  border: Border.all(
                    color: theme.primary.withValues(alpha: 0.36),
                    width: 0.9,
                  ),
                ),
                child: Icon(
                  LucideIcons.clock,
                  size: 16,
                  color: theme.primaryOnSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

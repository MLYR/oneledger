import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/surfaces/optical_surface_card.dart';
import '../../ui/theme/optical_theme.dart';
import 'date_range_state.dart';

/// 通用日期范围快捷切换栏（本月 / 上月 / 近7天 / 近30天 / 自定义 + MM-DD~MM-DD）。
class DateRangeBar extends StatelessWidget {
  const DateRangeBar({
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

  Future<void> _pickCustomRange(BuildContext context) async {
    final theme = OpticalTheme.of(context);
    final today = DateRangeFilter.dateOnly(lastDate ?? DateTime.now());
    final minDate = DateRangeFilter.dateOnly(firstDate ?? DateTime(2020, 1, 1));
    final initialStart =
        filter.start.isBefore(minDate) ? minDate : filter.start;
    final initialEnd = filter.end.isAfter(today)
        ? today
        : (filter.end.isBefore(initialStart) ? initialStart : filter.end);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: minDate,
      lastDate: today,
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
      locale: OpticalThemeData.uiLocale,
      helpText: '选择统计日期范围',
      saveText: '应用',
      builder: (ctx, child) {
        final base = theme.toMaterialTheme();
        return Theme(
          data: base.copyWith(
            colorScheme: base.colorScheme.copyWith(
              primary: theme.primary,
              onPrimary: theme.onPrimary,
              surface: theme.surface,
              onSurface: theme.text,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (picked == null) return;
    onChanged(filter.withCustom(picked.start, picked.end));
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final radius = (theme.cardCornerRadius - 4).clamp(10.0, 16.0);

    return OpticalSurfaceCard(
      flat: true,
      borderRadius: radius,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (var i = 0; i < DateRangePreset.values.length; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    _PresetChip(
                      label: DateRangePreset.values[i].label,
                      selected: filter.preset == DateRangePreset.values[i],
                      onTap: () {
                        final preset = DateRangePreset.values[i];
                        if (preset == DateRangePreset.custom) {
                          _pickCustomRange(context);
                        } else {
                          onChanged(
                            filter.withPreset(preset, now: lastDate),
                          );
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            filter.rangeLabel,
            style: theme.monoStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: dimInk,
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final motionOff = OpticalTheme.motionOff(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: motionOff ? Duration.zero : const Duration(milliseconds: 150),
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? theme.primaryContainer
                  : theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.55 : 0.72),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? theme.primary.withValues(alpha: 0.55)
                    : theme.rimBorder,
                width: selected ? 1.0 : 0.8,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? theme.primaryOnContainer : dimInk,
                height: 1.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';
import '../../ui/surfaces/optical_surface_card.dart';
import '../../ui/theme/optical_theme.dart';
import 'line_curve_chart.dart';

/// 分类环形图切片（金额一律使用 [Decimal]）。
@immutable
class DonutSlice {
  const DonutSlice({
    required this.key,
    required this.label,
    required this.value,
    required this.color,
    this.categoryId,
  });

  final String key;
  final String label;
  final Decimal value;
  final Color color;
  final String? categoryId;
}

/// 基于 `fl_chart` 的分类环形图 + 可点击图例列表，支持二级下钻与隐私打码。
class OpticalDonutChart extends StatelessWidget {
  const OpticalDonutChart({
    super.key,
    required this.slices,
    this.activeKey,
    this.centerLabel = '总计',
    this.privacyMode = false,
    this.size = 112,
    this.valueFormatter,
    this.onSelectSlice,
    this.emptyText = '当前范围暂无分类支出',
  });

  final List<DonutSlice> slices;
  final String? activeKey;
  final String centerLabel;
  final bool privacyMode;
  final double size;
  final String Function(Decimal value)? valueFormatter;
  final ValueChanged<DonutSlice>? onSelectSlice;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    // 遵循全局减动效设置，关闭动画时直接切换高亮半径。
    final motionOff = OpticalTheme.motionOff(context);
    final positive =
        slices.where((s) => s.value > Decimal.zero).toList(growable: false);
    final total =
        positive.fold<Decimal>(Decimal.zero, (acc, s) => acc + s.value);

    if (positive.isEmpty || total <= Decimal.zero) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.chartPie, size: 22, color: dimInk),
              const SizedBox(height: 6),
              Text(
                emptyText,
                style: TextStyle(fontSize: 12, color: dimInk),
              ),
            ],
          ),
        ),
      );
    }

    // 占比与总额先经 Decimal 聚合，渲染层切片最小权重钳至 0.002 防止极小分类消失。
    final ratios = positive
        .map((s) => MoneyUtils.safeDivide(s.value, total, scale: 6))
        .toList(growable: false);
    final percents = positive
        .map((s) => MoneyUtils.percentOf(s.value, total, scale: 1))
        .toList(growable: false);
    final formatter =
        valueFormatter ?? OpticalLineCurveChart.defaultFormatValue;
    final centerText = privacyMode ? '****' : formatter(total);
    final centerRadius = size * 0.28;
    final baseThickness = (size * 0.16).clamp(12.0, 22.0);

    final sections = <PieChartSectionData>[
      for (var i = 0; i < positive.length; i++)
        PieChartSectionData(
          value: ratios[i].toDouble().clamp(0.002, 1.0),
          color: positive[i].color,
          radius: positive[i].key == activeKey
              ? baseThickness + 5.0
              : baseThickness,
          showTitle: false,
          borderSide: BorderSide(
            color: theme.surface.withValues(alpha: 0.72),
            width: positive.length > 1 ? 1.2 : 0,
          ),
        ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox.square(
          dimension: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  startDegreeOffset: -90,
                  sectionsSpace: 0,
                  centerSpaceRadius: centerRadius,
                  sections: sections,
                  pieTouchData: PieTouchData(
                    enabled: onSelectSlice != null,
                    touchCallback: (event, response) {
                      final cb = onSelectSlice;
                      if (cb == null || event is! FlTapUpEvent) return;
                      final idx =
                          response?.touchedSection?.touchedSectionIndex ?? -1;
                      if (idx >= 0 && idx < positive.length) {
                        cb(positive[idx]);
                      }
                    },
                  ),
                ),
                duration: motionOff
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
              ),
              IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        centerLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: dimInk),
                      ),
                      const SizedBox(height: 1),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          centerText,
                          maxLines: 1,
                          style: theme.monoStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: theme.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < positive.length; i++) ...[
                if (i > 0) const SizedBox(height: 3),
                _LegendRow(
                  slice: positive[i],
                  percentText: '${percents[i].toStringAsFixed(1)}%',
                  amountText:
                      privacyMode ? '****' : formatter(positive[i].value),
                  selected: positive[i].key == activeKey,
                  onTap: onSelectSlice == null
                      ? null
                      : () => onSelectSlice!(positive[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.slice,
    required this.percentText,
    required this.amountText,
    required this.selected,
    this.onTap,
  });

  final DonutSlice slice;
  final String percentText;
  final String amountText;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: '${slice.label} $amountText $percentText',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? theme.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: slice.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    slice.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: theme.text,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  amountText,
                  style: theme.monoStyle(fontSize: 11, color: theme.text),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 40,
                  child: Text(
                    percentText,
                    textAlign: TextAlign.right,
                    style: theme.monoStyle(fontSize: 10.5, color: dimInk),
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

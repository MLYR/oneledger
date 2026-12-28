import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';
import '../../ui/motion/motion_tokens.dart';
import '../../ui/surfaces/optical_surface_card.dart';
import '../../ui/theme/optical_theme.dart';

/// 折线曲线单序列数据（金额/净值一律使用 [Decimal]）。
@immutable
class CurveSeries {
  const CurveSeries({
    required this.label,
    required this.color,
    required this.values,
    this.strokeWidth = 2.0,
  });

  final String label;
  final Color color;
  final List<Decimal> values;
  final double strokeWidth;
}

/// 可选水平虚线参考线（例如持仓成本均价）。
@immutable
class CurveRefLine {
  const CurveRefLine({required this.value, required this.label, this.color});

  final Decimal value;
  final String label;
  final Color? color;
}

/// 基于 `fl_chart` 的多线曲线图，支持参考线、交互准星与隐私打码。
class OpticalLineCurveChart extends StatelessWidget {
  const OpticalLineCurveChart({
    super.key,
    required this.labels,
    required this.series,
    this.refLine,
    this.selectedIndex,
    this.privacyMode = false,
    this.height = 176,
    this.compact = false,
    this.valueFormatter,
    this.tooltipValueFormatter,
    this.onSelectIndex,
    this.emptyText = '当前日期范围暂无曲线数据',
  });

  final List<String> labels;
  final List<CurveSeries> series;
  final CurveRefLine? refLine;
  final int? selectedIndex;
  final bool privacyMode;
  final double height;
  final bool compact;
  final String Function(Decimal value)? valueFormatter;
  final String Function(Decimal value)? tooltipValueFormatter;
  final ValueChanged<int>? onSelectIndex;
  final String emptyText;

  static final Decimal _tenThousand = Decimal.fromInt(10000);
  static final Decimal _thousand = Decimal.fromInt(1000);
  static final Decimal _padRatio = Decimal.parse('0.12');
  static final Decimal _defaultPad = Decimal.fromInt(10);

  /// 纯 Decimal 紧凑纵轴格式化（零 double）。
  static String defaultFormatValue(Decimal value) {
    final isNeg = value < Decimal.zero;
    final abs = value.abs();
    final prefix = isNeg ? '-' : '';
    if (abs >= _tenThousand) {
      return '$prefix${MoneyUtils.safeDivide(abs, _tenThousand, scale: 1).toStringAsFixed(1)}w';
    }
    if (abs >= _thousand) {
      return '$prefix${MoneyUtils.safeDivide(abs, _thousand, scale: 1).toStringAsFixed(1)}k';
    }
    if (abs < Decimal.fromInt(20)) {
      return '$prefix${MoneyUtils.roundHalfUp(abs, 2).toStringAsFixed(2)}';
    }
    return '$prefix${MoneyUtils.roundHalfUp(abs, 0).toStringAsFixed(0)}';
  }

  /// 悬浮窗完整两位小数格式化（不缩写成 w/k，纯 Decimal）。
  static String defaultTooltipFormatValue(Decimal value) {
    return MoneyUtils.formatAmount(value, fractionDigits: 2);
  }

  _DecimalBounds _computeBounds(List<CurveSeries> active, CurveRefLine? ref) {
    Decimal? minVal;
    Decimal? maxVal;
    for (final s in active) {
      for (final v in s.values) {
        if (minVal == null || v < minVal) minVal = v;
        if (maxVal == null || v > maxVal) maxVal = v;
      }
    }
    if (ref != null) {
      if (minVal == null || ref.value < minVal) minVal = ref.value;
      if (maxVal == null || ref.value > maxVal) maxVal = ref.value;
    }
    var low = minVal ?? Decimal.zero;
    var high = maxVal ?? Decimal.zero;
    if (low == high) {
      low -= _defaultPad;
      high += _defaultPad;
    } else {
      final pad = (high - low) * _padRatio;
      low -= pad;
      high += pad;
    }
    final mid = MoneyUtils.safeDivide(low + high, Decimal.fromInt(2), scale: 6);
    return _DecimalBounds(low, mid, high);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final activeSeries =
        series.where((s) => s.values.isNotEmpty).toList(growable: false);
    if (labels.isEmpty || activeSeries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.trendingUp, size: 22, color: dimInk),
              const SizedBox(height: 6),
              Text(emptyText, style: TextStyle(fontSize: 12, color: dimInk)),
            ],
          ),
        ),
      );
    }

    // 纵轴上下界与中点均由纯 Decimal 计算，仅在提交 fl_chart 渲染层时转 double。
    final bounds = _computeBounds(activeSeries, refLine);
    final minY = bounds.min.toDouble();
    final maxY = bounds.max.toDouble();
    final midY = bounds.mid.toDouble();
    final spanY = maxY - minY;
    final yInterval = spanY > 0 ? spanY / 2 : 1.0;
    final count = labels.length;
    // 单点时强设 maxX=1 并把点落于 0.5 居中，避免 fl_chart 除零或贴边裁剪。
    final maxX = count <= 1 ? 1.0 : (count - 1).toDouble();
    final formatter = valueFormatter ?? defaultFormatValue;
    final tooltipFormatter = tooltipValueFormatter ?? defaultTooltipFormatValue;
    final clampedSel = selectedIndex?.clamp(0, count - 1);
    final xLabelIndices = <int>{0, if (count > 2) (count - 1) ~/ 2, count - 1};

    final bars = activeSeries.map((s) {
      final spots = <FlSpot>[
        for (var i = 0; i < s.values.length && i < count; i++)
          FlSpot(count == 1 ? 0.5 : i.toDouble(), s.values[i].toDouble()),
      ];
      return LineChartBarData(
        spots: spots,
        isCurved: count > 2,
        curveSmoothness: 0.22,
        preventCurveOverShooting: true,
        color: s.color,
        barWidth: s.strokeWidth,
        isStrokeCapRound: true,
        isStrokeJoinRound: true,
        dotData: FlDotData(
          show: clampedSel != null || count == 1,
          checkToShowDot: (spot, _) =>
              count == 1 || (clampedSel != null && spot.x.round() == clampedSel),
          getDotPainter: (_, _, _, _) => FlDotCirclePainter(
            radius: 3.6,
            color: s.color,
            strokeWidth: 1.6,
            strokeColor: theme.surface,
          ),
        ),
        belowBarData: BarAreaData(
          show: activeSeries.length == 1,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              s.color.withValues(alpha: theme.isDark ? 0.22 : 0.16),
              s.color.withValues(alpha: 0.0),
            ],
          ),
        ),
      );
    }).toList(growable: false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.only(right: compact ? 6 : 12, top: compact ? 4 : 8),
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: maxX,
                minY: minY,
                maxY: maxY,
                clipData: const FlClipData.all(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: yInterval,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: theme.divider.withValues(alpha: 0.7),
                    strokeWidth: 0.8,
                    dashArray: const [3, 3],
                  ),
                ),
                borderData: FlBorderData(show: false),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    if (refLine != null)
                      HorizontalLine(
                        y: refLine!.value.toDouble(),
                        color: refLine!.color ?? theme.finance.warning,
                        strokeWidth: 1.2,
                        dashArray: const [5, 4],
                        label: HorizontalLineLabel(
                          show: true,
                          alignment: Alignment.topRight,
                          padding: const EdgeInsets.only(right: 4, bottom: 2),
                          style: theme.monoStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: refLine!.color ?? theme.finance.warning,
                          ),
                          labelResolver: (_) => privacyMode ? '****' : refLine!.label,
                        ),
                      ),
                  ],
                  verticalLines: [
                    if (clampedSel != null)
                      VerticalLine(
                        x: count == 1 ? 0.5 : clampedSel.toDouble(),
                        color: theme.primary.withValues(alpha: 0.55),
                        strokeWidth: 1,
                        dashArray: const [3, 3],
                      ),
                  ],
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 48,
                      interval: yInterval,
                      getTitlesWidget: (value, meta) {
                        final tol = yInterval * 0.1;
                        final isMin = (value - minY).abs() < tol;
                        final isMid = (value - midY).abs() < tol;
                        final isMax = (value - maxY).abs() < tol;
                        if (!isMin && !isMid && !isMax) return const SizedBox.shrink();
                        final decVal = isMin ? bounds.min : (isMax ? bounds.max : bounds.mid);
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            privacyMode ? '****' : formatter(decVal),
                            maxLines: 1,
                            style: theme.monoStyle(fontSize: 9.5, color: dimInk),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final idx = value.round();
                        if ((value - idx).abs() > 0.01 || idx < 0 || idx >= count) {
                          return const SizedBox.shrink();
                        }
                        if (count == 1 ? idx != 0 : !xLabelIndices.contains(idx)) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            labels[idx],
                            maxLines: 1,
                            style: theme.monoStyle(fontSize: 9.5, color: dimInk),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: bars,
                lineTouchData: LineTouchData(
                  enabled: true,
                  handleBuiltInTouches: true,
                  touchCallback: (event, response) {
                    final cb = onSelectIndex;
                    if (cb == null) return;
                    if (event is FlTapUpEvent ||
                        event is FlPanUpdateEvent ||
                        event is FlLongPressMoveUpdate) {
                      final spots = response?.lineBarSpots;
                      if (spots != null && spots.isNotEmpty) {
                        cb(count == 1 ? 0 : spots.first.x.round().clamp(0, count - 1));
                      }
                    }
                  },
                  // 隐私模式同步打码纵轴刻度、参考线与悬浮 Tooltip，防截屏漏额。
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    tooltipBorderRadius: BorderRadius.circular(10),
                    tooltipPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    getTooltipColor: (_) => theme.surfaceRaised.withValues(alpha: 0.96),
                    getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                      final s = activeSeries[spot.barIndex];
                      final idx = count == 1 ? 0 : spot.x.round().clamp(0, s.values.length - 1);
                      final valText = privacyMode ? '****' : tooltipFormatter(s.values[idx]);
                      final datePrefix = spot.barIndex == 0 ? '${labels[idx]}\n' : '';
                      return LineTooltipItem(
                        '$datePrefix${s.label}: $valText',
                        theme.monoStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: s.color,
                        ),
                      );
                    }).toList(growable: false),
                  ),
                ),
              ),
              duration: OpticalMotion.resolveState(context),
              curve: OpticalMotion.enterCurve,
            ),
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final s in activeSeries)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: s.color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 4),
                    Text(s.label, style: TextStyle(fontSize: 11, color: dimInk)),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DecimalBounds {
  const _DecimalBounds(this.min, this.mid, this.max);
  final Decimal min;
  final Decimal mid;
  final Decimal max;
}

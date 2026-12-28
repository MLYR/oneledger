part of 'cross_month_calendar.dart';

/// 跨月完整周日历单元格：支持未来日期置灰、休市「休」、隐私打码与 0..3 热力底色。
class _CalendarDayTile extends StatelessWidget {
  const _CalendarDayTile({
    required this.date,
    required this.isOtherMonth,
    required this.isFuture,
    required this.isToday,
    required this.isSelected,
    required this.data,
    required this.privacyMode,
    required this.theme,
    required this.dimInk,
    this.onTap,
  });

  final DateTime date;
  final bool isOtherMonth;
  final bool isFuture;
  final bool isToday;
  final bool isSelected;
  final CalendarCellData? data;
  final bool privacyMode;
  final OpticalThemeData theme;
  final Color dimInk;
  final VoidCallback? onTap;

  Color _toneColor(CalendarValueTone tone) => switch (tone) {
        CalendarValueTone.up => theme.finance.pnlUp,
        CalendarValueTone.down => theme.finance.pnlDown,
        CalendarValueTone.income => theme.finance.income,
        CalendarValueTone.neutral => theme.text,
        CalendarValueTone.none => dimInk,
      };

  /// 按 0..3 档热力强度计算填充透明度；正/负涨跌格未传强度时兜底 1 档，非交易日保持中性。
  Color _fillColor() {
    if (isFuture || data == null) {
      return isOtherMonth
          ? theme.surfaceLow.withValues(alpha: 0.35)
          : theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.30 : 0.45);
    }
    final isUpDown = data!.valueTone == CalendarValueTone.up ||
        data!.valueTone == CalendarValueTone.down;
    final rawIntensity = data!.backgroundIntensity.clamp(0, 3);
    final effIntensity = (isUpDown && rawIntensity == 0) ? 1 : rawIntensity;
    if (effIntensity > 0 && !data!.isNonTrading) {
      final base = switch (data!.valueTone) {
        CalendarValueTone.up => theme.finance.pnlUp,
        CalendarValueTone.down => theme.finance.pnlDown,
        CalendarValueTone.income => theme.finance.income,
        _ => theme.primary,
      };
      final alpha = switch (effIntensity) {
        1 => theme.isDark ? 0.16 : 0.11,
        2 => theme.isDark ? 0.24 : 0.19,
        _ => theme.isDark ? 0.34 : 0.28,
      };
      return base.withValues(alpha: alpha);
    }
    return isOtherMonth
        ? theme.surfaceLow.withValues(alpha: theme.isDark ? 0.48 : 0.62)
        : theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.50 : 0.72);
  }

  /// 边框优先级：选中态 > 今日淡高亮 > 正负/热力色调描边 > 默认光学边缘。
  Color _borderColor() {
    if (isSelected) return theme.primary;
    if (isToday) return theme.primary.withValues(alpha: 0.45);
    if (!isFuture && data != null && !data!.isNonTrading) {
      final isUpDown = data!.valueTone == CalendarValueTone.up ||
          data!.valueTone == CalendarValueTone.down;
      if (isUpDown || data!.backgroundIntensity > 0) {
        return _toneColor(data!.valueTone).withValues(alpha: 0.30);
      }
    }
    return theme.rimBorder;
  }

  @override
  Widget build(BuildContext context) {
    final dayLabel = isOtherMonth ? '${date.month}/${date.day}' : '${date.day}';
    final cell = data;
    final nonTrading = cell?.isNonTrading == true;
    // 隐私模式仅遮蔽数值，保留「休」标识以免丢失休市结构信息。
    final primaryRaw =
        isFuture ? '' : (nonTrading ? '休' : (cell?.primaryText ?? ''));
    final primaryDisplay =
        privacyMode && primaryRaw.isNotEmpty && !nonTrading ? '****' : primaryRaw;
    final secondaryDisplay = isFuture
        ? '未来'
        : (privacyMode && cell?.badge == null
            ? ''
            : (cell?.badge ?? cell?.secondaryText ?? ''));
    final opacity =
        isSelected || isToday ? 1.0 : (isFuture ? 0.36 : (isOtherMonth ? 0.66 : 1.0));
    final radius = BorderRadius.circular(8);
    final showTodayBadge = isToday && !isSelected;

    final inner = Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 3),
      decoration: BoxDecoration(
        color: _fillColor(),
        borderRadius: radius,
        border: isOtherMonth && !isSelected && !isToday
            ? null
            : Border.all(
                color: _borderColor(),
                width: isSelected ? 1.8 : (isToday ? 1.2 : 0.7),
              ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: showTodayBadge
                ? const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5)
                : EdgeInsets.zero,
            decoration: showTodayBadge
                ? BoxDecoration(
                    color: theme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  )
                : null,
            child: Text(
              dayLabel,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: showTodayBadge ? theme.primary : theme.text,
                height: 1.05,
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                primaryDisplay,
                maxLines: 1,
                style: theme.monoStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: cell == null || nonTrading
                      ? dimInk
                      : _toneColor(cell.valueTone),
                ),
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                secondaryDisplay,
                maxLines: 1,
                style: theme.monoStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w500,
                  color: !isFuture &&
                          cell?.badge == null &&
                          cell?.valueTone == CalendarValueTone.income
                      ? theme.finance.income
                      : dimInk,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final decorated = isOtherMonth && !isSelected && !isToday
        ? CustomPaint(
            foregroundPainter: _DashedRRectPainter(
              color: dimInk.withValues(alpha: 0.42),
              radius: 8,
            ),
            child: inner,
          )
        : inner;

    return Semantics(
      button: onTap != null,
      selected: isSelected,
      label: '${date.month}月${date.day}日${isToday ? ' 今天' : ''} $primaryDisplay $secondaryDisplay',
      child: Opacity(
        opacity: opacity,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(borderRadius: radius, onTap: onTap, child: decorated),
        ),
      ),
    );
  }
}

/// 邻月日期单元格使用的虚线圆角边框绘制器。
class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 5.5) {
        canvas.drawPath(
          metric.extractPath(d, (d + 3.0).clamp(0.0, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

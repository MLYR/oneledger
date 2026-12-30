// 洞见账（OneLedger）品牌标识「双轨日冕 Corona Gaze」绘制组件（全端 100% 同源）。
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/optical_theme.dart';

/// 洞见账专属几何品牌标识「双轨日冕 Corona Gaze」。
///
/// 反向开口双轨圆弧象征日常记账与跨市场投资双轨交融，偏上悬浮瞳核代表洞穿全部资产的清晰视野。
class OneLedgerBrandMark extends StatelessWidget {
  const OneLedgerBrandMark({
    super.key,
    this.size = 36,
    this.showContainer = true,
  });

  final double size;
  final bool showContainer;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final outerColor = showContainer
        ? (theme.isDark ? const Color(0xFF4FC4CF) : theme.primaryOnContainer)
        : theme.primary;
    final innerColor = showContainer
        ? (theme.isDark
            ? const Color(0xFFB784FF)
            : theme.primaryOnContainer.withValues(alpha: 0.58))
        : theme.primary.withValues(alpha: 0.62);
    final orbColor = showContainer
        ? (theme.isDark ? const Color(0xFFFBDD74) : theme.primaryOnContainer)
        : theme.primary;

    final glyphSize = showContainer ? size * 0.72 : size;
    final mark = CustomPaint(
      size: Size.square(glyphSize),
      painter: _CoronaGazePainter(
        outerColor: outerColor,
        innerColor: innerColor,
        orbColor: orbColor,
      ),
    );
    if (!showContainer) return mark;

    final radius = size * 0.28;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.isDark
            ? const Color(0xFF131922)
            : theme.primaryContainer,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: theme.primary.withValues(alpha: theme.isDark ? 0.42 : 0.36),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.primary.withValues(alpha: theme.isDark ? 0.16 : 0.12),
            blurRadius: size * 0.22,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: mark,
    );
  }
}

/// 按统一 256×256 母版缩放绘制反向开口双轨圆弧、偏上瞳核与外轨微点。
class _CoronaGazePainter extends CustomPainter {
  const _CoronaGazePainter({
    required this.outerColor,
    required this.innerColor,
    required this.orbColor,
  });

  final Color outerColor;
  final Color innerColor;
  final Color orbColor;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 256.0;
    final center = Offset(128 * s, 128 * s);

    final outerPaint = Paint()
      ..color = outerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22 * s
      ..strokeCap = StrokeCap.round;
    // 外轨：120° → 360°（顺时针 240°）
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 96 * s),
      120 * math.pi / 180,
      240 * math.pi / 180,
      false,
      outerPaint,
    );

    final innerPaint = Paint()
      ..color = innerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15 * s
      ..strokeCap = StrokeCap.round;
    // 内轨：300° → 180°（顺时针 240°）
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 62 * s),
      300 * math.pi / 180,
      240 * math.pi / 180,
      false,
      innerPaint,
    );

    canvas.drawCircle(
      Offset(128 * s, 112 * s),
      26 * s,
      Paint()
        ..color = orbColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      Offset(204 * s, 186 * s),
      11 * s,
      Paint()
        ..color = outerColor
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _CoronaGazePainter old) =>
      old.outerColor != outerColor ||
      old.innerColor != innerColor ||
      old.orbColor != orbColor;
}

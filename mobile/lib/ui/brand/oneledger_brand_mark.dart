// OneLedger 品牌几何标识绘制组件（外框账本脊线 + 阶梯净值柱 + 焦点圆点）。
import 'package:material_ui/material_ui.dart';

import '../theme/optical_theme.dart';

/// OneLedger 专属几何品牌标识（对齐 `docs/brand-guidelines.md` 第 3 节）。
///
/// 外框象征统一账本边界，内部左侧双账本脊线与右侧阶梯净值柱及顶部焦点圆点
/// （Keystone Dot）代表「消费账本 + 投资增长」合一。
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
    final strokeColor = showContainer ? theme.primaryOnContainer : theme.primary;
    final glyphSize = showContainer ? size * 0.56 : size;
    final mark = CustomPaint(
      size: Size.square(glyphSize),
      painter: _BrandMarkPainter(color: strokeColor),
    );
    if (!showContainer) return mark;

    final radius = size * 0.30;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.primaryContainer,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: theme.primary.withValues(alpha: theme.isDark ? 0.42 : 0.34),
          width: 1.0,
        ),
      ),
      child: mark,
    );
  }
}

/// 按 24×24 逻辑网格缩放绘制品牌外框、双脊线与右侧净值柱。
class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(3 * s, 3 * s, 18 * s, 18 * s),
      Radius.circular(5 * s),
    );
    canvas.drawRRect(frame, stroke);

    canvas.drawLine(Offset(7.5 * s, 8 * s), Offset(7.5 * s, 16 * s), stroke);
    final softStroke = Paint()
      ..color = color.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(10.5 * s, 8 * s),
      Offset(10.5 * s, 16 * s),
      softStroke,
    );

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(13.0 * s, 13.0 * s, 2.3 * s, 3.6 * s),
        Radius.circular(0.8 * s),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(16.2 * s, 10.0 * s, 2.3 * s, 6.6 * s),
        Radius.circular(0.8 * s),
      ),
      fill,
    );
    canvas.drawCircle(Offset(17.35 * s, 7.2 * s), 1.45 * s, fill);
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

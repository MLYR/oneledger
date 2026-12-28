// OneLedger 品牌几何标识绘制组件（与 Web BrandMark 及 App 启动图标 100% 同源 24×24 几何）。
import 'package:material_ui/material_ui.dart';

import '../theme/optical_theme.dart';

/// OneLedger 专属几何品牌标识（对齐 `docs/brand-guidelines.md` 第 3 节）。
///
/// 外框象征统一账本边界，内部左侧双账本脊线与右侧实心阶梯净值柱及顶部焦点圆点
/// （Keystone Dot）代表「消费账本 + 投资增长」合一，随当前 16 套主题自动适配对比度。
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
    final glyphSize = showContainer ? size * 0.60 : size;
    final mark = CustomPaint(
      size: Size.square(glyphSize),
      painter: _BrandMarkPainter(color: strokeColor),
    );
    if (!showContainer) return mark;

    final radius = size * 0.28;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.primaryContainer,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: theme.primary.withValues(alpha: theme.isDark ? 0.44 : 0.36),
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

/// 按统一 24×24 光学栅格缩放绘制外框、左侧双脊线、右侧实心阶梯柱与顶部焦点圆点。
class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(3.0 * s, 3.0 * s, 18.0 * s, 18.0 * s),
      Radius.circular(4.6 * s),
    );
    canvas.drawRRect(frame, stroke);

    final mainSpine = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(7.2 * s, 7.0 * s),
      Offset(7.2 * s, 16.6 * s),
      mainSpine,
    );

    final subSpine = Paint()
      ..color = color.withValues(alpha: 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(10.0 * s, 7.0 * s),
      Offset(10.0 * s, 16.6 * s),
      subSpine,
    );

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(12.35 * s, 13.5 * s, 2.35 * s, 4.0 * s),
        Radius.circular(0.85 * s),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(15.65 * s, 10.1 * s, 2.35 * s, 7.4 * s),
        Radius.circular(0.85 * s),
      ),
      fill,
    );
    canvas.drawCircle(Offset(16.825 * s, 7.15 * s), 1.42 * s, fill);
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

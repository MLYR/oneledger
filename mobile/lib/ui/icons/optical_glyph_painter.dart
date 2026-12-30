// 洞见账方向 C 矢量图标轻量绘制器：零外部依赖解析 24×24 SVG 绝对路径（M/L/H/V/Q/C/A/Z）与焦点圆点。
import 'package:material_ui/material_ui.dart';

/// 方向 C 实心焦点圆点（Keystone Dot）。
class GlyphDot {
  const GlyphDot(this.cx, this.cy, this.r);

  final double cx;
  final double cy;
  final double r;
}

/// 方向 C 单枚图标的纯矢量几何描述（与 Web SVG 及原生浮卡 100% 同源）。
class OpticalGlyphSpec {
  const OpticalGlyphSpec(this.strokes, this.dots);

  final List<String> strokes;
  final List<GlyphDot> dots;
}

/// 渲染 24×24 方向 C 矢量图标的 Flutter 组件。
class OpticalVectorGlyph extends StatelessWidget {
  const OpticalVectorGlyph({
    super.key,
    required this.spec,
    required this.color,
    this.size = 20,
    this.strokeWidth = 1.85,
  });

  final OpticalGlyphSpec spec;
  final Color color;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _OpticalGlyphPainter(
        spec: spec,
        color: color,
        strokeWidth: strokeWidth,
      ),
    );
  }
}

class _OpticalGlyphPainter extends CustomPainter {
  const _OpticalGlyphPainter({
    required this.spec,
    required this.color,
    required this.strokeWidth,
  });

  final OpticalGlyphSpec spec;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    for (final d in spec.strokes) {
      canvas.drawPath(_parseSvgPath(d, s), stroke);
    }
    for (final dot in spec.dots) {
      canvas.drawCircle(Offset(dot.cx * s, dot.cy * s), dot.r * s, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _OpticalGlyphPainter old) =>
      old.spec != spec || old.color != color || old.strokeWidth != strokeWidth;
}

final RegExp _tokenPattern =
    RegExp(r'[MLHVQCAZmlhvqcaz]|-?\d*\.?\d+(?:[eE][-+]?\d+)?');

/// 将 24×24 绝对坐标 SVG 路径字符串解析为 Flutter [Path]。
Path _parseSvgPath(String d, double scale) {
  final path = Path();
  final tokens = _tokenPattern.allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  var cmd = '';
  var cx = 0.0;
  var cy = 0.0;
  var sx = 0.0;
  var sy = 0.0;

  bool isCmd(String t) =>
      t.length == 1 && RegExp(r'[MLHVQCAZmlhvqcaz]').hasMatch(t);
  double nextNum() => double.parse(tokens[i++]);

  while (i < tokens.length) {
    if (isCmd(tokens[i])) {
      cmd = tokens[i++];
    }
    switch (cmd) {
      case 'M':
        cx = nextNum();
        cy = nextNum();
        sx = cx;
        sy = cy;
        path.moveTo(cx * scale, cy * scale);
        cmd = 'L';
      case 'L':
        cx = nextNum();
        cy = nextNum();
        path.lineTo(cx * scale, cy * scale);
      case 'H':
        cx = nextNum();
        path.lineTo(cx * scale, cy * scale);
      case 'V':
        cy = nextNum();
        path.lineTo(cx * scale, cy * scale);
      case 'Q':
        final qx = nextNum();
        final qy = nextNum();
        cx = nextNum();
        cy = nextNum();
        path.quadraticBezierTo(qx * scale, qy * scale, cx * scale, cy * scale);
      case 'C':
        final x1 = nextNum();
        final y1 = nextNum();
        final x2 = nextNum();
        final y2 = nextNum();
        cx = nextNum();
        cy = nextNum();
        path.cubicTo(
          x1 * scale,
          y1 * scale,
          x2 * scale,
          y2 * scale,
          cx * scale,
          cy * scale,
        );
      case 'A':
        final rx = nextNum();
        final ry = nextNum();
        final rot = nextNum();
        final largeArc = nextNum() != 0;
        final sweep = nextNum() != 0;
        cx = nextNum();
        cy = nextNum();
        path.arcToPoint(
          Offset(cx * scale, cy * scale),
          radius: Radius.elliptical(rx * scale, ry * scale),
          rotation: rot,
          largeArc: largeArc,
          clockwise: sweep,
        );
      case 'Z':
      case 'z':
        path.close();
        cx = sx;
        cy = sy;
        cmd = '';
      default:
        i++;
    }
  }
  return path;
}

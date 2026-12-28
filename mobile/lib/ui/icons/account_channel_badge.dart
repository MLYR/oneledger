// 账户渠道专属矢量图标与圆角语义徽标（与 Web AccountChannelBadge 7 类账户 100% 对齐）。
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/optical_theme.dart';

/// 账户渠道纯图标组件（适用于 ChoiceChip / 紧凑行内标签）。
class AccountChannelIcon extends StatelessWidget {
  const AccountChannelIcon({
    super.key,
    required this.accountType,
    this.size = 16,
    this.color,
  });

  final String accountType;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final ink = color ?? accountChannelAccent(theme, accountType);
    return switch (accountType) {
      'alipay' => CustomPaint(
          size: Size.square(size),
          painter: _AlipayGlyphPainter(ink),
        ),
      'wechat' => CustomPaint(
          size: Size.square(size),
          painter: _WechatGlyphPainter(ink),
        ),
      'exchange_cash' => CustomPaint(
          size: Size.square(size),
          painter: _ExchangeGlyphPainter(ink),
        ),
      'bank' => Icon(LucideIcons.landmark, size: size, color: ink),
      'cash' => Icon(LucideIcons.banknote, size: size, color: ink),
      'brokerage_cash' =>
        Icon(LucideIcons.chartCandlestick, size: size, color: ink),
      'credit_card' => Icon(LucideIcons.creditCard, size: size, color: ink),
      _ => Icon(LucideIcons.wallet, size: size, color: ink),
    };
  }
}

/// 按账户渠道与亮暗主题返回区分度清晰的语义图标色。
Color accountChannelAccent(OpticalThemeData theme, String accountType) {
  final dark = theme.isDark;
  return switch (accountType) {
    'alipay' => dark ? const Color(0xFF72DCE6) : const Color(0xFF0E7490),
    'wechat' => dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
    'bank' => theme.primaryOnSurface,
    'cash' => theme.finance.warning,
    'brokerage_cash' =>
      dark ? const Color(0xFF72DCE6) : const Color(0xFF0F6F78),
    'exchange_cash' =>
      dark ? const Color(0xFFC49BFF) : const Color(0xFF6D28D9),
    'credit_card' => theme.finance.warning,
    _ => theme.primaryOnSurface,
  };
}

/// 账户渠道圆角底托徽标（用于账户分组列表与账户详情头部）。
class AccountChannelBadge extends StatelessWidget {
  const AccountChannelBadge({
    super.key,
    required this.accountType,
    this.size = 36,
    this.borderRadius = 11,
  });

  final String accountType;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final tone = accountChannelAccent(theme, accountType);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: theme.isDark ? 0.16 : 0.11),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: tone.withValues(alpha: theme.isDark ? 0.30 : 0.22),
          width: 0.8,
        ),
      ),
      child: AccountChannelIcon(
        accountType: accountType,
        size: size * 0.50,
        color: tone,
      ),
    );
  }
}

Paint _strokePaint(Color color, double scale) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = 1.85 * scale
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// 支付宝极简几何「支」字微标（24×24 逻辑网格）。
class _AlipayGlyphPainter extends CustomPainter {
  const _AlipayGlyphPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final p = _strokePaint(color, s);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3.5 * s, 3.5 * s, 17 * s, 17 * s),
        Radius.circular(4.2 * s),
      ),
      p,
    );
    canvas.drawLine(Offset(12 * s, 7 * s), Offset(12 * s, 10.2 * s), p);
    canvas.drawLine(Offset(7.8 * s, 10.2 * s), Offset(16.2 * s, 10.2 * s), p);

    final sweep = Path()
      ..moveTo(15.2 * s, 10.2 * s)
      ..cubicTo(14.4 * s, 13.8 * s, 12.1 * s, 16.2 * s, 8.0 * s, 17.0 * s);
    canvas.drawPath(sweep, p);

    final leg = Path()
      ..moveTo(9.2 * s, 13.0 * s)
      ..cubicTo(10.8 * s, 14.6 * s, 13.4 * s, 16.1 * s, 16.5 * s, 16.7 * s);
    canvas.drawPath(leg, p);
  }

  @override
  bool shouldRepaint(covariant _AlipayGlyphPainter old) => old.color != color;
}

/// 微信支付极简双对话气泡微标（24×24 逻辑网格）。
class _WechatGlyphPainter extends CustomPainter {
  const _WechatGlyphPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final p = _strokePaint(color, s);
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // 左上主气泡
    final back = Path()
      ..addOval(Rect.fromLTWH(3.0 * s, 4.2 * s, 11.8 * s, 9.6 * s));
    canvas.drawPath(back, p);
    // 右下副气泡（微偏移叠加，经典双气泡轮廓）
    final front = Path()
      ..addOval(Rect.fromLTWH(9.6 * s, 10.0 * s, 11.4 * s, 9.2 * s));
    canvas.drawPath(front, p);

    canvas.drawCircle(Offset(7.2 * s, 8.5 * s), 0.85 * s, fill);
    canvas.drawCircle(Offset(10.6 * s, 8.5 * s), 0.85 * s, fill);
  }

  @override
  bool shouldRepaint(covariant _WechatGlyphPainter old) => old.color != color;
}

/// 加密货币交易所几何双菱形微标（24×24 逻辑网格）。
class _ExchangeGlyphPainter extends CustomPainter {
  const _ExchangeGlyphPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final p = _strokePaint(color, s);

    final outer = Path()
      ..moveTo(12 * s, 3.5 * s)
      ..lineTo(20.5 * s, 12 * s)
      ..lineTo(12 * s, 20.5 * s)
      ..lineTo(3.5 * s, 12 * s)
      ..close();
    canvas.drawPath(outer, p);

    final inner = Path()
      ..moveTo(12 * s, 8.2 * s)
      ..lineTo(15.8 * s, 12 * s)
      ..lineTo(12 * s, 15.8 * s)
      ..lineTo(8.2 * s, 12 * s)
      ..close();
    canvas.drawPath(inner, p);
  }

  @override
  bool shouldRepaint(covariant _ExchangeGlyphPainter old) => old.color != color;
}

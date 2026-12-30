// 洞见账方向 C 账户渠道专属矢量图标与圆角语义徽标（与 Web / 原生浮卡 100% 同源）。
import 'package:material_ui/material_ui.dart';

import '../theme/optical_theme.dart';
import 'category_glyph_registry.dart';
import 'optical_glyph_painter.dart';

/// 账户渠道方向 C 纯矢量图标组件（适用于 ChoiceChip / 紧凑行内标签）。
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
    final spec = kAccountGlyphs[accountType] ?? kAccountGlyphs['wallet']!;
    return OpticalVectorGlyph(
      spec: spec,
      color: ink,
      size: size,
      strokeWidth: 1.85,
    );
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
        size: size * 0.56,
        color: tone,
      ),
    );
  }
}

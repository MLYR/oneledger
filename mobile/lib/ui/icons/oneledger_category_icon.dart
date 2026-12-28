// 记账分类图标映射与统一圆角徽标组件（与 Web CategoryIcon 18 项键位 100% 对齐）。
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/optical_theme.dart';

/// 将后端 `category.icon` 键映射为统一的 `LucideIcons` 图标数据。
IconData categoryIconData(String? iconKey, {String txType = 'expense'}) {
  if (txType == 'transfer') return LucideIcons.arrowLeftRight;
  final key = (iconKey ?? '').trim().toLowerCase();
  return switch (key) {
    'fork-spoon' => LucideIcons.utensils,
    'subway' => LucideIcons.trainFront,
    'shopping' => LucideIcons.shoppingBag,
    'home' => LucideIcons.house,
    'game-ps' => LucideIcons.gamepad2,
    'hospital' => LucideIcons.heartPulse,
    'book-open' => LucideIcons.bookOpen,
    'gift' => LucideIcons.gift,
    'wallet' => LucideIcons.wallet,
    'briefcase' => LucideIcons.briefcase,
    'chart-line' => LucideIcons.trendingUp,
    'coins' => LucideIcons.coins,
    'coffee' => LucideIcons.coffee,
    'car' => LucideIcons.car,
    'shirt' => LucideIcons.shirt,
    'smartphone' => LucideIcons.smartphone,
    'paw' => LucideIcons.pawPrint,
    'plane' => LucideIcons.plane,
    _ => txType == 'income'
        ? LucideIcons.arrowDownLeft
        : LucideIcons.receiptText,
  };
}

/// 按分类语义键与亮暗模式返回高辨识度的柔和图标色（避免与投资涨跌色语义耦合）。
Color categoryAccentColor(
  OpticalThemeData theme,
  String? iconKey, {
  String txType = 'expense',
}) {
  if (txType == 'transfer') return theme.primaryOnSurface;
  if (txType == 'income') return theme.finance.income;

  final dark = theme.isDark;
  final key = (iconKey ?? '').trim().toLowerCase();
  return switch (key) {
    'fork-spoon' || 'coffee' =>
      dark ? const Color(0xFFFBBF77) : const Color(0xFFC2590A),
    'subway' || 'car' || 'plane' =>
      dark ? const Color(0xFF72DCE6) : const Color(0xFF0E7490),
    'shopping' || 'shirt' =>
      dark ? const Color(0xFFC49BFF) : const Color(0xFF7C3AED),
    'home' =>
      dark ? const Color(0xFF6EE7B7) : const Color(0xFF0F766E),
    'game-ps' || 'paw' =>
      dark ? const Color(0xFFF9A8D4) : const Color(0xFFBE185D),
    'hospital' =>
      dark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626),
    'book-open' || 'smartphone' =>
      dark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
    'gift' =>
      dark ? const Color(0xFFFDE047) : const Color(0xFFB45309),
    'wallet' || 'briefcase' || 'chart-line' => theme.finance.income,
    _ => theme.primaryOnSurface,
  };
}

/// 记账分类 / 流水行统一圆角图标徽标。
class CategoryIconBadge extends StatelessWidget {
  const CategoryIconBadge({
    super.key,
    this.iconKey,
    this.txType = 'expense',
    this.size = 34,
    this.borderRadius = 10,
  });

  final String? iconKey;
  final String txType;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final icon = categoryIconData(iconKey, txType: txType);
    final tone = categoryAccentColor(theme, iconKey, txType: txType);

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: theme.isDark ? 0.16 : 0.11),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: tone.withValues(alpha: theme.isDark ? 0.28 : 0.20),
          width: 0.75,
        ),
      ),
      child: Icon(icon, size: size * 0.48, color: tone),
    );
  }
}

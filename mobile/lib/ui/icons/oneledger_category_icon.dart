// 洞见账方向 C 记账分类图标映射与统一圆角徽标组件（50 枚与 Web / 原生浮卡 100% 同源）。
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/optical_theme.dart';
import 'category_glyph_registry.dart';
import 'optical_glyph_painter.dart';

export 'category_glyph_registry.dart' show inferCategoryIconKey, kCategoryGlyphs;

/// 保留 Lucide 键位映射以兼容旧单测与纯 IconData 调用点。
IconData categoryIconData(String? iconKey, {String txType = 'expense'}) {
  if (txType == 'transfer') return LucideIcons.arrowLeftRight;
  final key = (iconKey ?? '').trim().toLowerCase();
  return switch (key) {
    'fork-spoon' || 'dining' || 'feast' => LucideIcons.utensils,
    'breakfast' => LucideIcons.eggFried,
    'groceries' => LucideIcons.shoppingBasket,
    'fruit' => LucideIcons.apple,
    'subway' || 'bus' => LucideIcons.trainFront,
    'car' => LucideIcons.car,
    'fuel' => LucideIcons.fuel,
    'plane' => LucideIcons.plane,
    'shopping' || 'daily' => LucideIcons.shoppingBag,
    'shirt' => LucideIcons.shirt,
    'smartphone' => LucideIcons.smartphone,
    'smoke' => LucideIcons.cigarette,
    'snack' => LucideIcons.cupSoda,
    'home' || 'rent' => LucideIcons.house,
    'utilities' => LucideIcons.zap,
    'telecom' => LucideIcons.wifi,
    'haircut' => LucideIcons.scissors,
    'game-ps' || 'esports' => LucideIcons.gamepad2,
    'media' => LucideIcons.clapperboard,
    'travel' => LucideIcons.luggage,
    'sport' => LucideIcons.dumbbell,
    'hospital' || 'medicine' => LucideIcons.heartPulse,
    'insurance' => LucideIcons.shieldCheck,
    'book-open' || 'course' => LucideIcons.bookOpen,
    'software' => LucideIcons.appWindow,
    'gift' || 'red-packet' || 'treat' => LucideIcons.gift,
    'wallet' || 'salary' => LucideIcons.wallet,
    'briefcase' || 'freelance' || 'creator' => LucideIcons.briefcase,
    'chart-line' || 'dividend' || 'fund-yield' => LucideIcons.trendingUp,
    'coins' || 'bonus' || 'interest' || 'refund' => LucideIcons.coins,
    'coffee' => LucideIcons.coffee,
    'paw' => LucideIcons.pawPrint,
    _ => txType == 'income'
        ? LucideIcons.arrowDownLeft
        : LucideIcons.receiptText,
  };
}

/// 按分类语义键与亮暗模式返回高辨识度的柔和图标色（与投资涨跌色解耦）。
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
    'fork-spoon' || 'breakfast' || 'dining' || 'coffee' || 'groceries' ||
    'fruit' || 'feast' =>
      dark ? const Color(0xFFFBBF77) : const Color(0xFFC2590A),
    'subway' || 'bus' || 'car' || 'fuel' || 'plane' =>
      dark ? const Color(0xFF72DCE6) : const Color(0xFF0E7490),
    'shopping' || 'daily' || 'shirt' || 'smartphone' || 'smoke' || 'snack' =>
      dark ? const Color(0xFFC49BFF) : const Color(0xFF7C3AED),
    'home' || 'rent' || 'utilities' || 'telecom' || 'haircut' =>
      dark ? const Color(0xFF6EE7B7) : const Color(0xFF0F766E),
    'game-ps' || 'media' || 'travel' || 'sport' || 'esports' || 'paw' =>
      dark ? const Color(0xFFF9A8D4) : const Color(0xFFBE185D),
    'hospital' || 'medicine' || 'insurance' =>
      dark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626),
    'book-open' || 'course' || 'software' =>
      dark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
    'gift' || 'red-packet' || 'treat' =>
      dark ? const Color(0xFFFDE047) : const Color(0xFFB45309),
    'wallet' || 'briefcase' || 'chart-line' || 'salary' || 'bonus' ||
    'freelance' || 'creator' || 'dividend' || 'fund-yield' || 'interest' ||
    'refund' => theme.finance.income,
    _ => theme.primaryOnSurface,
  };
}

/// 洞见账方向 C 记账分类 / 流水行统一圆角图标徽标。
class CategoryIconBadge extends StatelessWidget {
  const CategoryIconBadge({
    super.key,
    this.iconKey,
    this.categoryName,
    this.txType = 'expense',
    this.size = 34,
    this.borderRadius = 10,
  });

  final String? iconKey;
  final String? categoryName;
  final String txType;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final resolvedKey = inferCategoryIconKey(
      iconKey,
      name: categoryName,
      txType: txType,
    );
    final spec = txType == 'transfer'
        ? kTransferGlyph
        : (kCategoryGlyphs[resolvedKey] ??
            (txType == 'income' ? kIncomeFallbackGlyph : kCategoryGlyphs['coins']!));
    final tone = categoryAccentColor(theme, resolvedKey, txType: txType);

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
      child: OpticalVectorGlyph(
        spec: spec,
        color: tone,
        size: size * 0.56,
        strokeWidth: 1.85,
      ),
    );
  }
}

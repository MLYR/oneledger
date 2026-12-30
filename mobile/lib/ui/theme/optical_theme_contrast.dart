// 卡片表面透明度与前景色 WCAG 2.2 AA 对比度极值测算工具。
import 'package:material_ui/material_ui.dart';

import 'optical_color_math.dart';

/// 卡片表面与前景色 WCAG 2.2 AA 对比度计算助手。
class OpticalThemeContrast {
  const OpticalThemeContrast._();

  /// 计算实际生效的壁纸遮罩透明度：暗色线性映射；浅色非零时适当抬升薄雾基线托亮暗区。
  static double effectiveBackdropScrimAlpha({
    required int backdropScrimAlpha,
    required bool isDark,
  }) {
    final raw = (backdropScrimAlpha / 255.0).clamp(0.0, 1.0);
    if (isDark || raw <= 0.001) return raw;
    // 默认 25% -> 46%，保留壁纸通透感的同时托亮深色发丝/阴影，0%..100% 仍严格单调。
    return (0.28 + raw * 0.72).clamp(0.0, 1.0);
  }

  /// 浅色主题主色前景对比度下限（叠壁纸时再提一档，防止薄荷青等强调色发灰发淡）。
  static double primaryInkMinimum({
    required bool isDark,
    required bool hasWallpaper,
  }) =>
      isDark ? 4.5 : (hasWallpaper ? 7.5 : 6.2);

  /// 解析全局次级文字色：暗色维持原口径；浅色显著收紧炭灰，叠壁纸或低不透明度时再向纯黑加深。
  static Color resolveTextDim({
    required Color preferred,
    required Color surface,
    required Color surfaceRaised,
    required bool isDark,
    required bool hasWallpaper,
    required int surfaceOpacityPercent,
  }) {
    if (isDark) {
      var dim = legibleOn(preferred, surface, minimum: 6.1, toward: Colors.white);
      if (contrastRatio(dim, surfaceRaised) < 5.9) {
        dim = legibleOn(dim, surfaceRaised, minimum: 5.9, toward: Colors.white);
        if (contrastRatio(dim, surface) < 4.5) {
          dim = legibleOn(dim, surface, minimum: 4.5, toward: Colors.white);
        }
      }
      return dim;
    }
    final minContrast =
        hasWallpaper ? 11.5 : (surfaceOpacityPercent < 60 ? 10.0 : 8.5);
    var dim = legibleOn(
      preferred,
      surface,
      minimum: minContrast,
      toward: Colors.black,
    );
    if (contrastRatio(dim, surfaceRaised) < minContrast) {
      dim = legibleOn(
        dim,
        surfaceRaised,
        minimum: minContrast,
        toward: Colors.black,
      );
    }
    return dim;
  }

  static List<Color> underPlates({
    required Color background,
    required Color fieldStart,
    required Color fieldEnd,
    required Color fieldLight,
    required bool artwork,
    required bool isDark,
    required bool pureBlack,
    required Color scrim,
  }) =>
      <Color>[
        background,
        if (!pureBlack) ...[fieldStart, fieldEnd, fieldLight],
        // 叠加壁纸时将有效遮罩后的极端底色纳入对比度测算（浅色防暗区，暗色防亮区）。
        if (artwork)
          Color.alphaBlend(
            scrim,
            isDark ? Colors.white : const Color(0xFF282828),
          ),
      ];

  static Color computeCardSurface({
    required Color background,
    required Color surface,
    required Color text,
    required Color textDim,
    required Color fieldStart,
    required Color fieldEnd,
    required Color fieldLight,
    required int surfaceOpacityPercent,
    required int backdropScrimAlpha,
    required bool isDark,
    required bool pureBlack,
    required bool hasBackdropArtwork,
  }) {
    final alpha = (surfaceOpacityPercent / 100.0).clamp(0.0, 1.0);
    return alpha >= 0.995 ? surface : surface.withValues(alpha: alpha);
  }

  /// 校验指定玻璃透明度叠在底色/卡片上后，主文字与次文字是否仍满足 >= 4.5 对比度。
  static bool supportsTranslucentGlass({
    required double glassAlpha,
    required Color background,
    required Color surface,
    required Color surfaceFloating,
    required Color text,
    required Color textDim,
    required int surfaceOpacityPercent,
    required int backdropScrimAlpha,
    required bool hasWallpaper,
  }) {
    final plates = <Color>[background, surface];
    final fill = surfaceFloating.withValues(alpha: glassAlpha);
    for (final under in plates) {
      final comp = Color.alphaBlend(fill, under);
      if (contrastRatio(text, comp) < 4.5 ||
          contrastRatio(textDim, comp) < 4.5) {
        return false;
      }
    }
    return true;
  }

  /// 枚举背景光场极值并叠加半透明填充（及焦点高亮），返回最不利于阅读的合成底色。
  static Color resolveWorstPlate({
    required Color background,
    required Color fieldStart,
    required Color fieldEnd,
    required Color fieldLight,
    required Color fill,
    required Color signal,
    required int backdropScrimAlpha,
    required bool isDark,
    required bool pureBlack,
    required bool artwork,
    required bool hero,
  }) {
    final scrim = background.withValues(
      alpha: effectiveBackdropScrimAlpha(
        backdropScrimAlpha: backdropScrimAlpha,
        isDark: isDark,
      ),
    );
    final bases = underPlates(
      background: background,
      fieldStart: fieldStart,
      fieldEnd: fieldEnd,
      fieldLight: fieldLight,
      artwork: artwork,
      isDark: isDark,
      pureBlack: pureBlack,
      scrim: scrim,
    );
    final hl = Color.alphaBlend(
      signal.withValues(alpha: isDark ? .10 : .07),
      fill,
    );
    final all = <Color>[
      for (final b in bases) Color.alphaBlend(fill, b),
      if (hero)
        for (final b in bases) Color.alphaBlend(hl, Color.alphaBlend(fill, b)),
    ];
    return all.reduce(
      (a, b) => isDark
          ? (a.computeLuminance() >= b.computeLuminance() ? a : b)
          : (a.computeLuminance() <= b.computeLuminance() ? a : b),
    );
  }

  static Color legibleOn(
    Color preferred,
    Color opaquePlate, {
    double minimum = 4.5,
    Color? toward,
  }) =>
      Color(
        OpticalColorMath.readableArgb(
          preferred.toARGB32(),
          opaquePlate.toARGB32(),
          minimum: minimum,
          forceTargetArgb: toward?.toARGB32(),
        ),
      );

  static double contrastRatio(Color fg, Color bg) =>
      OpticalColorMath.contrastArgb(fg.toARGB32(), bg.toARGB32());
}

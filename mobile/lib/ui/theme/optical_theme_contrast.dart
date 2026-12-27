// 卡片表面透明度与前景色 WCAG 2.2 AA 对比度极值测算工具。
import 'package:material_ui/material_ui.dart';

import 'optical_color_math.dart';

/// 卡片表面与前景色 WCAG 2.2 AA 对比度计算助手。
class OpticalThemeContrast {
  const OpticalThemeContrast._();

  static List<Color> underPlates({
    required Color background,
    required Color fieldStart,
    required Color fieldEnd,
    required Color fieldLight,
    required bool artwork,
    required bool pureBlack,
    required Color scrim,
  }) =>
      <Color>[
        background,
        if (!pureBlack) ...[fieldStart, fieldEnd, fieldLight],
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
      alpha: (backdropScrimAlpha / 255.0).clamp(0.0, 1.0),
    );
    final bases = underPlates(
      background: background,
      fieldStart: fieldStart,
      fieldEnd: fieldEnd,
      fieldLight: fieldLight,
      artwork: artwork,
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
  }) =>
      Color(
        OpticalColorMath.readableArgb(
          preferred.toARGB32(),
          opaquePlate.toARGB32(),
          minimum: minimum,
        ),
      );

  static double contrastRatio(Color fg, Color bg) =>
      OpticalColorMath.contrastArgb(fg.toARGB32(), bg.toARGB32());
}

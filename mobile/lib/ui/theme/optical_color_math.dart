// sRGB 线性化、WCAG 对比度计算与 CIE L* 明度映射工具。
import 'dart:math' as math;

/// 纯色空间感知计算工具（sRGB 线性化、WCAG 对比度、CIE L* 色阶映射）。
class OpticalColorMath {
  const OpticalColorMath._();

  static int blendArgb(int first, int second, double fraction) {
    final f = fraction.clamp(0.0, 1.0);
    int ch(int shift) {
      final a = (first >> shift) & 0xFF;
      final b = (second >> shift) & 0xFF;
      return ((a * (1.0 - f)) + (b * f) + 0.5).toInt().clamp(0, 255);
    }

    return (ch(24) << 24) | (ch(16) << 16) | (ch(8) << 8) | ch(0);
  }

  static final _linear = List<double>.generate(256, (byte) {
    final c = byte / 255.0;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }, growable: false);

  static double luminanceArgb(int argb) =>
      0.2126 * _linear[(argb >> 16) & 0xFF] +
      0.7152 * _linear[(argb >> 8) & 0xFF] +
      0.0722 * _linear[argb & 0xFF];

  static double contrastArgb(int first, int second) {
    final a = luminanceArgb(first);
    final b = luminanceArgb(second);
    final lighter = a > b ? a : b;
    final darker = a > b ? b : a;
    return (lighter + 0.05) / (darker + 0.05);
  }

  static int onColorArgb(int background) =>
      contrastArgb(0xFF000000, background) >=
          contrastArgb(0xFFFFFFFF, background)
      ? 0xFF000000
      : 0xFFFFFFFF;

  /// 将前景色逐步向指定或自动选定的黑/白端点混色（最多 20 步），直至满足 [minimum] WCAG 对比度。
  static int readableArgb(
    int foreground,
    int background, {
    double minimum = 4.5,
    int? forceTargetArgb,
  }) {
    final opaque = foreground | 0xFF000000;
    if (contrastArgb(opaque, background) >= minimum) return opaque;
    final target = forceTargetArgb ?? onColorArgb(background);
    for (var step = 1; step <= 20; step++) {
      final candidate = blendArgb(opaque, target, step / 20.0);
      if (contrastArgb(candidate, background) >= minimum) return candidate;
    }
    return target;
  }

  static double cieLightness(int argb) {
    final lum = luminanceArgb(argb);
    if (lum <= 216.0 / 24389.0) {
      return lum * (24389.0 / 27.0);
    }
    return 116.0 * math.pow(lum, 1.0 / 3.0) - 16.0;
  }

  /// 通过 12 轮二分混色将颜色明度收敛至目标 CIE L* [tone]。
  static int withTone(int argb, double tone) {
    final source = argb | 0xFF000000;
    final currentLum = luminanceArgb(source);
    final targetLum = tone <= 8.0
        ? tone * (27.0 / 24389.0)
        : math.pow((tone + 16.0) / 116.0, 3.0).toDouble();
    if (currentLum == targetLum) return source;
    final lighten = targetLum > currentLum;
    final endpoint = lighten ? 0xFFFFFFFF : 0xFF000000;
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 12; i++) {
      final mid = (low + high) / 2.0;
      final candidate = blendArgb(source, endpoint, mid);
      final candidateLum = luminanceArgb(candidate);
      if ((candidateLum < targetLum) == lighten) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final lowColor = blendArgb(source, endpoint, low);
    final highColor = blendArgb(source, endpoint, high);
    return (luminanceArgb(lowColor) - targetLum).abs() <=
            (luminanceArgb(highColor) - targetLum).abs()
        ? lowColor
        : highColor;
  }

  /// 基于 CIE L* 计算多层玻璃表面色阶，保证浅/深/OLED 纯黑下层次清晰。
  static ({
    int background,
    int surface,
    int surfaceRaised,
    int surfaceHigh,
    int surfaceFloating,
  })
  resolveSurfaceRamp({
    required int backgroundArgb,
    required int surfaceArgb,
    required bool isDark,
    required bool pureBlack,
    required bool isCustom,
  }) {
    if (pureBlack && isDark) {
      return (
        background: 0xFF000000,
        surface: 0xFF0B0B0C,
        surfaceRaised: 0xFF131315,
        surfaceHigh: 0xFF1C1C1F,
        surfaceFloating: 0xFF1A1A1C,
      );
    }
    if (isCustom) {
      final cardTone = cieLightness(surfaceArgb);
      final step = isDark ? 6.0 : 4.0;
      final preferred = isDark ? step : -step;
      final insetTone = cardTone + 2.0 * preferred;
      final signed = (insetTone >= 0.0 && insetTone <= 100.0)
          ? preferred
          : -preferred;
      final block = withTone(surfaceArgb, cardTone + signed);
      return (
        background: backgroundArgb,
        surface: surfaceArgb,
        surfaceRaised: block,
        surfaceHigh: withTone(surfaceArgb, cardTone + 2.0 * signed),
        surfaceFloating: block,
      );
    }
    if (isDark) {
      final pageTone = math.min(cieLightness(backgroundArgb), 12.0);
      final cardTone = pageTone + 9.0;
      final blockTone = cardTone + 6.0;
      final block = withTone(surfaceArgb, blockTone);
      return (
        background: withTone(backgroundArgb, pageTone),
        surface: withTone(surfaceArgb, cardTone),
        surfaceRaised: block,
        surfaceHigh: withTone(surfaceArgb, blockTone + 6.0),
        surfaceFloating: block,
      );
    }
    final cardTone = cieLightness(surfaceArgb);
    return (
      background: backgroundArgb,
      surface: surfaceArgb,
      surfaceRaised: withTone(surfaceArgb, math.max(cardTone - 3.5, 0.0)),
      surfaceHigh: withTone(surfaceArgb, math.max(cardTone - 7.0, 0.0)),
      surfaceFloating: withTone(surfaceArgb, math.max(cardTone - 2.0, 0.0)),
    );
  }
}

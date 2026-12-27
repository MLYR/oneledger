// 光学玻璃主题数据模型与派生色彩计算（已与金融涨跌语义色解耦）。
import 'package:material_ui/material_ui.dart';

import 'financial_colors.dart';
import 'optical_color_math.dart';
import 'optical_theme_contrast.dart';
import 'theme_catalog.dart';

/// OneLedger 光学玻璃色彩与表面 Token（已与金融涨跌语义色彻底解耦）。
@immutable
class OpticalThemeData {
  OpticalThemeData({
    required this.themeId,
    required this.preset,
    required this.isDark,
    required this.pureBlack,
    required this.background,
    required this.surface,
    required this.surfaceLow,
    required this.surfaceRaised,
    required this.surfaceFloating,
    required this.primary,
    required this.primaryContainer,
    required this.onPrimary,
    required this.accent,
    required this.telemetryGlowSeed,
    required this.text,
    required this.textDim,
    required this.divider,
    required this.rimHighlight,
    required this.rimBorder,
    required this.focusRing,
    required this.statusRunning,
    required this.statusBusy,
    required this.statusIdle,
    required this.statusError,
    required this.cornerRadius,
    required this.cardCornerRadius,
    required this.surfaceOpacityPercent,
    required this.backdropScrimAlpha,
    required this.backgroundUri,
    required this.backgroundFilePath,
    required this.fontFamily,
    required this.finance,
    this.breathingRim = false,
    this.reduceMotion = false,
  });

  factory OpticalThemeData.fromPreset(
    ThemePresetData preset, {
    bool pureBlack = false,
    int? customAccentArgb,
    int? telemetryGlowArgb,
    int surfaceOpacityPercent =
        ThemeStudioConstants.defaultSurfaceOpacityPercent,
    int cornerRadiusDp = 18,
    String fontChoice = 'system',
    String? backgroundUri,
    String? backgroundFilePath,
    int backdropScrimAlpha = ThemeStudioConstants.defaultScrimAlpha,
    PnlColorScheme pnlScheme = PnlColorScheme.cn,
    bool breathingRim = false,
    bool reduceMotion = false,
  }) {
    final normalizedId =
        OneLedgerThemeCatalog.migratedId(preset.id) ?? preset.id;
    final isDark = preset.isDark;
    final effectivePureBlack = pureBlack && isDark;
    final effectivePrimaryArgb = customAccentArgb ?? preset.primaryArgb;
    final effectiveAccentArgb = customAccentArgb ?? preset.accentArgb;
    final ramp = OpticalColorMath.resolveSurfaceRamp(
      backgroundArgb: preset.backgroundArgb,
      surfaceArgb: preset.surfaceArgb,
      isDark: isDark,
      pureBlack: effectivePureBlack,
      isCustom: false,
    );

    final bg =
        effectivePureBlack ? const Color(0xFF000000) : Color(ramp.background);
    final surface =
        effectivePureBlack ? const Color(0xFF0B0B0C) : Color(ramp.surface);
    final surfaceRaised = effectivePureBlack
        ? const Color(0xFF131315)
        : Color(ramp.surfaceRaised);
    final surfaceLow = Color(
      OpticalColorMath.blendArgb(bg.toARGB32(), surface.toARGB32(), 0.5),
    );
    final surfaceFloating = effectivePureBlack
        ? const Color(0xFF1A1A1C)
        : isDark
            ? Color.alphaBlend(
                Colors.white.withValues(alpha: 0.04),
                surfaceRaised,
              )
            : Color.alphaBlend(
                Color(effectivePrimaryArgb).withValues(alpha: 0.04),
                surface,
              );
    final primary = Color(effectivePrimaryArgb);
    final accent = Color(effectiveAccentArgb);
    final primaryContainer = Color(
      OpticalColorMath.blendArgb(
        surface.toARGB32(),
        primary.toARGB32(),
        isDark ? 0.22 : 0.14,
      ),
    );
    final text = legibleOn(Color(preset.textArgb), surface, minimum: 7.0);
    var textDim = legibleOn(
      Color(preset.textDimArgb),
      surface,
      minimum: isDark ? 6.1 : 5.65,
    );
    if (contrastRatio(textDim, surfaceRaised) < 5.9) {
      textDim = legibleOn(textDim, surfaceRaised, minimum: 5.9);
      if (contrastRatio(textDim, surface) < 4.5) {
        textDim = legibleOn(textDim, surface, minimum: 4.5);
      }
    }
    var focusRing = legibleOn(primary, surfaceFloating, minimum: 3.0);
    if (contrastRatio(focusRing, surface) < 3.0) {
      focusRing = legibleOn(focusRing, surface, minimum: 3.0);
    }

    final radius = cornerRadiusDp.clamp(8, 24).toDouble();
    return OpticalThemeData(
      themeId: normalizedId,
      preset: preset,
      isDark: isDark,
      pureBlack: effectivePureBlack,
      background: bg,
      surface: surface,
      surfaceLow: surfaceLow,
      surfaceRaised: surfaceRaised,
      surfaceFloating: surfaceFloating,
      primary: primary,
      primaryContainer: primaryContainer,
      onPrimary: Color(OpticalColorMath.onColorArgb(primary.toARGB32())),
      accent: accent,
      telemetryGlowSeed: Color(telemetryGlowArgb ?? effectiveAccentArgb),
      text: text,
      textDim: textDim,
      divider: text.withValues(alpha: isDark ? 0.12 : 0.10),
      rimHighlight: isDark
          ? Colors.white.withValues(alpha: effectivePureBlack ? 0.20 : 0.16)
          : Colors.white.withValues(alpha: 0.85),
      rimBorder: isDark
          ? Colors.white.withValues(alpha: effectivePureBlack ? 0.13 : 0.10)
          : text.withValues(alpha: 0.10),
      focusRing: focusRing,
      statusRunning: legibleOn(
        Color(isDark ? 0xFF37F65B : 0xFF087841),
        surface,
      ),
      statusBusy: legibleOn(
        Color(isDark ? 0xFFFFC454 : 0xFF985313),
        surface,
      ),
      statusIdle: textDim,
      statusError: legibleOn(
        Color(isDark ? 0xFFFFB4AB : 0xFFA91617),
        surface,
      ),
      cornerRadius: radius,
      cardCornerRadius: radius,
      surfaceOpacityPercent: surfaceOpacityPercent.clamp(
        ThemeStudioConstants.minSurfaceOpacityPercent,
        ThemeStudioConstants.maxSurfaceOpacityPercent,
      ),
      backdropScrimAlpha: backdropScrimAlpha.clamp(0, 255),
      backgroundUri: backgroundUri,
      backgroundFilePath: backgroundFilePath,
      fontFamily: fontChoice == 'mono' ? 'JetBrains Mono' : null,
      finance: FinancialSemanticColors.resolve(
        isDark: isDark,
        scheme: pnlScheme,
      ),
      breathingRim: breathingRim,
      reduceMotion: reduceMotion,
    );
  }

  factory OpticalThemeData.darkDefault() =>
      OpticalThemeData.fromPreset(OneLedgerThemeCatalog.flagshipDark);
  factory OpticalThemeData.oledDefault() => OpticalThemeData.fromPreset(
        OneLedgerThemeCatalog.flagshipDark,
        pureBlack: true,
      );
  factory OpticalThemeData.lightDefault() =>
      OpticalThemeData.fromPreset(OneLedgerThemeCatalog.flagshipLight);

  final String themeId;
  final ThemePresetData preset;
  final bool isDark;
  final bool pureBlack;
  final Color background, surface, surfaceLow, surfaceRaised, surfaceFloating;
  final Color primary, primaryContainer, onPrimary, accent, telemetryGlowSeed;
  final Color text, textDim, divider, rimHighlight, rimBorder, focusRing;
  final Color statusRunning, statusBusy, statusIdle, statusError;
  final double cornerRadius, cardCornerRadius;
  final int surfaceOpacityPercent, backdropScrimAlpha;
  final String? backgroundUri, backgroundFilePath, fontFamily;
  final FinancialSemanticColors finance;
  final bool breathingRim, reduceMotion;

  static const uiLocale = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hans',
    countryCode: 'CN',
  );

  late final Color telemetryGlow = legibleOn(
    telemetryGlowSeed,
    isDark ? surfaceRaised : surfaceLow,
    minimum: 3.0,
  );
  // 生成背景光场三锚点色并约束在可读对比度区间内。
  late final Color fieldStart = pureBlack
      ? background
      : Color.lerp(background, isDark ? Colors.black : Colors.white, .94)!;
  late final Color fieldEnd = _field(primary, 4, isDark ? .12 : .13);
  late final Color fieldLight = _field(primary, -5, isDark ? .26 : .24);
  late final Color _fieldLimit = [background, fieldStart, fieldEnd, fieldLight]
      .reduce(
        (a, b) =>
            (a.computeLuminance() > b.computeLuminance()) == isDark ? a : b,
      );

  Color _field(Color seed, double turn, double amount) {
    if (pureBlack) return background;
    final hsl = HSLColor.fromColor(seed);
    final tone = hsl
        .withHue((hsl.hue + turn) % 360)
        .withSaturation((hsl.saturation * 1.45).clamp(0.0, .72))
        .toColor();
    for (var step = 8; step > 0; step--) {
      final color = Color.lerp(background, tone, amount * step * .125)!;
      if (contrastRatio(text, color) >= 7 &&
          contrastRatio(textDim, color) >= 4.55) {
        return color;
      }
    }
    return background;
  }

  final Map<int, Color> _canvasInkCache = <int, Color>{};
  Color canvasInk(Color preferred) => _canvasInkCache.putIfAbsent(
        preferred.toARGB32(),
        () => legibleOn(preferred, _fieldLimit),
      );

  // 按当前饱和度与明暗模式提纯主信号色，用于按钮与高亮焦点。
  late final Color signal = _resolveSignal();
  Color _resolveSignal() {
    final hsl = HSLColor.fromColor(primary);
    if (hsl.saturation < .045) return primary;
    return hsl
        .withSaturation((hsl.saturation * 1.25 + .06).clamp(0.0, .86))
        .withLightness(isDark ? .72 : .40)
        .toColor();
  }

  late final Color activeFill = Color.lerp(
    isDark ? background : surfaceRaised,
    signal,
    isDark ? .20 : .19,
  )!;
  late final Color activeInk = legibleOn(signal, activeFill, minimum: 5.0);
  late final Color signalInk =
      Color(OpticalColorMath.onColorArgb(signal.toARGB32()));
  late final Color glassBody = Color.lerp(
    surface,
    isDark ? Color.lerp(background, Colors.black, .44)! : Colors.white,
    isDark ? .72 : .64,
  )!;
  // 结合玻璃底色与用户不透明度设置合成焦点卡片半透明覆盖层。
  late final Color featureFill = _resolveFeatureFill();
  Color _resolveFeatureFill() {
    final alpha = (surfaceOpacityPercent / 100.0).clamp(0.0, 1.0);
    return glassBody.withValues(alpha: alpha);
  }

  late final Color frostFill = featureFill.withValues(
    alpha: (featureFill.a + 0.12).clamp(0.0, 1.0),
  );
  late final Color grip = Color.lerp(bubble, signal, isDark ? .055 : .035)!;
  late final Color gripInk = legibleOn(text, grip, minimum: 6.5);
  late final Color bubble = Color.lerp(
    surfaceRaised,
    isDark ? primary : Colors.white,
    isDark ? .035 : .54,
  )!;
  late final Color bubbleInk = legibleOn(text, bubble);
  late final Color bubbleAccent = legibleOn(primary, bubble);
  late final Color tonalAction = Color.lerp(bubble, signal, .12)!;
  late final Color tonalInk = legibleOn(primary, tonalAction, minimum: 5.6);
  late final Color primaryOnContainer =
      legibleOn(primary, primaryContainer, minimum: 5.5);
  late final Color primaryOnSurface = legibleOn(primary, surface);
  late final Color primaryOnRaised = legibleOn(primary, surfaceRaised);
  late final Color controlBorder = legibleOn(textDim, surface, minimum: 3.0);

  bool get hasWallpaper =>
      (backgroundFilePath != null && backgroundFilePath!.isNotEmpty) ||
      (backgroundUri != null && backgroundUri!.isNotEmpty);

  late final Color _cardSurfaceSolid = _cardSurface(artwork: false);
  late final Color _cardSurfaceArtwork = _cardSurface(artwork: true);

  Color _cardSurface({required bool artwork}) =>
      OpticalThemeContrast.computeCardSurface(
        background: background,
        surface: surface,
        text: text,
        textDim: textDim,
        fieldStart: fieldStart,
        fieldEnd: fieldEnd,
        fieldLight: fieldLight,
        surfaceOpacityPercent: surfaceOpacityPercent,
        backdropScrimAlpha: backdropScrimAlpha,
        isDark: isDark,
        pureBlack: pureBlack,
        hasBackdropArtwork: artwork,
      );

  Color effectiveCardSurface({bool hasBackdropArtwork = false}) =>
      hasBackdropArtwork ? _cardSurfaceArtwork : _cardSurfaceSolid;

  final Map<double, bool> _translucentCache = <double, bool>{};
  bool supportsTranslucentGlass({required double glassAlpha}) =>
      _translucentCache.putIfAbsent(
        glassAlpha,
        () => OpticalThemeContrast.supportsTranslucentGlass(
          glassAlpha: glassAlpha,
          background: background,
          surface: surface,
          surfaceFloating: surfaceFloating,
          text: text,
          textDim: textDim,
          surfaceOpacityPercent: surfaceOpacityPercent,
          backdropScrimAlpha: backdropScrimAlpha,
          hasWallpaper: hasWallpaper,
        ),
      );

  final Map<(int, int), Color> _cardInkCache = <(int, int), Color>{};
  final Map<int, Color> _cardWorstCache = <int, Color>{};

  // 以 5 位布尔掩码缓存不同合成路径的最差底色与可读前景色。
  Color cardInk(
    Color preferred, {
    required bool plain,
    required bool art,
    required bool hero,
    required bool plates,
    required bool frosted,
  }) {
    final flags = (plain ? 1 : 0) |
        (art ? 2 : 0) |
        (hero ? 4 : 0) |
        (plates ? 8 : 0) |
        (frosted ? 16 : 0);
    return _cardInkCache.putIfAbsent((preferred.toARGB32(), flags), () {
      if (plain) return legibleOn(preferred, surface);
      final worst = _cardWorstCache.putIfAbsent(
        flags,
        () => OpticalThemeContrast.resolveWorstPlate(
          background: background,
          fieldStart: fieldStart,
          fieldEnd: fieldEnd,
          fieldLight: fieldLight,
          fill: hero && !art && plates
              ? (frosted ? frostFill : featureFill)
              : effectiveCardSurface(hasBackdropArtwork: art),
          signal: signal,
          backdropScrimAlpha: backdropScrimAlpha,
          isDark: isDark,
          pureBlack: pureBlack,
          artwork: art,
          hero: hero,
        ),
      );
      return legibleOn(preferred, worst);
    });
  }

  static Color legibleOn(
    Color preferred,
    Color opaquePlate, {
    double minimum = 4.5,
  }) =>
      OpticalThemeContrast.legibleOn(preferred, opaquePlate, minimum: minimum);

  static double contrastRatio(Color fg, Color bg) =>
      OpticalThemeContrast.contrastRatio(fg, bg);
}

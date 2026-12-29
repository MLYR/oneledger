// 光学主题向 `prism_ui` 与 Flutter Material 3 `ThemeData` 的映射扩展与按钮高光层。
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../motion/motion_tokens.dart';
import 'optical_theme.dart';

/// 光学主题向 `prism_ui` 与 Flutter Material 3 映射扩展。
extension OpticalThemeMaterialExt on OpticalThemeData {
  /// 金融等宽数字样式（JetBrains Mono + tabularFigures）。
  TextStyle monoStyle({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: 'JetBrains Mono',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? text,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  /// 按钮比例圆角（略小于卡片圆角，避免大圆角与紧凑高度失调）。
  double get buttonRadius => (cornerRadius - 4).clamp(10.0, 14.0);

  RoundedRectangleBorder get roundedActionShape => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(buttonRadius),
      );

  TextStyle get actionLabel => _type(text, 13.5, FontWeight.w600, 18 / 13.5);

  prism.ButtonStyle get _prismActionStyle => prism.ButtonStyle.from(
        textStyle: actionLabel,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        minimumSize: const Size(44, 42),
        shape: roundedActionShape,
      );

  /// 生成统一圆角与克制高光层的 `prism_ui` 按钮主题配置。
  prism.ButtonThemeData get prismButtons => prism.ButtonThemeData(
        icon: prism.ButtonStyle.from(
          minimumSize: const Size.square(36),
          padding: const EdgeInsets.all(6),
          shape: const CircleBorder(),
          backgroundColor: Colors.transparent,
          foregroundColor: textDim,
          disabledBackgroundColor: Colors.transparent,
        ),
        filled: prism.ButtonStyle.from(
          disabledBackgroundColor: surfaceRaised,
          backgroundBuilder: opticalRoundedButtonLayer,
        ).merge(_prismActionStyle),
        text: prism.ButtonStyle.from(
          textStyle: actionLabel,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: const Size(44, 36),
          shape: roundedActionShape,
        ),
        outlined: prism.ButtonStyle(
          side: WidgetStatePropertyAll(BorderSide(color: rimBorder, width: 0.95)),
        )
            .merge(
              prism.ButtonStyle.from(
                foregroundColor: text,
                backgroundColor: surfaceRaised.withValues(alpha: isDark ? 0.58 : 0.84),
                disabledBackgroundColor: surfaceRaised,
              ),
            )
            .merge(_prismActionStyle),
      );

  /// 映射为 `prism_ui` 控件体系使用的色彩方案与字体配置。
  prism.ThemeData get prismTheme => prism.ThemeData(
        scaffoldBackgroundColor: background, fontFamily: fontFamily,
        colorScheme: prism.ColorScheme(
          brightness: isDark ? Brightness.dark : Brightness.light,
          primary: signal, onPrimary: signalInk,
          primaryContainer: primaryContainer, onPrimaryContainer: primaryOnContainer,
          secondary: accent, onSecondary: Color(OpticalColorMath.onColorArgb(accent.toARGB32())),
          surface: surface, onSurface: text, onSurfaceVariant: textDim,
          surfaceContainerLowest: background, surfaceContainerLow: surfaceLow,
          surfaceContainer: surface, surfaceContainerHigh: surfaceRaised,
          surfaceContainerHighest: surfaceFloating, outline: controlBorder,
          error: statusError, onError: Color(OpticalColorMath.onColorArgb(statusError.toARGB32())),
          inverseSurface: text, onInverseSurface: surface,
        ),
      );

  /// 映射为 Flutter Material 3 `ThemeData`（统一圆角、输入框、SnackBar、开关与平台转场）。
  ThemeData toMaterialTheme({bool reduceMotion = false}) {
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: signal,
      onPrimary: signalInk,
      secondary: accent,
      onSecondary: Color(OpticalColorMath.onColorArgb(accent.toARGB32())),
      error: statusError,
      onError: isDark ? const Color(0xFF410E0B) : Colors.white,
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: surfaceRaised,
      onSurfaceVariant: textDim,
      outline: controlBorder,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: fontFamily,
      focusColor: focusRing.withValues(alpha: .22),
      // 正常模式保留平台原生转场（Android 预测性返回 + iOS 边缘右滑）；减少动效下退回纯淡切。
      pageTransitionsTheme: reduceMotion
          ? const PageTransitionsTheme(
              builders: <TargetPlatform, PageTransitionsBuilder>{
                TargetPlatform.android: _ReducedFadePageTransitionsBuilder(),
                TargetPlatform.iOS: _ReducedFadePageTransitionsBuilder(),
                TargetPlatform.macOS: _ReducedFadePageTransitionsBuilder(),
              },
            )
          : const PageTransitionsTheme(),
      dividerTheme: DividerThemeData(
        color: divider,
        thickness: 0.8,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceRaised,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        labelStyle: _type(textDim, 13, FontWeight.w500, 1.3),
        hintStyle: _type(textDim, 13.5, FontWeight.w400, 1.35),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: rimBorder, width: 0.9),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: rimBorder, width: 0.9),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: signal, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: statusError, width: 1.1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          borderSide: BorderSide(color: statusError, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surfaceFloating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: rimBorder, width: 0.8),
        ),
        contentTextStyle: _type(text, 13.5, FontWeight.w500, 1.35),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        showCheckmark: false,
        backgroundColor: surfaceRaised.withValues(alpha: isDark ? 0.55 : 0.80),
        selectedColor: primaryContainer,
        side: BorderSide(color: rimBorder, width: 0.85),
        labelStyle: _type(textDim, 12, FontWeight.w500, 1.2),
        secondaryLabelStyle: _type(primaryOnContainer, 12, FontWeight.w600, 1.2),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? signalInk : textDim,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? signal : surfaceRaised,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.transparent : rimBorder,
        ),
      ),
      // 默认 IconButton 收敛为透明幽灵态，避免密码框眼睛/关闭钮/行内操作变成 48dp 实心大块。
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: textDim,
          disabledForegroundColor: textDim.withValues(alpha: 0.38),
          shape: const CircleBorder(),
          minimumSize: const Size.square(36),
          padding: const EdgeInsets.all(6),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ).copyWith(
          alignment: Alignment.center,
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(color: focusRing, width: 1.8)
                : BorderSide.none,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          locale: OpticalThemeData.uiLocale,
          leadingDistribution: TextLeadingDistribution.even,
          height: 1.4,
          letterSpacing: 0,
          color: text,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: fontFamily,
          locale: OpticalThemeData.uiLocale,
          leadingDistribution: TextLeadingDistribution.even,
          letterSpacing: 0,
          color: textDim,
          fontSize: 13,
          height: 1.45,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
        shape: roundedActionShape,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          textStyle: actionLabel,
          backgroundColor: signal,
          foregroundColor: signalInk,
          disabledBackgroundColor: surfaceRaised,
          disabledForegroundColor: textDim.withValues(alpha: 0.45),
          shape: roundedActionShape,
          minimumSize: const Size(64, 42),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          animationDuration: const Duration(milliseconds: 140),
        ).copyWith(backgroundBuilder: opticalRoundedButtonLayer),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: actionLabel,
          foregroundColor: primaryOnSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular((buttonRadius - 2).clamp(8.0, 12.0)),
          ),
          minimumSize: const Size(44, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          textStyle: actionLabel,
          foregroundColor: text,
          backgroundColor: surfaceRaised.withValues(alpha: isDark ? 0.58 : 0.84),
          disabledBackgroundColor: surfaceRaised,
          shape: roundedActionShape,
          minimumSize: const Size(64, 42),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ).copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(color: focusRing, width: 1.8)
                : BorderSide(color: rimBorder, width: 0.95),
          ),
        ),
      ),
      textTheme: TextTheme(
        headlineSmall: _type(text, 22, FontWeight.w700, 1.22),
        titleLarge: _type(text, 19, FontWeight.w700, 1.26),
        titleMedium: _type(text, 15, FontWeight.w600, 1.32),
        titleSmall: _type(text, 14, FontWeight.w500, 1.40),
        bodyLarge: _type(text, 16, FontWeight.w400, 1.5),
        bodyMedium: _type(text, 14, FontWeight.w400, 1.5),
        bodySmall: _type(textDim, 12, FontWeight.w500, 1.38),
        labelLarge: _type(text, 14, FontWeight.w500, 1.32),
        labelMedium: _type(text, 12, FontWeight.w500, 1.35),
        labelSmall: _type(textDim, 11, FontWeight.w500, 1.3),
      ),
    );
  }

  TextStyle _type(Color color, double size, FontWeight weight, double height) =>
      TextStyle(
        color: color,
        locale: OpticalThemeData.uiLocale,
        fontFamily: fontFamily,
        fontSize: size,
        fontWeight: weight,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: height,
        leadingDistribution: TextLeadingDistribution.even,
        letterSpacing: 0,
      );
}

/// 应用内“减少动效”态的二级页纯淡切转场（去除位移与缩放，保留导航状态感知）。
class _ReducedFadePageTransitionsBuilder extends PageTransitionsBuilder {
  const _ReducedFadePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (OpticalMotion.tierOf(context) == OpticalMotionTier.off) return child;
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: OpticalMotion.standardCurve,
        reverseCurve: OpticalMotion.exitCurve,
      ),
      child: child,
    );
  }
}

/// 为可用按钮提供轻量弹性按压形变反馈。
Widget opticalActionLayer(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) {
  final enabled = prism.LiquidGlassScope.of(context) &&
      OpticalTheme.elasticOf(context) &&
      !states.contains(WidgetState.disabled) &&
      !states.contains(WidgetState.focused);
  return prism.ElasticPress(
    enabled: enabled,
    maxGrowth: 1.5,
    maxPull: 0,
    child: child ?? const SizedBox.shrink(),
  );
}

/// 为圆角按钮叠加克制顶部玻璃高光与细描边，避免泛白塑料感。
Widget opticalRoundedButtonLayer(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) {
  final content = child ?? const SizedBox.shrink();
  final theme = OpticalTheme.of(context);
  if (states.contains(WidgetState.disabled) ||
      states.contains(WidgetState.focused) ||
      theme.pureBlack ||
      !OpticalTheme.platesOf(context) ||
      OpticalTheme.plainSurfacesOf(context)) {
    return content;
  }
  final radius = BorderRadius.circular(theme.buttonRadius);
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: radius,
      border: Border.all(
        color: Colors.white.withValues(alpha: theme.isDark ? 0.14 : 0.24),
        width: 0.85,
      ),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: theme.isDark ? 0.08 : 0.12),
          Colors.transparent,
        ],
        stops: const [0, 0.38],
      ),
    ),
    child: content,
  );
}

// 用户外观与光学材质设置快照（不可变对象，独立拆分以控制控制器体积）。
import 'package:material_ui/material_ui.dart';

import '../backdrop/oneledger_backdrop.dart';
import '../glass/optical_glass_tier.dart';
import 'financial_colors.dart';
import 'optical_theme_data.dart';
import 'theme_catalog.dart';

/// 用户外观与光学材质设置快照（不可变对象）。
@immutable
class ThemeSettings {
  const ThemeSettings({
    this.familyId = OneLedgerThemeCatalog.flagshipFamilyId,
    this.themeMode = ThemeMode.system,
    this.pureBlack = false,
    this.customAccentArgb,
    this.backdropMode = OpticalBackdropMode.tonal,
    this.wallpaperPath,
    this.wallpaperBlurSigma = 6.0,
    this.scrimAlpha = ThemeStudioConstants.defaultScrimAlpha,
    this.glassTier = OpticalGlassTier.full,
    this.gpuRefractionEnabled = true,
    this.elasticMotionEnabled = true,
    this.cornerRadiusDp = 18,
    this.surfaceOpacityPercent =
        ThemeStudioConstants.defaultSurfaceOpacityPercent,
    this.overlayOpacityPercent =
        ThemeStudioConstants.defaultOverlayOpacityPercent,
    this.fontChoice = 'system',
    this.breathingRim = false,
    this.reduceMotion = false,
    this.pnlScheme = PnlColorScheme.cn,
    this.privacyMode = false,
  });

  final String familyId;
  final ThemeMode themeMode;
  final bool pureBlack;
  final int? customAccentArgb;
  final OpticalBackdropMode backdropMode;
  final String? wallpaperPath;
  final double wallpaperBlurSigma;
  final int scrimAlpha;
  final OpticalGlassTier glassTier;
  final bool gpuRefractionEnabled;
  final bool elasticMotionEnabled;
  final int cornerRadiusDp;
  final int surfaceOpacityPercent;

  /// 弹出层与模态弹窗（查看流水、记账抽屉、日期弹窗等）背景不透明度百分比（0..100）。
  final int overlayOpacityPercent;
  final String fontChoice;
  final bool breathingRim;
  final bool reduceMotion;
  final PnlColorScheme pnlScheme;
  final bool privacyMode;

  double get cornerRadius => cornerRadiusDp.toDouble();
  double get wallpaperScrimAlpha => (scrimAlpha / 255.0).clamp(0.0, 1.0);

  ThemeSettings copyWith({
    String? familyId,
    ThemeMode? themeMode,
    bool? pureBlack,
    int? customAccentArgb,
    bool clearCustomAccent = false,
    OpticalBackdropMode? backdropMode,
    String? wallpaperPath,
    bool clearWallpaper = false,
    double? wallpaperBlurSigma,
    int? scrimAlpha,
    OpticalGlassTier? glassTier,
    bool? gpuRefractionEnabled,
    bool? elasticMotionEnabled,
    int? cornerRadiusDp,
    int? surfaceOpacityPercent,
    int? overlayOpacityPercent,
    String? fontChoice,
    bool? breathingRim,
    bool? reduceMotion,
    PnlColorScheme? pnlScheme,
    bool? privacyMode,
  }) {
    return ThemeSettings(
      familyId: familyId ?? this.familyId,
      themeMode: themeMode ?? this.themeMode,
      pureBlack: pureBlack ?? this.pureBlack,
      customAccentArgb: clearCustomAccent
          ? null
          : (customAccentArgb ?? this.customAccentArgb),
      backdropMode: backdropMode ?? this.backdropMode,
      wallpaperPath:
          clearWallpaper ? null : (wallpaperPath ?? this.wallpaperPath),
      wallpaperBlurSigma: wallpaperBlurSigma ?? this.wallpaperBlurSigma,
      scrimAlpha: scrimAlpha ?? this.scrimAlpha,
      glassTier: glassTier ?? this.glassTier,
      gpuRefractionEnabled: gpuRefractionEnabled ?? this.gpuRefractionEnabled,
      elasticMotionEnabled: elasticMotionEnabled ?? this.elasticMotionEnabled,
      cornerRadiusDp: cornerRadiusDp ?? this.cornerRadiusDp,
      surfaceOpacityPercent:
          surfaceOpacityPercent ?? this.surfaceOpacityPercent,
      overlayOpacityPercent:
          overlayOpacityPercent ?? this.overlayOpacityPercent,
      fontChoice: fontChoice ?? this.fontChoice,
      breathingRim: breathingRim ?? this.breathingRim,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      pnlScheme: pnlScheme ?? this.pnlScheme,
      privacyMode: privacyMode ?? this.privacyMode,
    );
  }

  OpticalThemeData resolve(Brightness platformBrightness) {
    final isDark = switch (themeMode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system => platformBrightness == Brightness.dark,
    };
    final preset = OneLedgerThemeCatalog.resolveForMode(
      familyId,
      isDark: isDark,
    );
    return OpticalThemeData.fromPreset(
      preset,
      pureBlack: pureBlack,
      customAccentArgb: customAccentArgb,
      surfaceOpacityPercent: surfaceOpacityPercent,
      overlayOpacityPercent: overlayOpacityPercent,
      cornerRadiusDp: cornerRadiusDp,
      fontChoice: fontChoice,
      backgroundUri: wallpaperPath,
      backgroundFilePath: wallpaperPath,
      backdropScrimAlpha: scrimAlpha,
      pnlScheme: pnlScheme,
      breathingRim: breathingRim,
      reduceMotion: reduceMotion,
    );
  }

  Map<String, dynamic> toExportJson() => <String, dynamic>{
        'schema': 'oneledger.optical_theme.v2',
        'familyId': familyId,
        'themeMode': themeMode.name,
        'pureBlack': pureBlack,
        'customAccentArgb': customAccentArgb,
        'backdropMode': backdropMode.name,
        'wallpaperBlurSigma': wallpaperBlurSigma,
        'scrimAlpha': scrimAlpha,
        'glassTier': glassTier.name,
        'gpuRefractionEnabled': gpuRefractionEnabled,
        'elasticMotionEnabled': elasticMotionEnabled,
        'cornerRadiusDp': cornerRadiusDp,
        'surfaceOpacityPercent': surfaceOpacityPercent,
        'overlayOpacityPercent': overlayOpacityPercent,
        'fontChoice': fontChoice,
        'breathingRim': breathingRim,
        'reduceMotion': reduceMotion,
        'pnlScheme': pnlScheme.name,
      };
}

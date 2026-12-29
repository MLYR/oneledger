// 主题设置状态、SharedPreferences 持久化控制器与 JSON 导入导出。
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../backdrop/oneledger_backdrop.dart';
import '../glass/optical_glass_tier.dart';
import 'financial_colors.dart';
import 'theme_catalog.dart';
import 'theme_settings.dart';

export 'theme_settings.dart';

/// 启动时在 `main.dart` 覆盖注入预热的 SharedPreferences 实例。
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);
/// 全局主题控制器 Provider。
final themeControllerProvider =
    NotifierProvider<ThemeController, ThemeSettings>(ThemeController.new);

/// 主题设置控制器：同步写入 SharedPreferences，兼容旧家族 ID 迁移与 JSON 校验导入。
class ThemeController extends Notifier<ThemeSettings> {
  static const _kFamilyId = 'ol_theme_family_id';
  static const _kThemeMode = 'ol_theme_mode';
  static const _kPureBlack = 'ol_theme_pure_black';
  static const _kCustomAccent = 'ol_theme_custom_accent';
  static const _kBackdropMode = 'ol_theme_backdrop_mode';
  static const _kWallpaperPath = 'ol_theme_wallpaper_path';
  static const _kWallpaperBlur = 'ol_theme_wallpaper_blur';
  static const _kScrimAlpha = 'ol_theme_scrim_alpha';
  static const _kGlassTier = 'ol_theme_glass_tier';
  static const _kGpuRefraction = 'ol_theme_gpu_refraction';
  static const _kElasticMotion = 'ol_theme_elastic_motion';
  static const _kCornerRadiusDp = 'ol_theme_corner_radius_dp';
  static const _kSurfaceOpacity = 'ol_theme_surface_opacity';
  static const _kOverlayOpacity = 'ol_theme_overlay_opacity';
  static const _kFontChoice = 'ol_theme_font_choice';
  static const _kBreathingRim = 'ol_theme_breathing_rim';
  static const _kReduceMotion = 'ol_theme_reduce_motion';
  static const _kPnlScheme = 'ol_theme_pnl_scheme';
  static const _kPrivacyMode = 'ol_privacy_mode';

  @override
  ThemeSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    if (prefs == null) return const ThemeSettings();
    final savedFamily = OneLedgerThemeCatalog.migrateFamilyId(
      prefs.getString(_kFamilyId),
    );
    return ThemeSettings(
      familyId: savedFamily,
      themeMode: ThemeMode.values[(prefs.getInt(_kThemeMode) ?? 0)
          .clamp(0, ThemeMode.values.length - 1)],
      pureBlack: prefs.getBool(_kPureBlack) ?? false,
      customAccentArgb: prefs.getInt(_kCustomAccent),
      backdropMode: OpticalBackdropMode.values[
          (prefs.getInt(_kBackdropMode) ?? 0)
              .clamp(0, OpticalBackdropMode.values.length - 1)],
      wallpaperPath: prefs.getString(_kWallpaperPath),
      wallpaperBlurSigma:
          (prefs.getDouble(_kWallpaperBlur) ?? 6.0).clamp(0, 16),
      scrimAlpha:
          (prefs.getInt(_kScrimAlpha) ?? ThemeStudioConstants.defaultScrimAlpha)
              .clamp(0, 255),
      glassTier: OpticalGlassTier.values[(prefs.getInt(_kGlassTier) ?? 0)
          .clamp(0, OpticalGlassTier.values.length - 1)],
      gpuRefractionEnabled: prefs.getBool(_kGpuRefraction) ?? true,
      elasticMotionEnabled: prefs.getBool(_kElasticMotion) ?? true,
      cornerRadiusDp: (prefs.getInt(_kCornerRadiusDp) ?? 18).clamp(8, 24),
      surfaceOpacityPercent: (prefs.getInt(_kSurfaceOpacity) ??
              ThemeStudioConstants.defaultSurfaceOpacityPercent)
          .clamp(
            ThemeStudioConstants.minSurfaceOpacityPercent,
            ThemeStudioConstants.maxSurfaceOpacityPercent,
          ),
      overlayOpacityPercent: (prefs.getInt(_kOverlayOpacity) ??
              ThemeStudioConstants.defaultOverlayOpacityPercent)
          .clamp(
            ThemeStudioConstants.minOverlayOpacityPercent,
            ThemeStudioConstants.maxOverlayOpacityPercent,
          ),
      fontChoice: prefs.getString(_kFontChoice) ?? 'system',
      breathingRim: prefs.getBool(_kBreathingRim) ?? false,
      reduceMotion: prefs.getBool(_kReduceMotion) ?? false,
      pnlScheme: PnlColorScheme.values[(prefs.getInt(_kPnlScheme) ?? 0)
          .clamp(0, PnlColorScheme.values.length - 1)],
      privacyMode: prefs.getBool(_kPrivacyMode) ?? false,
    );
  }

  void _update(ThemeSettings next) {
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs == null) return;
    prefs.setString(_kFamilyId, next.familyId);
    prefs.setInt(_kThemeMode, next.themeMode.index);
    prefs.setBool(_kPureBlack, next.pureBlack);
    if (next.customAccentArgb == null) {
      prefs.remove(_kCustomAccent);
    } else {
      prefs.setInt(_kCustomAccent, next.customAccentArgb!);
    }
    prefs.setInt(_kBackdropMode, next.backdropMode.index);
    if (next.wallpaperPath == null) {
      prefs.remove(_kWallpaperPath);
    } else {
      prefs.setString(_kWallpaperPath, next.wallpaperPath!);
    }
    prefs.setDouble(_kWallpaperBlur, next.wallpaperBlurSigma);
    prefs.setInt(_kScrimAlpha, next.scrimAlpha);
    prefs.setInt(_kGlassTier, next.glassTier.index);
    prefs.setBool(_kGpuRefraction, next.gpuRefractionEnabled);
    prefs.setBool(_kElasticMotion, next.elasticMotionEnabled);
    prefs.setInt(_kCornerRadiusDp, next.cornerRadiusDp);
    prefs.setInt(_kSurfaceOpacity, next.surfaceOpacityPercent);
    prefs.setInt(_kOverlayOpacity, next.overlayOpacityPercent);
    prefs.setString(_kFontChoice, next.fontChoice);
    prefs.setBool(_kBreathingRim, next.breathingRim);
    prefs.setBool(_kReduceMotion, next.reduceMotion);
    prefs.setInt(_kPnlScheme, next.pnlScheme.index);
    prefs.setBool(_kPrivacyMode, next.privacyMode);
  }

  void setFamily(String familyId) => _update(
        state.copyWith(
          familyId: OneLedgerThemeCatalog.migrateFamilyId(familyId),
          clearCustomAccent: true,
        ),
      );

  void setThemeMode(ThemeMode mode) => _update(state.copyWith(themeMode: mode));
  void setPureBlack(bool value) => _update(state.copyWith(pureBlack: value));

  void setCustomAccent(int? argb) => _update(
        argb == null
            ? state.copyWith(clearCustomAccent: true)
            : state.copyWith(customAccentArgb: argb),
      );

  void setBackdropMode(OpticalBackdropMode mode) =>
      _update(state.copyWith(backdropMode: mode));

  void setWallpaperPath(String? path) => _update(
        path == null
            ? state.copyWith(
                clearWallpaper: true,
                backdropMode: OpticalBackdropMode.tonal,
              )
            : state.copyWith(
                wallpaperPath: path,
                backdropMode: OpticalBackdropMode.wallpaper,
              ),
      );

  void setWallpaperBlur(double sigma) =>
      _update(state.copyWith(wallpaperBlurSigma: sigma.clamp(0.0, 16.0)));
  void setScrimAlpha(int alpha) =>
      _update(state.copyWith(scrimAlpha: alpha.clamp(0, 255)));
  void setGlassTier(OpticalGlassTier tier) =>
      _update(state.copyWith(glassTier: tier));
  void setGpuRefractionEnabled(bool value) =>
      _update(state.copyWith(gpuRefractionEnabled: value));
  void setElasticMotionEnabled(bool value) =>
      _update(state.copyWith(elasticMotionEnabled: value));
  void setCornerRadiusDp(int dp) =>
      _update(state.copyWith(cornerRadiusDp: dp.clamp(8, 24)));

  void setSurfaceOpacity(int percent) => _update(
        state.copyWith(
          surfaceOpacityPercent: percent.clamp(
            ThemeStudioConstants.minSurfaceOpacityPercent,
            ThemeStudioConstants.maxSurfaceOpacityPercent,
          ),
        ),
      );

  void setOverlayOpacity(int percent) => _update(
        state.copyWith(
          overlayOpacityPercent: percent.clamp(
            ThemeStudioConstants.minOverlayOpacityPercent,
            ThemeStudioConstants.maxOverlayOpacityPercent,
          ),
        ),
      );

  void setFontChoice(String choice) =>
      _update(state.copyWith(fontChoice: choice == 'mono' ? 'mono' : 'system'));
  void setBreathingRim(bool value) =>
      _update(state.copyWith(breathingRim: value));
  void setReduceMotion(bool value) =>
      _update(state.copyWith(reduceMotion: value));
  void setPnlScheme(PnlColorScheme scheme) =>
      _update(state.copyWith(pnlScheme: scheme));
  void togglePrivacyMode() =>
      _update(state.copyWith(privacyMode: !state.privacyMode));

  String exportThemeJson() =>
      const JsonEncoder.withIndent('  ').convert(state.toExportJson());

  /// 从 JSON 字符串导入外观配置，对枚举与数值范围做容错裁剪；返回错误文案或 null。
  String? importThemeJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return 'JSON 格式无效，需要对象结构';
      final nextFamily = OneLedgerThemeCatalog.migrateFamilyId(
        decoded['familyId'] as String? ?? state.familyId,
      );
      final modeName = decoded['themeMode'] as String?;
      final mode = ThemeMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => state.themeMode,
      );
      final backdropName = decoded['backdropMode'] as String?;
      final backdrop = OpticalBackdropMode.values.firstWhere(
        (b) => b.name == backdropName,
        orElse: () => state.backdropMode,
      );
      final tierName = decoded['glassTier'] as String?;
      final tier = OpticalGlassTier.values.firstWhere(
        (t) => t.name == tierName,
        orElse: () => state.glassTier,
      );
      final pnlName = decoded['pnlScheme'] as String?;
      final pnl = PnlColorScheme.values.firstWhere(
        (p) => p.name == pnlName,
        orElse: () => state.pnlScheme,
      );
      final accent = decoded['customAccentArgb'] as int?;
      _update(
        state.copyWith(
          familyId: nextFamily,
          themeMode: mode,
          pureBlack: decoded['pureBlack'] as bool? ?? state.pureBlack,
          customAccentArgb: accent,
          clearCustomAccent: accent == null,
          backdropMode: backdrop,
          wallpaperBlurSigma:
              (decoded['wallpaperBlurSigma'] as num?)?.toDouble().clamp(0, 16) ??
                  state.wallpaperBlurSigma,
          scrimAlpha: (decoded['scrimAlpha'] as num?)?.toInt().clamp(0, 255) ??
              state.scrimAlpha,
          glassTier: tier,
          gpuRefractionEnabled: decoded['gpuRefractionEnabled'] as bool? ??
              state.gpuRefractionEnabled,
          elasticMotionEnabled: decoded['elasticMotionEnabled'] as bool? ??
              state.elasticMotionEnabled,
          cornerRadiusDp:
              (decoded['cornerRadiusDp'] as num?)?.toInt().clamp(8, 24) ??
                  state.cornerRadiusDp,
          surfaceOpacityPercent: (decoded['surfaceOpacityPercent'] as num?)
                  ?.toInt()
                  .clamp(
                    ThemeStudioConstants.minSurfaceOpacityPercent,
                    ThemeStudioConstants.maxSurfaceOpacityPercent,
                  ) ??
              state.surfaceOpacityPercent,
          overlayOpacityPercent: (decoded['overlayOpacityPercent'] as num?)
                  ?.toInt()
                  .clamp(
                    ThemeStudioConstants.minOverlayOpacityPercent,
                    ThemeStudioConstants.maxOverlayOpacityPercent,
                  ) ??
              state.overlayOpacityPercent,
          fontChoice: decoded['fontChoice'] as String? ?? state.fontChoice,
          breathingRim: decoded['breathingRim'] as bool? ?? state.breathingRim,
          reduceMotion: decoded['reduceMotion'] as bool? ?? state.reduceMotion,
          pnlScheme: pnl,
        ),
      );
      return null;
    } catch (_) {
      return '无法解析主题 JSON，请检查格式';
    }
  }

  void resetAll() => _update(const ThemeSettings());
}

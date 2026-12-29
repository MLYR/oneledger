// OneLedger 主题目录与旧版缓存 ID 迁移映射（8 组 16 套双生金融主题）。
import 'package:material_ui/material_ui.dart';

import 'theme_presets.dart';

export 'theme_presets.dart' show ThemePresetData, kOneLedgerThemePresets;

/// 外观与材质页中展示的一组双生主题家族卡片。
@immutable
class ThemePresetGroup {
  const ThemePresetGroup({
    required this.familyId,
    required this.title,
    required this.subtitle,
    required this.isFlagship,
    required this.theme,
  });

  final String familyId;
  final String title;
  final String subtitle;
  final bool isFlagship;
  final ThemePresetData theme;
}

/// OneLedger 主题目录（8 组 16 套亮暗双生金融主题，兼容旧缓存 ID 迁移）。
class OneLedgerThemeCatalog {
  const OneLedgerThemeCatalog._();

  static const String flagshipFamilyId = 'oneledger-flagship';
  static const int expectedPresetCount = 16;

  /// 兼容旧版缓存的主题 ID（如 `mascot*`）自动迁移至当前旗舰家族。
  static const Map<String, String> _legacyIds = <String, String>{
    'mascot': flagshipFamilyId,
    'mascot-light': 'oneledger-flagship-light',
    'mascot-dark': 'oneledger-flagship-dark',
    'mascot-lavender': 'oneledger-flagship-light',
  };

  static List<ThemePresetData> get presets => kOneLedgerThemePresets;

  static ThemePresetData get flagshipLight => byId('oneledger-flagship-light')!;
  static ThemePresetData get flagshipDark => byId('oneledger-flagship-dark')!;
  static ThemePresetData get defaultPreset => flagshipLight;

  static String? migratedId(String? id) => id == null ? null : _legacyIds[id];

  static String migrateFamilyId(String? familyId) {
    if (familyId == null || familyId.isEmpty) return flagshipFamilyId;
    final mapped = _legacyIds[familyId];
    if (mapped == flagshipFamilyId) return flagshipFamilyId;
    if (mapped != null) {
      final preset = byId(mapped);
      if (preset != null) return preset.familyId;
    }
    return presets.any((p) => p.familyId == familyId)
        ? familyId
        : flagshipFamilyId;
  }

  static ThemePresetData? byId(String? id) {
    if (id == null) return null;
    for (final preset in presets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  static ThemePresetData resolve(String? id) {
    final normalized = migratedId(id) ?? id;
    return byId(normalized) ?? defaultPreset;
  }

  /// 按指定明暗解析同家族双生预设；固定色预设直接返回自身。
  static ThemePresetData resolveForMode(String? id, {required bool isDark}) {
    if (id != null && id.isNotEmpty) {
      final normalized = migratedId(id) ?? id;
      final exact = byId(normalized);
      if (exact != null) {
        if (exact.isDark == isDark || exact.isFixed) return exact;
        for (final candidate in presets) {
          if (candidate.familyId == exact.familyId &&
              candidate.isDark == isDark) {
            return candidate;
          }
        }
        return exact;
      }
      ThemePresetData? familyFallback;
      for (final candidate in presets) {
        if (candidate.familyId == normalized) {
          if (candidate.isDark == isDark) return candidate;
          familyFallback ??= candidate;
        }
      }
      if (familyFallback != null) return familyFallback;
    }
    return isDark ? flagshipDark : flagshipLight;
  }

  static final _lightGroups = _buildGroups(isDark: false);
  static final _darkGroups = _buildGroups(isDark: true);

  /// 按当前明暗返回 8 组双生家族卡片，旗舰「瓷白薄荷」固定首位。
  static List<ThemePresetGroup> groups({required bool isDark}) =>
      isDark ? _darkGroups : _lightGroups;

  static List<ThemePresetGroup> _buildGroups({required bool isDark}) {
    final seen = <String>{};
    final result = <ThemePresetGroup>[];
    for (final preset in presets) {
      if (!seen.add(preset.familyId)) continue;
      final resolved = resolveForMode(preset.id, isDark: isDark);
      result.add(
        ThemePresetGroup(
          familyId: preset.familyId,
          title: resolved.displayName,
          subtitle: resolved.subtitle,
          isFlagship: preset.familyId == flagshipFamilyId,
          theme: resolved,
        ),
      );
    }
    result.sort((a, b) {
      if (a.isFlagship == b.isFlagship) return 0;
      return a.isFlagship ? -1 : 1;
    });
    return List.unmodifiable(result);
  }
}

/// 外观与材质调节常量。
class ThemeStudioConstants {
  const ThemeStudioConstants._();

  static const List<int> cornerOptions = <int>[10, 14, 18, 22];

  static const int minSurfaceOpacityPercent = 0;
  static const int maxSurfaceOpacityPercent = 100;
  static const int defaultSurfaceOpacityPercent = 25;
  static const int minOverlayOpacityPercent = 0;
  static const int maxOverlayOpacityPercent = 100;
  static const int defaultOverlayOpacityPercent = 85;
  static const int defaultScrimPercent = 25;
  static const int defaultScrimAlpha = 64;

  /// 精选 8 个金融审美强调色（首位为 OneLedger 薄荷青）。
  static const List<int> accentSwatches = <int>[
    0xFF4FC4CF, // 薄荷青
    0xFF2BA8B5, // 深薄荷青
    0xFF3668C9, // 钢蓝
    0xFF5856D6, // 靛紫
    0xFF1B8A72, // 翡翠青
    0xFFB8821E, // 琥珀金
    0xFFC45E2E, // 陶土橙
    0xFFB8446E, // 玫瑰红
  ];
}

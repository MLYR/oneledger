import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../ui/glass/prism_controls.dart';
import '../../../ui/glass/traveling_glass_tabs.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_tokens.dart';
import '../../../ui/theme/theme_controller.dart';
import 'accent_wheel.dart';
import 'studio_controls.dart';

/// 外观与材质页 · Tab 1：明暗模式、OLED 纯黑、8 组双生金融主题、强调色与涨跌色。
class ThemePaletteTab extends StatelessWidget {
  const ThemePaletteTab({
    super.key,
    required this.glassGroup,
    required this.settings,
    required this.controller,
    required this.canRefract,
  });

  final Object glassGroup;
  final ThemeSettings settings;
  final ThemeController controller;
  final bool canRefract;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final groups = OneLedgerThemeCatalog.groups(isDark: theme.isDark);
    final customAccent = settings.customAccentArgb;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          child: prism.LiquidGlassGroup(
            shared: glassGroup,
            child: OpticalSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const StudioLabel('明暗模式'),
                  const SizedBox(height: 10),
                  GlassChoices<ThemeMode>(
                    keyPrefix: 'studio_theme_mode_',
                    items: const [
                      (ThemeMode.system, '跟随系统'),
                      (ThemeMode.light, '浅色'),
                      (ThemeMode.dark, '深色'),
                    ],
                    value: settings.themeMode,
                    refractionEnabled: canRefract,
                    onChanged: controller.setThemeMode,
                  ),
                  const prism.Divider(height: 20),
                  StudioToggleRow(
                    switchKey: const ValueKey('studio_pure_black_switch'),
                    title: 'OLED 纯黑背景',
                    subtitle: '深色模式下将底层压至 #000000 降低屏幕功耗',
                    value: settings.pureBlack,
                    onChanged: controller.setPureBlack,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        StudioSectionHeading(
          title: '金融双生主题',
          trailing:
              '${groups.length} 组 · ${OneLedgerThemeCatalog.presets.length} 套配色',
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < groups.length; i += 2) ...[
          Row(
            children: [
              Expanded(
                child: _PresetCard(
                  key: ValueKey('preset_family_${groups[i].familyId}'),
                  group: groups[i],
                  selected: settings.familyId == groups[i].familyId,
                  onTap: () => controller.setFamily(groups[i].familyId),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < groups.length
                    ? _PresetCard(
                        key: ValueKey('preset_family_${groups[i + 1].familyId}'),
                        group: groups[i + 1],
                        selected: settings.familyId == groups[i + 1].familyId,
                        onTap: () =>
                            controller.setFamily(groups[i + 1].familyId),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        RepaintBoundary(
          child: prism.LiquidGlassGroup(
            shared: glassGroup,
            child: OpticalSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: StudioLabel('强调色覆盖')),
                      Text(
                        customAccent == null
                            ? '跟随主题'
                            : '#${(customAccent & 0x00FFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0')}',
                        style: theme.monoStyle(
                          fontSize: 12,
                          color: theme.primaryOnSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AccentWheel(
                    color: customAccent == null
                        ? theme.primary
                        : Color(customAccent),
                    onCommit: (color) =>
                        controller.setCustomAccent(color.toARGB32()),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      PreferenceChoice(
                        key: const ValueKey('accent_follow_theme_chip'),
                        label: const Text('跟随主题'),
                        selected: customAccent == null,
                        onSelected: (_) => controller.setCustomAccent(null),
                      ),
                      for (final argb in ThemeStudioConstants.accentSwatches)
                        _AccentSwatch(
                          argb: argb,
                          selected: customAccent != null &&
                              (customAccent & 0x00FFFFFF) ==
                                  (argb & 0x00FFFFFF),
                          onTap: () => controller.setCustomAccent(argb),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        RepaintBoundary(
          child: OpticalSurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: StudioLabel('涨跌色语义（独立锁定）')),
                    Text(
                      '不随强调色变化',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: theme.textDim),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                GlassChoices<PnlColorScheme>(
                  keyPrefix: 'studio_pnl_',
                  items: const [
                    (PnlColorScheme.cn, 'CN 红涨绿跌'),
                    (PnlColorScheme.global, 'Global 绿涨红跌'),
                  ],
                  value: settings.pnlScheme,
                  refractionEnabled: canRefract,
                  onChanged: controller.setPnlScheme,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _PnlPill(label: '上涨 +3.42%', color: theme.finance.pnlUp),
                    const SizedBox(width: 8),
                    _PnlPill(label: '下跌 −1.18%', color: theme.finance.pnlDown),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    super.key,
    required this.group,
    required this.selected,
    required this.onTap,
  });

  final ThemePresetGroup group;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return prism.PressSurface(
      shape: prism.AppShape.all(theme.cardCornerRadius),
      fill: selected ? theme.primaryContainer : theme.surface,
      selected: selected,
      onPressed: onTap,
      side: BorderSide(
        color: selected
            ? theme.primary.withValues(alpha: 0.48)
            : theme.rimBorder,
        width: selected ? 1.2 : 0.8,
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? theme.primaryOnContainer : theme.text,
                  ),
                ),
              ),
              if (group.isFlagship)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: theme.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '旗舰',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryOnContainer,
                    ),
                  ),
                )
              else if (selected)
                Icon(
                  LucideIcons.circleCheck,
                  size: 16,
                  color: theme.primaryOnContainer,
                ),
            ],
          ),
          const SizedBox(height: 8),
          PaletteStripBar(colors: group.theme.stripColors),
        ],
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.argb,
    required this.selected,
    required this.onTap,
  });

  final int argb;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final color = Color(argb);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? theme.text : Colors.white.withValues(alpha: 0.72),
            width: selected ? 2.4 : 1.4,
          ),
        ),
        child: selected
            ? Icon(
                LucideIcons.check,
                size: 15,
                color: Color(OpticalColorMath.onColorArgb(argb)),
              )
            : null,
      ),
    );
  }
}

class _PnlPill extends StatelessWidget {
  const _PnlPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.monoStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

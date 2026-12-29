import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../ui/buttons/optical_button.dart';
import '../../../ui/glass/traveling_glass_tabs.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_tokens.dart';
import '../../../ui/theme/theme_controller.dart';
import 'studio_controls.dart';

/// 外观与材质页 · Tab 3：三档光学玻璃、不透明度/圆角/字体、动效与 JSON 导入导出。
class ThemeMaterialTab extends StatelessWidget {
  const ThemeMaterialTab({
    super.key,
    required this.glassGroup,
    required this.settings,
    required this.controller,
    required this.canRefract,
    required this.onImportJson,
    required this.onExportJson,
  });

  final Object glassGroup;
  final ThemeSettings settings;
  final ThemeController controller;
  final bool canRefract;
  final VoidCallback onImportJson;
  final VoidCallback onExportJson;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final options = <(OpticalGlassTier, String, String)>[
      (OpticalGlassTier.solid, '纯平面', 'studio_glass_solid'),
      (OpticalGlassTier.light, '磨砂玻璃', 'studio_glass_light'),
      (OpticalGlassTier.full, '液态玻璃', 'studio_glass_full'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          child: prism.LiquidGlassGroup(
            shared: glassGroup,
            child: OpticalSurfaceCard(
              emphasized: true,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const StudioLabel('全局材质档位'),
                  const SizedBox(height: 10),
                  TravelingGlassTabs(
                    refractionEnabled: canRefract,
                    reduceMotion: settings.reduceMotion,
                    labels: options.map((o) => o.$2).toList(),
                    itemKeys: options.map((o) => ValueKey(o.$3)).toList(),
                    selectedIndex: options.indexWhere(
                      (o) => o.$1 == settings.glassTier,
                    ),
                    onSelected: (index) =>
                        controller.setGlassTier(options[index].$1),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      switch (settings.glassTier) {
                        OpticalGlassTier.solid => '实色高对比卡片，关闭背景模糊与折射。',
                        OpticalGlassTier.light => '轻磨砂柔化底图，优先突出数字可读性。',
                        OpticalGlassTier.full => '底栏透镜随手指滑动实时折射并弹性放大。',
                      },
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: theme.textDim),
                    ),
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
                StudioSlider(
                  sliderKey: const ValueKey('studio_surface_opacity_slider'),
                  label: '页面卡片与切换栏不透明度',
                  decrease: '降低页面不透明度',
                  increase: '提高页面不透明度',
                  value: settings.surfaceOpacityPercent.toDouble().clamp(
                    ThemeStudioConstants.minSurfaceOpacityPercent.toDouble(),
                    ThemeStudioConstants.maxSurfaceOpacityPercent.toDouble(),
                  ),
                  min: ThemeStudioConstants.minSurfaceOpacityPercent.toDouble(),
                  max: ThemeStudioConstants.maxSurfaceOpacityPercent.toDouble(),
                  divisions: 100,
                  buttonStep: 5,
                  format: (v) => '${v.round()}%',
                  onCommit: (v) async => controller.setSurfaceOpacity(v.round()),
                ),
                const prism.Divider(height: 18),
                StudioSlider(
                  sliderKey: const ValueKey('studio_overlay_opacity_slider'),
                  label: '弹出层与弹窗不透明度',
                  decrease: '降低弹窗不透明度',
                  increase: '提高弹窗不透明度',
                  value: settings.overlayOpacityPercent.toDouble().clamp(
                    ThemeStudioConstants.minOverlayOpacityPercent.toDouble(),
                    ThemeStudioConstants.maxOverlayOpacityPercent.toDouble(),
                  ),
                  min: ThemeStudioConstants.minOverlayOpacityPercent.toDouble(),
                  max: ThemeStudioConstants.maxOverlayOpacityPercent.toDouble(),
                  divisions: 100,
                  buttonStep: 5,
                  format: (v) => '${v.round()}%',
                  onCommit: (v) async => controller.setOverlayOpacity(v.round()),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '控制查看流水、记账抽屉与日期选择等弹窗底色（保留背景模糊）。',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: theme.textDim),
                  ),
                ),
                const prism.Divider(height: 18),
                const StudioLabel('卡片圆角 (dp)'),
                const SizedBox(height: 8),
                GlassChoices<int>(
                  keyPrefix: 'studio_corner_',
                  items: [
                    for (final dp in ThemeStudioConstants.cornerOptions)
                      (dp, '$dp'),
                  ],
                  value: settings.cornerRadiusDp,
                  refractionEnabled: canRefract,
                  onChanged: controller.setCornerRadiusDp,
                ),
                const prism.Divider(height: 20),
                const StudioLabel('界面字体'),
                const SizedBox(height: 8),
                GlassChoices<String>(
                  keyPrefix: 'studio_font_',
                  items: const [('system', '跟随系统'), ('mono', '全等宽数字风')],
                  value: settings.fontChoice == 'mono' ? 'mono' : 'system',
                  refractionEnabled: canRefract,
                  onChanged: controller.setFontChoice,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        RepaintBoundary(
          child: OpticalSurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              children: [
                StudioToggleRow(
                  switchKey: const ValueKey('studio_elastic_motion_switch'),
                  title: '弹性动效',
                  subtitle: '底栏滑块、按压控件与透镜切换使用物理弹簧曲线',
                  value: settings.elasticMotionEnabled,
                  onChanged: controller.setElasticMotionEnabled,
                ),
                if (settings.glassTier == OpticalGlassTier.full) ...[
                  const prism.Divider(height: 16),
                  StudioToggleRow(
                    switchKey: const ValueKey('studio_gpu_refraction_switch'),
                    title: '玻璃折射',
                    subtitle: '沿底栏透镜与滑块边缘实时折射背景光',
                    value: settings.gpuRefractionEnabled,
                    onChanged: controller.setGpuRefractionEnabled,
                  ),
                ],
                const prism.Divider(height: 16),
                StudioToggleRow(
                  switchKey: const ValueKey('studio_breathing_rim_switch'),
                  title: '核心卡片呼吸光环',
                  subtitle: '默认关闭；开启后为总净资产卡叠加柔和流动高光边',
                  value: settings.breathingRim,
                  onChanged: controller.setBreathingRim,
                ),
                const prism.Divider(height: 16),
                StudioToggleRow(
                  switchKey: const ValueKey('studio_reduce_motion_switch'),
                  title: '减少动效',
                  subtitle: '停用位移与滚动动效并降级静态底栏，仅保留轻柔淡切',
                  value: settings.reduceMotion,
                  onChanged: controller.setReduceMotion,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        RepaintBoundary(
          child: OpticalSurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OpticalButton(
                  key: const ValueKey('theme_studio_import_btn'),
                  label: '导入主题',
                  icon: LucideIcons.download,
                  variant: OpticalButtonVariant.secondary,
                  size: OpticalButtonSize.sm,
                  pill: true,
                  onPressed: onImportJson,
                ),
                OpticalButton(
                  key: const ValueKey('theme_studio_export_btn'),
                  label: '导出主题',
                  icon: LucideIcons.upload,
                  variant: OpticalButtonVariant.secondary,
                  size: OpticalButtonSize.sm,
                  pill: true,
                  onPressed: onExportJson,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

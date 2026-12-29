import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../ui/buttons/optical_button.dart';
import '../../../ui/glass/traveling_glass_tabs.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_tokens.dart';
import '../../../ui/theme/theme_controller.dart';
import 'studio_controls.dart';

/// 外观与材质页 · Tab 2：背景模式、自定义壁纸、遮罩压暗与模糊程度。
class ThemeBackdropTab extends StatelessWidget {
  const ThemeBackdropTab({
    super.key,
    required this.glassGroup,
    required this.settings,
    required this.controller,
    required this.canRefract,
    required this.onPickWallpaper,
    required this.onToast,
  });

  final Object glassGroup;
  final ThemeSettings settings;
  final ThemeController controller;
  final bool canRefract;
  final VoidCallback onPickWallpaper;
  final void Function(String message, {bool isError}) onToast;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final hasWallpaper =
        settings.wallpaperPath != null && settings.wallpaperPath!.isNotEmpty;
    final oled = theme.pureBlack &&
        settings.backdropMode != OpticalBackdropMode.wallpaper;

    return RepaintBoundary(
      child: prism.LiquidGlassGroup(
        shared: glassGroup,
        child: OpticalSurfaceCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StudioLabel('页面背景'),
              const SizedBox(height: 10),
              GlassChoices<OpticalBackdropMode>(
                keyPrefix: 'backdrop_mode_',
                items: const [
                  (OpticalBackdropMode.tonal, '主题渐变'),
                  (OpticalBackdropMode.solid, '纯色'),
                  (OpticalBackdropMode.wallpaper, '自定义壁纸'),
                ],
                value: oled ? OpticalBackdropMode.solid : settings.backdropMode,
                refractionEnabled: canRefract,
                onChanged: (mode) {
                  if (mode == OpticalBackdropMode.tonal && theme.pureBlack) {
                    controller.setPureBlack(false);
                  }
                  controller.setBackdropMode(mode);
                },
              ),
              if (theme.pureBlack)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '切换至主题渐变会自动关闭 OLED 纯黑模式。',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: theme.textDim),
                  ),
                ),
              const prism.Divider(height: 22),
              Text(
                '背景图片',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: theme.text,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                hasWallpaper ? '已选择本地壁纸' : '从相册选择一张图片作为底层壁纸',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: theme.textDim),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OpticalButton(
                    key: const ValueKey('studio_pick_wallpaper_btn'),
                    label: '选择壁纸',
                    variant: OpticalButtonVariant.primary,
                    size: OpticalButtonSize.md,
                    onPressed: onPickWallpaper,
                  ),
                  OpticalButton(
                    key: const ValueKey('studio_clear_wallpaper_btn'),
                    label: '清除壁纸',
                    variant: OpticalButtonVariant.ghost,
                    size: OpticalButtonSize.md,
                    muted: true,
                    onPressed: hasWallpaper
                        ? () {
                            controller.setWallpaperPath(null);
                            onToast('已清除自定义壁纸');
                          }
                        : null,
                  ),
                ],
              ),
              const prism.Divider(height: 22),
              StudioSlider(
                sliderKey: const ValueKey('studio_scrim_slider'),
                label: '壁纸对比遮罩',
                semanticLabel: '壁纸对比保护压暗',
                decrease: '降低壁纸压暗',
                increase: '提高壁纸压暗',
                value: ((settings.scrimAlpha / 255.0) * 100)
                    .round()
                    .clamp(0, 100)
                    .toDouble(),
                min: 0,
                max: 100,
                divisions: 100,
                buttonStep: 5,
                format: (v) => '${v.round()}%',
                onCommit: (v) async =>
                    controller.setScrimAlpha((v * 255 / 100).round()),
              ),
              StudioSlider(
                sliderKey: const ValueKey('studio_blur_slider'),
                label: '背景柔化模糊',
                decrease: '减少背景模糊',
                increase: '增加背景模糊',
                value: settings.wallpaperBlurSigma,
                min: 0,
                max: 16,
                divisions: 32,
                buttonStep: 1,
                format: (v) => '${v.toStringAsFixed(1)} px',
                onCommit: (v) async => controller.setWallpaperBlur(v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

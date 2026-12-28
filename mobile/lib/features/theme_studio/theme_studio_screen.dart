import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_tokens.dart';
import '../../ui/theme/theme_controller.dart';
import 'widgets/studio_controls.dart';
import 'widgets/studio_live_preview.dart';
import 'widgets/theme_backdrop_tab.dart';
import 'widgets/theme_material_tab.dart';
import 'widgets/theme_palette_tab.dart';

enum AppearanceTab { palette, backdrop, material }

/// OneLedger 外观与材质页（顶部固定实时资产卡 + 液态底栏预览，下方 3-Tab 分组设置）。
class ThemeStudioScreen extends ConsumerStatefulWidget {
  const ThemeStudioScreen({super.key});

  @override
  ConsumerState<ThemeStudioScreen> createState() => _ThemeStudioScreenState();
}

class _ThemeStudioScreenState extends ConsumerState<ThemeStudioScreen> {
  AppearanceTab _activeTab = AppearanceTab.palette;
  final _picker = ImagePicker();
  final Object _glassGroup = Object();

  void _showToast(String message, {bool isError = false}) {
    if (!mounted) return;
    final theme = OpticalTheme.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? theme.statusError : theme.surfaceFloating,
          content: Text(
            message,
            style: TextStyle(
              color: isError
                  ? Color(OpticalColorMath.onColorArgb(theme.statusError.toARGB32()))
                  : theme.text,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
  }

  Future<void> _pickWallpaper(ThemeController controller) async {
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery);
      if (file == null) return;
      controller.setWallpaperPath(file.path);
      _showToast('已应用自定义壁纸');
    } catch (_) {
      _showToast('未能打开系统相册，请检查权限', isError: true);
    }
  }

  Future<void> _handleExportJson(ThemeController controller) async {
    final json = controller.exportThemeJson();
    await Clipboard.setData(ClipboardData(text: json));
    _showToast('已复制主题配置 JSON');
  }

  Future<void> _handleImportJson(ThemeController controller) async {
    final raw = await showOpticalDialog<String>(
      context: context,
      builder: (_) => const ImportThemeJsonDialog(),
    );
    if (raw == null || raw.trim().isEmpty || !mounted) return;
    // 导入失败时 importThemeJson 返回中文错误文本，复用 Toast 错误色提示。
    final err = controller.importThemeJson(raw);
    _showToast(err ?? '已导入并应用主题配置', isError: err != null);
  }

  Future<void> _confirmReset(ThemeController controller) async {
    final res = await OpticalConfirmDialog.show(
      context,
      title: '恢复默认外观？',
      message: '将重置为 OneLedger 旗舰「瓷白薄荷」与默认光学玻璃设置。',
      confirmLabel: '重置',
      destructive: true,
    );
    if (res != null && mounted) {
      controller.resetAll();
      _showToast('已恢复默认外观与材质');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final settings = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);
    // 折射门控：需同时开启 GPU 折射、处于 full 玻璃档且未强制降级为纯平面模式。
    final canRefract = settings.gpuRefractionEnabled &&
        settings.glassTier == OpticalGlassTier.full &&
        !OpticalTheme.plainSurfacesOf(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            child: Column(
              children: [
                OpticalPageBar(
                  title: '外观与材质',
                  subtitle: theme.preset.displayName,
                  onBack: () => Navigator.of(context).maybePop(),
                  trailing: OpticalCircleButton(
                    icon: LucideIcons.rotateCcw,
                    tooltip: '恢复默认',
                    onPressed: () => _confirmReset(controller),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: RepaintBoundary(
                    child: StudioLivePreview(
                      backdropMode: settings.backdropMode,
                      wallpaperBlurSigma: settings.wallpaperBlurSigma,
                      glassTier: settings.glassTier,
                      gpuRefractionEnabled: settings.gpuRefractionEnabled,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: TravelingGlassTabs(
                    refractionEnabled: canRefract,
                    reduceMotion: settings.reduceMotion,
                    labels: const ['主题配色', '背景壁纸', '玻璃材质'],
                    itemKeys: const [
                      ValueKey('studio_tab_palette'),
                      ValueKey('studio_tab_backdrop'),
                      ValueKey('studio_tab_material'),
                    ],
                    selectedIndex: _activeTab.index,
                    onSelected: (index) => setState(
                      () => _activeTab = AppearanceTab.values[index],
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 32),
                    children: [
                      OpticalAxisSwitcher(
                        index: _activeTab.index,
                        child: switch (_activeTab) {
                          AppearanceTab.palette => ThemePaletteTab(
                              glassGroup: _glassGroup,
                              settings: settings,
                              controller: controller,
                              canRefract: canRefract,
                            ),
                          AppearanceTab.backdrop => ThemeBackdropTab(
                              glassGroup: _glassGroup,
                              settings: settings,
                              controller: controller,
                              canRefract: canRefract,
                              onPickWallpaper: () => _pickWallpaper(controller),
                              onToast: _showToast,
                            ),
                          AppearanceTab.material => ThemeMaterialTab(
                              glassGroup: _glassGroup,
                              settings: settings,
                              controller: controller,
                              canRefract: canRefract,
                              onImportJson: () => _handleImportJson(controller),
                              onExportJson: () => _handleExportJson(controller),
                            ),
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

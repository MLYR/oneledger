// OneLedger 全局光学背景层：支持柔和色调渐变、纯色与本地/预览壁纸模式。
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/optical_theme_contrast.dart';
import '../theme/optical_tokens.dart';

/// 可选背景样式：柔和色调渐变 / 纯色 / 自定义壁纸。
enum OpticalBackdropMode { tonal, solid, wallpaper }

/// OneLedger 全局光学背景层（独立 `RepaintBoundary` 隔离重绘）。
class OneLedgerBackdrop extends StatelessWidget {
  const OneLedgerBackdrop({
    super.key,
    this.mode,
    this.wallpaperBlurSigma,
    this.previewWallpaperAsset,
  });

  final OpticalBackdropMode? mode;
  final double? wallpaperBlurSigma;
  final String? previewWallpaperAsset;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final effectiveMode = mode ?? OpticalTheme.backdropModeOf(context);
    final effectiveBlur =
        wallpaperBlurSigma ?? OpticalTheme.wallpaperBlurOf(context);
    final filePath = theme.backgroundFilePath;
    final plain = OpticalTheme.plainSurfacesOf(context);
    final showWallpaper =
        effectiveMode == OpticalBackdropMode.wallpaper && !plain;

    Widget? wallpaperLayer;
    if (showWallpaper) {
      final size = MediaQuery.maybeSizeOf(context);
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context);
      int? decodeWidth;
      int? decodeHeight;
      // 按当前逻辑尺寸与 DPR 限制壁纸解码像素（256~2048），避免大图占满纹理内存。
      if (size != null &&
          dpr != null &&
          size.width.isFinite &&
          size.width > 0 &&
          size.height.isFinite &&
          size.height > 0 &&
          dpr.isFinite &&
          dpr > 0) {
        if (size.height > size.width) {
          decodeHeight = (size.height * dpr).round().clamp(256, 2048);
        } else {
          decodeWidth = (size.width * dpr).round().clamp(256, 2048);
        }
      }
      final preview = previewWallpaperAsset == null
          ? null
          : Image.asset(
              previewWallpaperAsset!,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: decodeWidth,
              cacheHeight: decodeHeight,
            );
      Widget? imageWidget = preview;
      if (filePath != null && filePath.isNotEmpty) {
        imageWidget = Image.file(
          File(filePath),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: decodeWidth,
          cacheHeight: decodeHeight,
          errorBuilder: (_, _, _) => preview ?? const SizedBox.shrink(),
        );
      }
      if (imageWidget != null) {
        if (effectiveBlur > 0.2) {
          imageWidget = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: effectiveBlur,
              sigmaY: effectiveBlur,
            ),
            child: imageWidget,
          );
        }
        // 在壁纸上方叠加主题底色 scrim（浅色自动抬升薄雾基线），保证前景文字可读性。
        final scrimAlpha = OpticalThemeContrast.effectiveBackdropScrimAlpha(
          backdropScrimAlpha: theme.backdropScrimAlpha,
          isDark: theme.isDark,
        );
        wallpaperLayer = Stack(
          fit: StackFit.expand,
          children: [
            imageWidget,
            if (scrimAlpha > 0)
              ColoredBox(color: theme.background.withValues(alpha: scrimAlpha)),
          ],
        );
      }
    }

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (effectiveMode != OpticalBackdropMode.tonal ||
              plain ||
              theme.pureBlack)
            ColoredBox(color: theme.background),
          ?wallpaperLayer,
          if (effectiveMode == OpticalBackdropMode.tonal &&
              !plain &&
              !theme.pureBlack)
            AnimatedContainer(
              key: const ValueKey('optical_tonal_light'),
              duration: OpticalTheme.motionOff(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    theme.fieldStart,
                    theme.fieldStart,
                    theme.fieldLight,
                    theme.fieldEnd,
                  ],
                  stops: const [0, .22, .83, 1],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

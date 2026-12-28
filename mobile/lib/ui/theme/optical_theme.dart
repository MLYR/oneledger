// 光学玻璃主题作用域 `InheritedWidget` 与卡片内操作底托组件。
import 'package:material_ui/material_ui.dart';

import '../backdrop/oneledger_backdrop.dart';
import 'optical_theme_data.dart';

export '../backdrop/oneledger_backdrop.dart';
export '../glass/optical_glass_tier.dart';
export 'financial_colors.dart';
export 'optical_color_math.dart';
export 'optical_theme_cross_fade.dart';
export 'optical_theme_data.dart';
export 'optical_theme_material.dart';
export 'theme_catalog.dart';

/// 卡片内相邻操作的柔和底托，避免与外层光学玻璃描边堆叠。
class OpticalGrip extends StatelessWidget {
  const OpticalGrip({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.grip,
        borderRadius: BorderRadius.circular(theme.cornerRadius),
        border: MediaQuery.highContrastOf(context)
            ? Border.all(color: theme.controlBorder)
            : null,
      ),
      child: child,
    );
  }
}

/// 贯穿全应用的光学玻璃主题作用域。
class OpticalTheme extends InheritedWidget {
  const OpticalTheme({
    super.key,
    required this.data,
    required super.child,
    this.preferPlainSurfaces = false,
    this.artworkVisible,
    this.plateTransmission = true,
    this.frosted = false,
    this.reduceMotion = false,
    this.elasticMotion = true,
    this.backdropMode = OpticalBackdropMode.tonal,
    this.wallpaperBlurSigma = 0.0,
    this.isOverlay = false,
  });

  final OpticalThemeData data;
  final bool preferPlainSurfaces;
  final bool? artworkVisible;
  final bool plateTransmission;
  final bool frosted;
  final bool reduceMotion;

  /// 是否允许物理弹性按压与弹簧过冲曲线（独立于 [reduceMotion]，关闭时不降级底栏）。
  final bool elasticMotion;
  final OpticalBackdropMode backdropMode;
  final double wallpaperBlurSigma;
  final bool isOverlay;

  /// 当前子树是否位于模态弹窗或底部抽屉中（用于启用高不透明磨砂底面防止透字）。
  static bool isOverlayOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<OpticalTheme>()
          ?.isOverlay ??
      false;

  static OpticalBackdropMode backdropModeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<OpticalTheme>()
          ?.backdropMode ??
      OpticalBackdropMode.tonal;

  static double wallpaperBlurOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<OpticalTheme>()
          ?.wallpaperBlurSigma ??
      0.0;

  /// 判定当前子树是否允许启用高透亮折射玻璃（排除磨砂、OLED 纯黑与高对比度模式）。
  static bool brilliantOf(BuildContext context) {
    final optical = context.dependOnInheritedWidgetOfExactType<OpticalTheme>();
    return optical != null &&
        optical.plateTransmission &&
        !optical.frosted &&
        !optical.data.pureBlack &&
        !optical.preferPlainSurfaces &&
        !(MediaQuery.maybeHighContrastOf(context) ?? false);
  }

  static bool frostedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OpticalTheme>()?.frosted ??
      false;

  static bool platesOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<OpticalTheme>()
          ?.plateTransmission ??
      true;

  /// 系统级无障碍“移除动画”开关（开启时全站严格退回零帧过渡）。
  static bool systemDisableAnimationsOf(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// 应用内“减少动效”开关状态（不包含系统级开关，用于区分分级淡切与零帧）。
  static bool appReduceMotionOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<OpticalTheme>()
          ?.reduceMotion ??
      false;

  /// 是否应停用空间位移、循环动画与折射底栏（应用内减少动效或系统移除动画任一开启）。
  static bool motionOff(BuildContext context) =>
      appReduceMotionOf(context) || systemDisableAnimationsOf(context);

  /// 是否允许物理弹性按压与弹簧过冲（需开启弹性开关且未处于减少动效态）。
  static bool elasticOf(BuildContext context) {
    if (motionOff(context)) return false;
    return context
            .dependOnInheritedWidgetOfExactType<OpticalTheme>()
            ?.elasticMotion ??
        true;
  }

  static bool artworkOf(BuildContext context, {bool fallback = false}) =>
      context
          .dependOnInheritedWidgetOfExactType<OpticalTheme>()
          ?.artworkVisible ??
      fallback;

  /// 是否应退回纯色高对比平面（显式设置或系统开启高对比度辅助功能）。
  static bool plainSurfacesOf(BuildContext context) =>
      (context
              .dependOnInheritedWidgetOfExactType<OpticalTheme>()
              ?.preferPlainSurfaces ??
          false) ||
      (MediaQuery.maybeHighContrastOf(context) ?? false);

  static OpticalThemeData of(BuildContext context) {
    final inherited =
        context.dependOnInheritedWidgetOfExactType<OpticalTheme>();
    assert(inherited != null, 'OpticalTheme missing in widget tree');
    return inherited!.data;
  }

  @override
  bool updateShouldNotify(OpticalTheme oldWidget) =>
      oldWidget.data != data ||
      oldWidget.preferPlainSurfaces != preferPlainSurfaces ||
      oldWidget.artworkVisible != artworkVisible ||
      oldWidget.plateTransmission != plateTransmission ||
      oldWidget.frosted != frosted ||
      oldWidget.reduceMotion != reduceMotion ||
      oldWidget.elasticMotion != elasticMotion ||
      oldWidget.backdropMode != backdropMode ||
      oldWidget.wallpaperBlurSigma != wallpaperBlurSigma ||
      oldWidget.isOverlay != isOverlay;
}

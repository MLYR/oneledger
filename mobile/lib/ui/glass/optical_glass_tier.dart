// 光学玻璃三档渲染枚举与降级决策器（无障碍/低内存/热路径/着色器就绪度）。
import 'package:flutter/foundation.dart';

/// OneLedger 三档光学玻璃渲染模式。
enum OpticalGlassTier {
  /// 完整有界背景采样与 Impeller SDF 折射 Shader。
  full,

  /// 轻量有界磨砂 + 主题底色 + 1px 高光描边（无重度折射）。
  light,

  /// 高不透明度纯色降级（减少透明度、高对比度、低内存降级或缺少 Shader/Impeller）。
  solid,
}

@immutable
class OpticalGlassResolution {
  const OpticalGlassResolution({
    required this.effectiveTier,
    required this.fallbackReason,
    required this.requestedTier,
  });

  final OpticalGlassTier effectiveTier;
  final OpticalGlassTier requestedTier;
  final String? fallbackReason;

  bool get isFallback => effectiveTier != requestedTier;
}

/// 按优先级将用户/宿主设置、系统无障碍策略与运行时 Shader 状态解析为实际渲染档位。
OpticalGlassResolution resolveOpticalGlassTier({
  required OpticalGlassTier requestedTier,
  required bool reduceTransparency,
  required bool highContrast,
  required bool lowRamDevice,
  required bool shaderReady,
  required bool nestedInsideGlass,
  bool frameBudgetDowngraded = false,
  bool hotPathActive = false,
  String? hotPathReason,
  bool contrastFallback = false,
}) {
  if (nestedInsideGlass) {
    return OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.solid,
      requestedTier: requestedTier,
      fallbackReason: 'nested_glass_prevented',
    );
  }
  if (reduceTransparency) {
    return OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.solid,
      requestedTier: requestedTier,
      fallbackReason: 'reduce_transparency',
    );
  }
  if (highContrast) {
    return OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.solid,
      requestedTier: requestedTier,
      fallbackReason: 'high_contrast',
    );
  }
  if (contrastFallback) {
    return OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.solid,
      requestedTier: requestedTier,
      fallbackReason: 'contrast_fallback',
    );
  }
  if (requestedTier == OpticalGlassTier.solid) {
    return const OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.solid,
      requestedTier: OpticalGlassTier.solid,
      fallbackReason: null,
    );
  }
  if (lowRamDevice) {
    return OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.solid,
      requestedTier: requestedTier,
      fallbackReason: 'low_ram_device',
    );
  }
  // 保留无障碍与输入法热路径的完整纯色覆盖；帧预算降级则保留磨砂透感与高光，仅关闭采样与折射。
  if (hotPathActive && hotPathReason != 'hot_scroll_fallback') {
    return OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.solid,
      requestedTier: requestedTier,
      fallbackReason: hotPathReason ?? 'hot_path_fallback',
    );
  }
  if (frameBudgetDowngraded) {
    return OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.light,
      requestedTier: requestedTier,
      fallbackReason: 'frame_budget_exceeded',
    );
  }
  if (hotPathActive && !shaderReady && requestedTier == OpticalGlassTier.full) {
    return const OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.light,
      requestedTier: OpticalGlassTier.full,
      fallbackReason: 'awaiting_settled_sample',
    );
  }
  if (requestedTier == OpticalGlassTier.full && !shaderReady) {
    // 着色器不可用时禁止用半透明纯色冒充 `full` 折射玻璃，诚实降级为 `solid`。
    return const OpticalGlassResolution(
      effectiveTier: OpticalGlassTier.solid,
      requestedTier: OpticalGlassTier.full,
      fallbackReason: 'shader_unavailable',
    );
  }
  return OpticalGlassResolution(
    effectiveTier: requestedTier,
    requestedTier: requestedTier,
    fallbackReason: null,
  );
}

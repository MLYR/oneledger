// 光学玻璃档位与帧预算自动降级控制器（实际着色器与纹理图集由 `prism_ui` 管理）。
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'optical_glass_frame_gate.dart';
import 'optical_glass_tier.dart';

/// 光学玻璃策略与帧预算降级控制器（由 `prism_ui` 负责实际着色器与纹理图集）。
class OpticalGlassHostController extends ChangeNotifier {
  OpticalGlassHostController({
    OpticalGlassTier requestedTier = OpticalGlassTier.full,
    this.forceShaderUnavailable = false,
    this.frameBudgetMs = 16.67,
    bool initialFrameBudgetDowngraded = false,
    bool initialPreferStandard = false,
    this.onDeviceCapDowngraded,
    int confirmationWindows = 3,
  })  : _requestedTier = requestedTier,
        _initialPreferStandard = initialPreferStandard,
        _preferStandard = initialPreferStandard,
        _frameGate = OpticalGlassFrameGate(
          frameBudgetMs: frameBudgetMs,
          initialDowngraded: initialFrameBudgetDowngraded,
          confirmationWindows: confirmationWindows,
        );

  final bool forceShaderUnavailable;
  final double frameBudgetMs;
  final VoidCallback? onDeviceCapDowngraded;
  final OpticalGlassFrameGate _frameGate;
  final bool _initialPreferStandard;

  bool _hotScrollActive = false;
  bool get hotScrollActive => _hotScrollActive;
  bool get frameBudgetDowngraded => _frameGate.isDowngraded;

  bool _preferStandard;
  bool get preferStandard => _preferStandard;
  OpticalGlassGateVerdict? get lastGateVerdict => _frameGate.lastVerdict;

  OpticalGlassTier _requestedTier;
  OpticalGlassTier get requestedTier => _requestedTier;

  bool _disposed = false;

  /// 写入单帧耗时并在超预算时两阶段降级：先切至 `preferStandard`，连续确认窗超标再锁定帧预算降级。
  void recordFrameDurationMs(double frameDurationMs) {
    if (_disposed) return;
    final wasDowngraded = _frameGate.isDowngraded;
    final verdict = _frameGate.onFrame(frameDurationMs);
    if (!wasDowngraded && _frameGate.isDowngraded) {
      onDeviceCapDowngraded?.call();
      notifyListeners();
    } else if (!_preferStandard && verdict?.downgraded == true) {
      _preferStandard = true;
      notifyListeners();
    }
  }

  /// 采集渲染管线帧耗时（取 build 与 raster 较大值作为瓶颈时长）。
  void recordFrameTimings(List<ui.FrameTiming> timings) {
    for (final timing in timings) {
      final build = timing.buildDuration.inMicroseconds;
      final raster = timing.rasterDuration.inMicroseconds;
      recordFrameDurationMs((build > raster ? build : raster) / 1000.0);
    }
  }

  void setHotScrollActive(bool active) {
    if (_disposed) return;
    _hotScrollActive = active;
  }

  void latchFrameBudgetDowngrade() {
    if (_disposed || _frameGate.isDowngraded) return;
    _frameGate.latchDowngrade();
    onDeviceCapDowngraded?.call();
    notifyListeners();
  }

  void resetFrameBudgetDowngrade() {
    if (_disposed) return;
    _frameGate.reset();
    _preferStandard = _initialPreferStandard;
    notifyListeners();
  }

  void setRequestedTier(OpticalGlassTier tier) {
    if (_requestedTier == tier) return;
    _requestedTier = tier;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

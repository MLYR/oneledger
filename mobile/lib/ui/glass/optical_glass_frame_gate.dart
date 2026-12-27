// 光学玻璃帧预算降级门禁：基于预热窗口、P90 耗时与掉帧率判定是否自动降级。
import 'package:flutter/foundation.dart';

/// 帧预算降级门禁常量（定义预热帧数、P90 阈值倍率与掉帧率上限）。
class OpticalGlassGatePolicy {
  const OpticalGlassGatePolicy._();

  static const int warmupFrames = 6;
  static const double p90BudgetFactor = 1.25;
  static const double droppedRatioLimit = 0.02;
  static const double droppedDurationFactor = 1.5;
  static const int sampleCount = 60;

  static double p90(List<double> samples) {
    if (samples.isEmpty) return 0.0;
    final sorted = List<double>.from(samples)..sort();
    final idx = ((sorted.length * 0.9).ceil() - 1).clamp(0, sorted.length - 1);
    return sorted[idx];
  }

  static OpticalGlassGateVerdict evaluate({
    required List<double> samples,
    required double frameBudgetMs,
  }) {
    final p90Ms = p90(samples);
    final droppedCutoff = frameBudgetMs * droppedDurationFactor;
    final droppedCount = samples.where((v) => v > droppedCutoff).length;
    final droppedRatio = samples.isEmpty ? 0.0 : droppedCount / samples.length;
    final downgraded =
        p90Ms > frameBudgetMs * p90BudgetFactor ||
        droppedRatio > droppedRatioLimit;
    return OpticalGlassGateVerdict(
      downgraded: downgraded,
      p90Ms: p90Ms,
      droppedRatio: droppedRatio,
      sampleCount: samples.length,
      frameBudgetMs: frameBudgetMs,
    );
  }
}

@immutable
class OpticalGlassGateVerdict {
  const OpticalGlassGateVerdict({
    required this.downgraded,
    required this.p90Ms,
    required this.droppedRatio,
    required this.sampleCount,
    required this.frameBudgetMs,
  });

  final bool downgraded;
  final double p90Ms;
  final double droppedRatio;
  final int sampleCount;
  final double frameBudgetMs;
}

/// 保留单窗口评估结论；实时合成器可要求连续多个窗口超标后再放弃折射图集，防止偶发抖动误降级。
class OpticalGlassFrameGate {
  OpticalGlassFrameGate({
    this.frameBudgetMs = 16.67,
    bool initialDowngraded = false,
    this.confirmationWindows = 1,
  }) : assert(confirmationWindows >= 1),
       _downgraded = initialDowngraded;

  final int confirmationWindows;
  int _failedWindows = 0;

  final double frameBudgetMs;
  final List<double> _samples = <double>[];
  int _warmupSeen = 0;
  bool _downgraded;
  OpticalGlassGateVerdict? _lastVerdict;

  bool get isDowngraded => _downgraded;
  OpticalGlassGateVerdict? get lastVerdict => _lastVerdict;

  OpticalGlassGateVerdict? onFrame(double frameDurationMs) {
    if (!frameDurationMs.isFinite || frameDurationMs <= 0) return null;
    if (_downgraded) return null;
    if (_warmupSeen < OpticalGlassGatePolicy.warmupFrames) {
      _warmupSeen++;
      return null;
    }
    _samples.add(frameDurationMs);
    if (_samples.length < OpticalGlassGatePolicy.sampleCount) {
      return null;
    }
    final verdict = OpticalGlassGatePolicy.evaluate(
      samples: _samples,
      frameBudgetMs: frameBudgetMs,
    );
    _samples.clear();
    _lastVerdict = verdict;
    _failedWindows = verdict.downgraded ? _failedWindows + 1 : 0;
    if (_failedWindows >= confirmationWindows) _downgraded = true;
    return verdict;
  }

  void latchDowngrade() {
    _downgraded = true;
  }

  void reset() {
    _failedWindows = 0;
    _warmupSeen = 0;
    _samples.clear();
    _downgraded = false;
    _lastVerdict = null;
  }
}

/// 设备帧预算降级状态的持久化抽象，供控制器重建或冷启动后沿用降级结论。
abstract class GlassDeviceCapPersistence {
  bool get isFrameBudgetDowngraded;

  Future<void> markFrameBudgetDowngraded();

  Future<void> clearFrameBudgetDowngrade();
}

class InMemoryGlassDeviceCapPersistence implements GlassDeviceCapPersistence {
  InMemoryGlassDeviceCapPersistence({bool initialDowngraded = false})
    : _downgraded = initialDowngraded;

  bool _downgraded;

  @override
  bool get isFrameBudgetDowngraded => _downgraded;

  @override
  Future<void> markFrameBudgetDowngraded() async {
    _downgraded = true;
  }

  @override
  Future<void> clearFrameBudgetDowngrade() async {
    _downgraded = false;
  }
}

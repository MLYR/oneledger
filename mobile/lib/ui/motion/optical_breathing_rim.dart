// 光学呼吸描边动效：在独立 `RepaintBoundary` 中以低幅度余弦量化重绘，随生命周期即时暂停。
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 克制的低幅度呼吸描边，严格绑定真实运行中/选中实例；
/// 置于独立 [RepaintBoundary] 内，确保帧更新不会连带重建或重绘整屏。
///
/// 满足以下任一条件时立即停止 Ticker：
/// - [isRunning] 变为 false（停止 / 断连 / 不可用 / 异常）
/// - [isVisible] 变为 false（滚出视口 / 被遮挡）
/// - [reduceMotion] 或系统 `disableAnimations` 为 true
/// - 应用离开 [AppLifecycleState.resumed] 前台态
class OpticalBreathingRim extends StatefulWidget {
  const OpticalBreathingRim({
    super.key,
    required this.isRunning,
    required this.accentColor,
    required this.staticBorderColor,
    required this.borderRadius,
    required this.child,
    this.isVisible = true,
    this.reduceMotion = false,
  });

  final bool isRunning;
  final Color accentColor;
  final Color staticBorderColor;
  final double borderRadius;
  final bool isVisible;
  final bool reduceMotion;
  final Widget child;

  @override
  State<OpticalBreathingRim> createState() => OpticalBreathingRimState();
}

@visibleForTesting
class OpticalBreathingRimState extends State<OpticalBreathingRim>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  // 将 3.2s 缓慢呼吸余弦量化到 1% 透明度步进，使常驻重绘降至约 20fps，避免 120Hz 反复刷新玻璃图集。
  final ValueNotifier<double> _wave = ValueNotifier<double>(0.24);
  bool _appResumed = true;
  int _paintNotifications = 0;

  bool get isAnimating => _controller.isAnimating;

  @visibleForTesting
  int get debugPaintNotificationCount => _paintNotifications;

  double _quantizedWave(double progress) {
    final raw = 0.24 + 0.32 * (0.5 - 0.5 * math.cos(progress * math.pi * 2));
    return (raw * 100.0).round() / 100.0;
  }

  void _syncWave() {
    final next = _quantizedWave(_controller.value);
    if (_wave.value != next) {
      _paintNotifications++;
      _wave.value = next;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..addListener(_syncWave);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant OpticalBreathingRim oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextResumed = state == AppLifecycleState.resumed;
    if (_appResumed != nextResumed) {
      _appResumed = nextResumed;
      _syncTicker();
    }
  }

  void _syncTicker() {
    final systemDisable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final shouldAnimate =
        widget.isRunning &&
        widget.isVisible &&
        !widget.reduceMotion &&
        !systemDisable &&
        _appResumed;
    if (shouldAnimate) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      if (!widget.isRunning || widget.reduceMotion || systemDisable) {
        _controller.value = 0.0;
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_syncWave);
    _controller.dispose();
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _BreathingRimPainter(
                  wave: _wave,
                  isRunning: widget.isRunning,
                  reduceMotion:
                      widget.reduceMotion ||
                      (MediaQuery.maybeDisableAnimationsOf(context) ?? false),
                  accentColor: widget.accentColor,
                  staticBorderColor: widget.staticBorderColor,
                  borderRadius: widget.borderRadius,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BreathingRimPainter extends CustomPainter {
  _BreathingRimPainter({
    required this.wave,
    required this.isRunning,
    required this.reduceMotion,
    required this.accentColor,
    required this.staticBorderColor,
    required this.borderRadius,
  }) : super(repaint: wave);

  final ValueNotifier<double> wave;
  final bool isRunning;
  final bool reduceMotion;
  final Color accentColor;
  final Color staticBorderColor;
  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.75),
      Radius.circular(borderRadius),
    );

    if (!isRunning) {
      final staticPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = staticBorderColor;
      canvas.drawRRect(rrect, staticPaint);
      return;
    }

    // 克制呼吸透明度区间 0.24..0.56，避免整卡闪烁频闪。
    final alpha = reduceMotion ? 0.42 : wave.value;

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          accentColor.withValues(alpha: alpha),
          accentColor.withValues(alpha: alpha * 0.35),
          staticBorderColor,
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);

    // 顶部边缘 1.5px 柔和光学高光反射线。
    final topCatch = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..shader =
          LinearGradient(
            colors: [
              accentColor.withValues(alpha: 0.0),
              accentColor.withValues(alpha: (alpha + 0.18).clamp(0.0, 0.78)),
              accentColor.withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromLTWH(borderRadius, 0, size.width - borderRadius * 2, 2),
          );
    canvas.drawLine(
      Offset(borderRadius + 6, 1.0),
      Offset(math.max(borderRadius + 6, size.width - borderRadius - 6), 1.0),
      topCatch,
    );
  }

  @override
  bool shouldRepaint(covariant _BreathingRimPainter oldDelegate) =>
      oldDelegate.isRunning != isRunning ||
      oldDelegate.reduceMotion != reduceMotion ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.staticBorderColor != staticBorderColor ||
      oldDelegate.borderRadius != borderRadius;
}

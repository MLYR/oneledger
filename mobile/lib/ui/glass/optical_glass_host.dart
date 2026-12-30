// 光学玻璃全局宿主与策略解析器：统一管理无障碍、软键盘热路径、嵌套防重采样与帧率降级。
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../theme/optical_tokens.dart';
import 'optical_glass_controller.dart';

export 'optical_glass_controller.dart';

part 'optical_glass_pane.dart';

/// 向下游子树分发当前生效的玻璃渲染策略与纹理采集状态。
class _GlassPolicy extends InheritedWidget {
  const _GlassPolicy({
    required this.controller,
    required this.resolution,
    required this.capturing,
    required super.child,
  });

  final OpticalGlassHostController controller;
  final OpticalGlassResolution resolution;
  final bool capturing;

  static _GlassPolicy? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlassPolicy>();

  @override
  bool updateShouldNotify(_GlassPolicy old) =>
      controller != old.controller ||
      capturing != old.capturing ||
      resolution.requestedTier != old.resolution.requestedTier ||
      resolution.effectiveTier != old.resolution.effectiveTier ||
      resolution.fallbackReason != old.resolution.fallbackReason;
}

/// 应用级玻璃渲染舞台：监听系统键盘弹出、手指在途拖拽与帧耗时回调，动态调度 `prism_ui` 质量档。
class PrismGlassStage extends StatefulWidget {
  const PrismGlassStage({
    super.key,
    this.appBuilder,
    required this.controller,
    required this.reduceTransparency,
    required this.highContrast,
    required this.lowRamDevice,
    required this.child,
    this.autoAttachFrameMetrics = true,
    this.refractionEnabled = true,
  });

  final OpticalGlassHostController controller;
  final Widget child;
  final bool reduceTransparency, highContrast, lowRamDevice;
  final bool autoAttachFrameMetrics, refractionEnabled;
  final Widget Function(prism.LiquidGlassQuality?, Widget)? appBuilder;

  @override
  State<PrismGlassStage> createState() => _PrismGlassStageState();
}

class _PrismGlassStageState extends State<PrismGlassStage>
    with WidgetsBindingObserver {
  bool _keyboard = false;
  bool _keyboardSynced = false;
  final _inFlight = <int>{};

  void _begin(PointerDownEvent event) {
    if (!widget.controller.frameBudgetDowngraded) {
      _inFlight.add(event.pointer);
    }
  }

  void _end(PointerEvent event) {
    if (_inFlight.remove(event.pointer) &&
        _inFlight.isEmpty &&
        widget.controller.frameBudgetDowngraded &&
        mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.autoAttachFrameMetrics) {
      SchedulerBinding.instance.addTimingsCallback(_timings);
    }
  }

  @override
  void didUpdateWidget(PrismGlassStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoAttachFrameMetrics != oldWidget.autoAttachFrameMetrics) {
      if (widget.autoAttachFrameMetrics) {
        SchedulerBinding.instance.addTimingsCallback(_timings);
      } else {
        SchedulerBinding.instance.removeTimingsCallback(_timings);
      }
    }
  }

  void _timings(List<ui.FrameTiming> timings) {
    if (mounted && widget.controller.requestedTier != OpticalGlassTier.solid) {
      widget.controller.recordFrameTimings(timings);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 仅在首次挂载时同步一次真实视口键盘态，后续统一由 didChangeMetrics 状态翻转驱动。
    if (!_keyboardSynced) {
      _keyboardSynced = true;
      _keyboard = (View.maybeOf(context)?.viewInsets.bottom ?? 0.0) > 0;
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final visible = (View.maybeOf(context)?.viewInsets.bottom ?? 0.0) > 0;
    if (_keyboard != visible) setState(() => _keyboard = visible);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.autoAttachFrameMetrics) {
      SchedulerBinding.instance.removeTimingsCallback(_timings);
    }
    super.dispose();
  }

  bool _onScroll(ScrollNotification event) {
    if (event.depth != 0) return false;
    if (event is ScrollStartNotification ||
        event is UserScrollNotification &&
            event.direction != ScrollDirection.idle) {
      widget.controller.setHotScrollActive(true);
    } else if (event is ScrollEndNotification) {
      widget.controller.setHotScrollActive(false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final high = widget.highContrast || MediaQuery.highContrastOf(context);
    // 仅消费 didChangeMetrics 维护的布尔态 _keyboard，严禁直接订阅 MediaQuery.viewInsetsOf，避免键盘动画逐帧重建根应用。
    final keyboard = _keyboard;
    final plain = widget.reduceTransparency ||
        (!high && OpticalTheme.plainSurfacesOf(context));
    final reduce = OpticalTheme.motionOff(context);

    return ListenableBuilder(
      listenable: controller,
      child: Listener(
        onPointerDown: _begin,
        onPointerUp: _end,
        onPointerCancel: _end,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
      ),
      builder: (context, child) {
        final requested = controller.requestedTier;
        // 手指按住期间推迟帧预算降级切换，等全部触点抬起后再重绘，避免手势中突变闪烁。
        final budgetLimited =
            controller.frameBudgetDowngraded && _inFlight.isEmpty;
        final resolution = resolveOpticalGlassTier(
          requestedTier: requested,
          reduceTransparency: plain,
          highContrast: high,
          lowRamDevice: widget.lowRamDevice,
          shaderReady: !controller.forceShaderUnavailable,
          nestedInsideGlass: false,
          frameBudgetDowngraded: budgetLimited,
          hotPathActive: keyboard,
          hotPathReason: 'ime_window_fallback',
        );
        final full = resolution.effectiveTier == OpticalGlassTier.full &&
            widget.refractionEnabled;
        final capturing =
            resolution.effectiveTier != OpticalGlassTier.solid &&
            !budgetLimited;
        final quality = full && !controller.preferStandard
            ? prism.LiquidGlassQuality.ultra
            : prism.LiquidGlassQuality.standard;
        return _GlassPolicy(
          controller: controller,
          resolution: !widget.refractionEnabled &&
                  resolution.effectiveTier == OpticalGlassTier.full
              ? OpticalGlassResolution(
                  requestedTier: requested,
                  effectiveTier: OpticalGlassTier.light,
                  fallbackReason: 'refraction_disabled',
                )
              : resolution,
          capturing: capturing,
          child: widget.appBuilder?.call(capturing ? quality : null, child!) ??
              prism.LiquidGlassScope(
                enabled: full && !reduce,
                quality: quality,
                child: prism.LiquidGlassHost(enabled: capturing, child: child!),
              ),
        );
      },
    );
  }
}

/// 防止嵌套玻璃面板发生二次背景采样。
class OpticalGlassGroup extends InheritedWidget {
  const OpticalGlassGroup({
    super.key,
    required this.isInsideGlass,
    required super.child,
  });

  final bool isInsideGlass;

  static bool isNested(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<OpticalGlassGroup>()
          ?.isInsideGlass ??
      false;

  @override
  bool updateShouldNotify(OpticalGlassGroup oldWidget) =>
      oldWidget.isInsideGlass != isInsideGlass;
}

/// 共享给实时预览卡片的光学玻璃布局适配器。
class OpticalGlassHost extends StatelessWidget {
  const OpticalGlassHost({
    super.key,
    required this.controller,
    required this.backdrop,
    required this.overlay,
    this.reduceTransparency = false,
    this.highContrast = false,
    this.lowRamDevice = false,
    this.sizeToOverlay = false,
    this.autoAttachFrameMetrics = true,
  });

  final OpticalGlassHostController controller;
  final Widget backdrop, overlay;
  final bool reduceTransparency, highContrast, lowRamDevice;
  final bool sizeToOverlay, autoAttachFrameMetrics;

  static void retryFrameBudget(BuildContext context) {
    context
        .getInheritedWidgetOfExactType<_GlassPolicy>()
        ?.controller
        .resetFrameBudgetDowngrade();
  }

  static bool usesFrost(BuildContext context) =>
      _GlassPolicy.of(context)?.resolution.effectiveTier ==
      OpticalGlassTier.light;

  static bool admitsTrack(BuildContext context) =>
      prism.LiquidGlassScope.of(context) && admitsFrost(context);

  static bool admitsFrost(BuildContext context) =>
      (_GlassPolicy.of(context)?.capturing ?? false) &&
      !OpticalGlassGroup.isNested(context);

  /// 综合嵌套状态、对比度与当前宿主策略，解析单个玻璃容器的实际渲染档位。
  static OpticalGlassResolution resolve(
    BuildContext context,
    OpticalGlassTier? override,
  ) {
    final policy = _GlassPolicy.of(context);
    final original = policy?.resolution;
    final tier = override ?? original?.requestedTier ?? OpticalGlassTier.solid;
    if (OpticalGlassGroup.isNested(context)) {
      return OpticalGlassResolution(
        requestedTier: tier,
        effectiveTier: OpticalGlassTier.solid,
        fallbackReason: 'nested_glass_prevented',
      );
    }
    if (original == null || tier == OpticalGlassTier.solid) {
      return OpticalGlassResolution(
        requestedTier: tier,
        effectiveTier: OpticalGlassTier.solid,
        fallbackReason: tier == OpticalGlassTier.solid ? null : 'no_glass_host',
      );
    }
    if (original.effectiveTier == OpticalGlassTier.solid) return original;
    final theme = OpticalTheme.of(context);
    final alpha = tier == OpticalGlassTier.full
        ? (theme.isDark ? .47 : .58)
        : (theme.isDark ? .71 : .79);
    if (!theme.supportsTranslucentGlass(glassAlpha: alpha)) {
      return OpticalGlassResolution(
        requestedTier: tier,
        effectiveTier: OpticalGlassTier.solid,
        fallbackReason: 'contrast_fallback',
      );
    }
    if (tier == OpticalGlassTier.light &&
        original.effectiveTier == OpticalGlassTier.full) {
      return const OpticalGlassResolution(
        requestedTier: OpticalGlassTier.light,
        effectiveTier: OpticalGlassTier.light,
        fallbackReason: null,
      );
    }
    return original;
  }

  /// 结合运行时 `ImageFilter.isShaderFilterSupported`（Impeller 着色器支持度）修正最终呈现档位。
  static OpticalGlassResolution rendered(OpticalGlassResolution resolution) =>
      resolution.effectiveTier == OpticalGlassTier.full &&
              !ui.ImageFilter.isShaderFilterSupported
          ? OpticalGlassResolution(
              requestedTier: resolution.requestedTier,
              effectiveTier: OpticalGlassTier.light,
              fallbackReason: 'impeller_unavailable',
            )
          : resolution;

  @override
  Widget build(BuildContext context) {
    final stack = Stack(
      fit: sizeToOverlay ? StackFit.passthrough : StackFit.expand,
      children: [
        if (sizeToOverlay) Positioned.fill(child: backdrop) else backdrop,
        overlay,
      ],
    );
    if (_GlassPolicy.of(context) != null) return stack;
    return PrismGlassStage(
      controller: controller,
      reduceTransparency: reduceTransparency,
      highContrast: highContrast,
      lowRamDevice: lowRamDevice,
      autoAttachFrameMetrics: autoAttachFrameMetrics,
      child: stack,
    );
  }
}

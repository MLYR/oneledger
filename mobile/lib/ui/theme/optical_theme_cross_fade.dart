// Adapted from prism_ui 0.1.3 lib/theme_cross_fade.dart by chen08209.
// Licensed under GPL-3.0; see assets/licenses/prism_ui-NOTICE.txt and prism_ui-LICENSE.txt.
// 主题切换快照淡出转场：截取切换前帧纹理并按 `dstOut + plus` 平滑交叉淡入新主题。

import 'dart:ui' as ui show Image, PictureRasterizationException;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

/// 比较两份 `prism.ThemeData` 的核心视觉语义是否一致（弥补 upstream 未重写 `operator ==` 导致每帧误触发截屏）。
bool _isSamePrismTheme(prism.ThemeData a, prism.ThemeData b) =>
    identical(a, b) ||
    (a.brightness == b.brightness &&
        a.scaffoldBackgroundColor == b.scaffoldBackgroundColor &&
        a.fontFamily == b.fontFamily &&
        a.colorScheme == b.colorScheme &&
        a.elevatedColorScheme == b.elevatedColorScheme);

/// 切换主题时抓取上一帧快照并平滑淡出，避免整棵 Widget 树闪动重建。
class OpticalThemeCrossFade extends StatefulWidget {
  const OpticalThemeCrossFade({
    super.key,
    required this.theme,
    required this.animationsDisabled,
    required this.child,
  });

  /// 供回归测试校验键盘动画与非主题重建期间不会误触发全屏 `toImageSync` 截屏。
  @visibleForTesting
  static int debugCaptureAttempts = 0;

  final prism.ThemeData theme;
  final bool animationsDisabled;
  final Widget child;

  @override
  State<OpticalThemeCrossFade> createState() => _OpticalThemeCrossFadeState();
}

class _OpticalThemeCrossFadeState extends State<OpticalThemeCrossFade>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: prism.kThemeAnimationDuration,
  )..addStatusListener(_onStatus);
  final _boundary = GlobalKey();
  ui.Image? _snapshot;
  Size? _snapshotSize;

  @override
  void didUpdateWidget(OpticalThemeCrossFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isSamePrismTheme(widget.theme, oldWidget.theme)) {
      _capturePreviousFrame();
    } else if (widget.animationsDisabled && !oldWidget.animationsDisabled) {
      _progress.stop();
      _drop();
    }
  }

  // 仅在前台且未禁用动画时同步捕获旧帧，避免后台不可见时触发无效栅格化。
  void _capturePreviousFrame() {
    OpticalThemeCrossFade.debugCaptureAttempts += 1;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final boundary = _boundary.currentContext?.findRenderObject();
    final canAnimate = !widget.animationsDisabled &&
        lifecycle != AppLifecycleState.hidden &&
        lifecycle != AppLifecycleState.paused &&
        lifecycle != AppLifecycleState.detached;
    final image = canAnimate && boundary is _RenderThemeFade
        ? boundary.capture(MediaQuery.devicePixelRatioOf(context))
        : null;

    _progress.stop();
    _drop();
    if (image != null && boundary is _RenderThemeFade) {
      _snapshot = image;
      _snapshotSize = boundary.size;
      _progress.forward(from: 0);
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      setState(_drop);
    }
  }

  void _drop() {
    _snapshot?.dispose();
    _snapshot = null;
    _snapshotSize = null;
  }

  @override
  void dispose() {
    _progress.dispose();
    _drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ThemeFadeBoundary(
        key: _boundary,
        snapshot: _snapshot,
        snapshotSize: _snapshotSize,
        progress: _progress,
        child: RepaintBoundary(child: widget.child),
      );
}

class _ThemeFadeBoundary extends SingleChildRenderObjectWidget {
  const _ThemeFadeBoundary({
    required super.key,
    required this.snapshot,
    required this.snapshotSize,
    required this.progress,
    required super.child,
  });

  final ui.Image? snapshot;
  final Size? snapshotSize;
  final Animation<double> progress;

  @override
  _RenderThemeFade createRenderObject(BuildContext context) =>
      _RenderThemeFade(progress)..updateSnapshot(snapshot, snapshotSize);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderThemeFade renderObject,
  ) {
    renderObject.updateSnapshot(snapshot, snapshotSize);
  }
}

class _RenderThemeFade extends RenderProxyBox {
  _RenderThemeFade(this._progress);

  final Animation<double> _progress;
  ui.Image? _snapshot;
  Size? _snapshotSize;
  Size? _lastPaintedSize;

  @override
  bool get isRepaintBoundary => true;

  void updateSnapshot(ui.Image? value, Size? logicalSize) {
    if (identical(value, _snapshot) && logicalSize == _snapshotSize) return;
    _snapshot = value;
    _snapshotSize = logicalSize;
    markNeedsPaint();
  }

  /// 校验尺寸边界并同步抓取当前 `OffsetLayer` 快照；失败时返回 null 静默跳过动画。
  ui.Image? capture(double pixelRatio) {
    final snapshotLayer = layer;
    if (!attached ||
        !hasSize ||
        snapshotLayer is! OffsetLayer ||
        !snapshotLayer.attached ||
        _lastPaintedSize != size ||
        !size.isFinite ||
        size.isEmpty ||
        !pixelRatio.isFinite ||
        pixelRatio <= 0) {
      return null;
    }
    final width = size.width * pixelRatio;
    final height = size.height * pixelRatio;
    const maxDimension = 0x7FFFFFFF;
    if (!width.isFinite ||
        !height.isFinite ||
        width <= 0 ||
        height <= 0 ||
        width > maxDimension ||
        height > maxDimension) {
      return null;
    }
    try {
      return snapshotLayer.toImageSync(
        Offset.zero & size,
        pixelRatio: pixelRatio,
      );
    } on ui.PictureRasterizationException {
      return null;
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _progress.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _lastPaintedSize = null;
    _progress.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    _lastPaintedSize = size;
    final image = _snapshot;
    final weight = 1 - _progress.value;
    if (image == null || weight <= 0 || size != _snapshotSize) return;
    final rect = offset & size;
    final fade = Color.fromRGBO(0, 0, 0, weight);
    // 先按残余权重挖空新帧透明度，再以 additive 叠加旧帧快照，避免双层半透明发灰。
    context.canvas
      ..drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..color = fade,
      )
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        rect,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = fade
          ..filterQuality = FilterQuality.low,
      );
  }
}

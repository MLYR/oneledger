// 滑动折射弹性透镜分段标签组件（透镜随手势物理移动，文字与语义槽位原地不动）。
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show HorizontalDragGestureRecognizer;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../motion/motion_tokens.dart';
import '../theme/optical_tokens.dart';
import 'dock_optics.dart';

part 'traveling_glass_segments.dart';

/// 滑动折射弹性透镜分段标签（仅透镜随手势物理移动，文字与语义槽位原地不动）。
class TravelingGlassTabs extends StatefulWidget {
  const TravelingGlassTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.itemKeys,
    this.leading,
    this.enabled = true,
    this.compact = false,
    this.reduceMotion = false,
    this.refractionEnabled = true,
  }) : assert(itemKeys == null || itemKeys.length == labels.length);

  final List<String> labels;
  final List<Key?>? itemKeys;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget Function(int, Color)? leading;
  final bool enabled, compact, reduceMotion, refractionEnabled;

  @override
  State<TravelingGlassTabs> createState() => _TravelingGlassTabsState();
}

class _TravelingGlassTabsState extends State<TravelingGlassTabs> {
  static const _inset = 2 * DockOptics.padding;
  final _drag = ValueNotifier<double?>(null);
  final _scroll = ScrollController(keepScrollOffset: false);
  (int, double, double)? _revealed;
  (double, double)? _metrics;
  int? _pointer;
  bool _dragging = false;

  void _cancel() {
    if (!mounted) return;
    _pointer = null;
    _dragging = false;
    _drag.value = null;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _drag.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _metrics = null;
  }

  @override
  void didUpdateWidget(TravelingGlassTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    final relabeled = !listEquals(oldWidget.labels, widget.labels);
    if (relabeled ||
        oldWidget.compact != widget.compact ||
        (oldWidget.leading == null) != (widget.leading == null)) {
      _metrics = null;
    }
    if (relabeled ||
        oldWidget.selectedIndex != widget.selectedIndex ||
        !widget.enabled) {
      _cancel();
    }
  }

  // 窄屏横向滚动时，确保当前选中项自动滚入可视区域。
  void _reveal(int index, double pitch, double viewport) {
    final spec = (index, pitch, viewport);
    if (_revealed == spec || index < 0) return;
    _revealed = spec;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _revealed != spec || !_scroll.hasClients) return;
      final first = pitch * index;
      final last = first + pitch + 2 * _inset;
      final offset = _scroll.offset;
      if (first >= offset && last <= offset + viewport) return;
      _scroll.jumpTo(
        (first + (pitch - viewport) / 2 + _inset).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.labels;
    if (labels.isEmpty) return const SizedBox.shrink();
    final still = widget.reduceMotion || OpticalTheme.motionOff(context);
    final elastic = !still && OpticalTheme.elasticOf(context);
    final optics = DockOptics.of(
      context,
      enabled: widget.enabled && !still && widget.refractionEnabled,
    );
    final liquid = optics.liquid;
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final style = (widget.compact
            ? prism.AppTextStyle.footnote
            : prism.AppTextStyle.subheadline)
        .of(context, emphasized: true)
        .copyWith(
          inherit: false,
          locale: OpticalThemeData.uiLocale,
          leadingDistribution: TextLeadingDistribution.even,
        );
    final count = labels.length;
    final index = widget.selectedIndex;

    final (minimumWidth, height) = _metrics ??= _measureTabTrack(
      labels: labels,
      style: style,
      direction: direction,
      scaler: scaler,
      hasLeading: widget.leading != null,
      compact: widget.compact,
    );
    final minTrack = minimumWidth * count + 2 * _inset;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport =
            constraints.hasBoundedWidth ? constraints.maxWidth : minTrack;
        final narrow = viewport < minTrack;
        final width = math.max(viewport, minTrack);
        final pitch = (width - 2 * _inset) / count;
        if (narrow) {
          _reveal(index, pitch, viewport);
        } else {
          _revealed = null;
        }
        final rtl = direction == TextDirection.rtl;
        // 镜像反转 RTL 横坐标，将指针位置映射为连续槽位索引。
        double slot(Offset local) {
          final x = rtl ? width - local.dx : local.dx;
          return ((x - _inset) / pitch - .5).clamp(0.0, count - 1.0);
        }

        void move(Offset local) {
          if (_pointer == null || !mounted) return;
          _dragging = true;
          _drag.value = slot(local);
        }

        void activate(int next) {
          if (widget.enabled && next != widget.selectedIndex) {
            widget.onSelected(next);
          }
        }

        void commit(DragEndDetails _) {
          if (!_dragging || !mounted) return;
          final target = _drag.value?.round();
          _cancel();
          if (target != null) activate(target);
        }

        Widget label(int i, Color color, {bool inside = false}) =>
            _buildTabLabel(
              text: labels[i],
              index: i,
              color: color,
              style: style,
              scaler: scaler,
              leading: widget.leading,
              inside: inside,
            );

        Widget row(Widget Function(int) item) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (var i = 0; i < count; i++) Expanded(child: item(i))],
            );

        final outside = Padding(
          padding: const EdgeInsets.symmetric(horizontal: _inset),
          child: row(
            (i) => prism.PressSurface(
              fill: const Color(0x00000000),
              shape: prism.AppShape.full,
              look: prism.PressLook.none,
              childFills: true,
              onPressed: widget.enabled ? () => activate(i) : null,
              child: label(i, optics.outsideInk),
            ),
          ),
        );
        final inside = List.generate(
          count,
          (i) => label(i, optics.selectedInk, inside: true),
        );
        final raisedInk = liquid
            ? List.generate(
                count,
                (i) => label(i, optics.liftedInk, inside: true),
              )
            : inside;

        Widget paint(double position, double lift) {
          final rise = DockOptics.growth * lift;
          final start = DockOptics.padding + pitch * position - rise;
          final top = DockOptics.padding - rise;
          final span = pitch + 2 * (DockOptics.padding + rise);
          final box = Rect.fromLTWH(
            rtl ? width - start - span : start,
            top,
            span,
            height - 2 * top,
          );
          final selected = position >= 0;
          final foreground = lift > 0 ? raisedInk : inside;
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              optics.rail(box.center, lift),
              _TrackInk(
                clipper: selected ? _OutsideLens(box) : null,
                child: outside,
              ),
              if (selected)
                PositionedDirectional(
                  start: start,
                  top: top,
                  bottom: top,
                  width: span,
                  child: IgnorePointer(
                    child: optics.marker(
                      lift,
                      key: const ValueKey('glass_tabs_marker'),
                      child: ClipPath(
                        key: const ValueKey('glass_tabs_ink_clip'),
                        clipper: const ShapeBorderClipper(
                          shape: prism.AppShape.full,
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          // 反向偏移全宽文字行并裁切在透镜胶囊内，实现折射放大对齐效果。
                          children: [
                            PositionedDirectional(
                              start: _inset - start,
                              top: -top,
                              width: pitch * count,
                              height: height,
                              child: row(
                                (i) => Transform.scale(
                                  scale: 1 + .16 * lift,
                                  child: foreground[i],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        }

        final track = SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                child: ExcludeSemantics(
                  child: ValueListenableBuilder<double?>(
                    valueListenable: _drag,
                    builder: (context, preview, _) {
                      final target = preview ?? index.toDouble();
                      return TweenAnimationBuilder<double>(
                        tween: Tween(end: target),
                        duration: still || _dragging || target < 0 || index < 0
                            ? Duration.zero
                            : (elastic ? DockOptics.travelTime : OpticalMotion.axisIn),
                        curve: elastic ? DockOptics.travel : OpticalMotion.enterCurve,
                        builder: (context, position, _) {
                          final lifted = liquid &&
                              target >= 0 &&
                              (preview != null ||
                                  (position - target).abs() > .04);
                          return TweenAnimationBuilder<double>(
                            tween: Tween(end: lifted ? 1.0 : 0.0),
                            duration:
                                liquid ? DockOptics.liftTime : Duration.zero,
                            curve: DockOptics.lift,
                            builder: (context, lift, _) => paint(
                              target < 0
                                  ? -1
                                  : position.clamp(0.0, count - 1.0),
                              liquid && target >= 0 ? lift.clamp(0.0, 1.0) : 0,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _inset),
                child: row(
                  (i) => _SegmentSlot(
                    key: widget.itemKeys?[i],
                    label: labels[i],
                    enabled: widget.enabled,
                    selected: i == index,
                    onActivate: () => activate(i),
                  ),
                ),
              ),
            ],
          ),
        );

        // 窄屏且单格过宽时仅允许从当前选中项起拖，避免与外层横向滚动手势冲突。
        bool slides(Offset point) =>
            !narrow || (pitch <= viewport - 48 && slot(point).round() == index);
        final interactive = prism.ElasticPress(
          enabled: liquid && !narrow && elastic,
          pullPastEdges: true,
          child: Listener(
            onPointerDown: (event) {
              if (!widget.enabled ||
                  _pointer != null ||
                  !slides(event.localPosition)) {
                return;
              }
              _pointer = event.pointer;
              if (liquid) {
                _drag.value = slot(event.localPosition).roundToDouble();
              }
            },
            onPointerCancel: (event) {
              if (event.pointer == _pointer) _cancel();
            },
            onPointerUp: (event) {
              if (event.pointer == _pointer && !_dragging) _cancel();
            },
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              gestures: {
                _SlideGesture:
                    GestureRecognizerFactoryWithHandlers<_SlideGesture>(
                  _SlideGesture.new,
                  (gesture) {
                    gesture.accepts = (point) =>
                        widget.enabled && slides(point);
                    gesture.onStart = (d) => move(d.localPosition);
                    gesture.onUpdate = (d) => move(d.localPosition);
                    gesture.onCancel = _cancel;
                    gesture.onEnd = commit;
                  },
                ),
              },
              child: track,
            ),
          ),
        );
        return narrow
            ? SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                child: interactive,
              )
            : interactive;
      },
    );
  }
}

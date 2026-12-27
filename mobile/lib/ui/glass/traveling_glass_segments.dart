// `TravelingGlassTabs` 拆分部分：轨道度量、标签构建、泛型选择器与无障碍/键盘焦点槽位。
part of 'traveling_glass_tabs.dart';

/// 依据最长标签文本宽度与图标占位计算单格最小宽度及轨道高度。
(double, double) _measureTabTrack({
  required List<String> labels,
  required TextStyle style,
  required TextDirection direction,
  required TextScaler scaler,
  required bool hasLeading,
  required bool compact,
}) {
  final iconSpace = hasLeading ? 24.0 : 0.0;
  var minimumWidth = 48.0;
  var height = compact ? 48.0 : 56.0;
  for (final label in labels.toSet()) {
    final measure = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    minimumWidth = math.max(
      minimumWidth,
      measure.width.ceilToDouble() + iconSpace + 12,
    );
    height = math.max(height, measure.height + 18);
    measure.dispose();
  }
  return (minimumWidth, height);
}

Widget _buildTabLabel({
  required String text,
  required int index,
  required Color color,
  required TextStyle style,
  required TextScaler scaler,
  required Widget Function(int, Color)? leading,
  required bool inside,
}) {
  final textStyle = style.copyWith(color: color);
  final title = inside
      ? RichText(
          textAlign: TextAlign.center,
          locale: OpticalThemeData.uiLocale,
          textScaler: scaler,
          softWrap: false,
          maxLines: 1,
          text: TextSpan(text: text, style: textStyle),
        )
      : Text(
          text,
          textAlign: TextAlign.center,
          locale: OpticalThemeData.uiLocale,
          textScaler: scaler,
          softWrap: false,
          maxLines: 1,
          style: textStyle,
        );
  return Center(
    child: leading == null
        ? title
        : Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              SizedBox.square(
                dimension: 18,
                child: Center(child: leading(index, color)),
              ),
              Flexible(child: title),
            ],
          ),
  );
}

/// 类型安全的玻璃分段选择条。
class GlassChoices<T> extends StatelessWidget {
  const GlassChoices({
    super.key,
    required this.items,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
    this.leading,
    this.refractionEnabled = true,
  });

  final List<(T, String)> items;
  final String keyPrefix;
  final T? value;
  final ValueChanged<T>? onChanged;
  final Widget Function(T, Color)? leading;
  final bool refractionEnabled;

  String _id(T id) => id is Enum ? id.name : id.toString();

  @override
  Widget build(BuildContext context) => TravelingGlassTabs(
        labels: [for (final item in items) item.$2],
        itemKeys: [
          for (final item in items) ValueKey('$keyPrefix${_id(item.$1)}'),
        ],
        selectedIndex: items.indexWhere((item) => item.$1 == value),
        enabled: onChanged != null,
        compact: true,
        refractionEnabled: refractionEnabled,
        leading: leading == null
            ? null
            : (index, color) => leading!(items[index].$1, color),
        onSelected: (index) => onChanged?.call(items[index].$1),
      );
}

/// 使用透镜区域差集裁切轨道外文字，避免折射透镜下文字重影叠绘。
class _TrackInk extends ClipPath {
  const _TrackInk({required super.clipper, required super.child});

  @override
  RenderClipPath createRenderObject(BuildContext context) =>
      _InkClip(clipper: clipper);
}

class _InkClip extends RenderClipPath {
  _InkClip({super.clipper});

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      size.contains(position) && hitTestChildren(result, position: position);
}

class _OutsideLens extends CustomClipper<Path> {
  const _OutsideLens(this.box);

  final Rect box;

  @override
  Path getClip(Size size) => Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        prism.AppShape.full.getOuterPath(box),
      );

  @override
  bool shouldReclip(_OutsideLens oldClipper) => oldClipper.box != box;
}

/// 自定义横向拖拽手势：仅在允许滑动的坐标范围内接收指针事件。
class _SlideGesture extends HorizontalDragGestureRecognizer {
  late bool Function(Offset) accepts;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      accepts(event.localPosition) && super.isPointerAllowed(event);
}

/// 单个语义与键盘焦点槽位（支持 Enter/Space 激活与左右方向键移动焦点）。
class _SegmentSlot extends StatefulWidget {
  const _SegmentSlot({
    super.key,
    required this.label,
    required this.selected,
    required this.onActivate,
    required this.enabled,
  });

  final String label;
  final bool selected, enabled;
  final VoidCallback onActivate;

  @override
  State<_SegmentSlot> createState() => _SegmentSlotState();
}

class _SegmentSlotState extends State<_SegmentSlot> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        child: Semantics(
          container: true,
          label: widget.label,
          button: true,
          enabled: widget.enabled,
          focusable: widget.enabled,
          focused: _focused,
          selected: widget.selected,
          inMutuallyExclusiveGroup: true,
          onTap: widget.enabled ? widget.onActivate : null,
          child: Focus(
            includeSemantics: false,
            canRequestFocus: widget.enabled,
            onFocusChange: (focused) {
              setState(() => _focused = focused);
              if (focused) Scrollable.ensureVisible(context);
            },
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space) {
                widget.onActivate();
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
                  event.logicalKey == LogicalKeyboardKey.arrowRight) {
                node.focusInDirection(
                  event.logicalKey == LogicalKeyboardKey.arrowLeft
                      ? TraversalDirection.left
                      : TraversalDirection.right,
                );
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: IgnorePointer(
              child: _focused
                  ? DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: prism.AppShape.full.copyWith(
                          side: prism.focusRingSide(
                            prism.Theme.of(context).colorScheme,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.expand(),
            ),
          ),
        ),
      );
}

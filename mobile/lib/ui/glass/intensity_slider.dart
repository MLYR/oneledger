// 光学玻璃滑动调节器：结合渐变主色轨道与 `prism.LiquidGlass` 按压抬升透镜手柄。
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../theme/optical_tokens.dart';
import 'dock_optics.dart';

/// 光学玻璃滑块（采用柔和主色渐变轨道，搭配 `prism.LiquidGlass` 抬升手柄）。
class IntensitySlider extends StatefulWidget {
  const IntensitySlider({
    super.key,
    this.sliderKey,
    required this.value,
    this.min = 0,
    this.max = 1,
    required this.divisions,
    required this.onChanged,
    this.onChangeEnd,
    required this.label,
  });

  final Key? sliderKey;
  final double value, min, max;
  final int divisions;
  final String label;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  State<IntensitySlider> createState() => _IntensitySliderState();
}

class _IntensitySliderState extends State<IntensitySlider> {
  int? _pointer;

  void _end(PointerEvent event) {
    if (event.pointer == _pointer) setState(() => _pointer = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final plain = OpticalTheme.plainSurfacesOf(context);
    final amount = widget.max > widget.min
        ? ((widget.value - widget.min) / (widget.max - widget.min)).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    final rail = _TonalSliderTrack(theme, plain);
    final optics = DockOptics.of(context, enabled: widget.onChanged != null);
    final tint = rail.colorAt(amount);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return Listener(
      onPointerDown: (event) {
        if (optics.liquid && _pointer == null) {
          setState(() => _pointer = event.pointer);
        }
      },
      onPointerUp: _end,
      onPointerCancel: _end,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: optics.liquid && _pointer != null ? 1.0 : 0.0),
        curve: DockOptics.lift,
        duration: optics.liquid ? DockOptics.liftTime : Duration.zero,
        child: prism.Slider(
          key: widget.sliderKey,
          value: widget.value,
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          onChanged: widget.onChanged,
          onChangeEnd: widget.onChangeEnd,
          label: widget.label,
          shape: rail,
        ),
        builder: (context, t, slider) {
          final lift = optics.liquid ? t.clamp(0.0, 1.0) : 0.0;
          final inset = rail.thumbInset;
          final rise = DockOptics.growth * lift;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              if (optics.liquid)
                Positioned.fill(
                  top: 7,
                  bottom: 7,
                  child: IgnorePointer(
                    child: LayoutBuilder(
                      builder: (_, box) => optics.rail(
                        Offset(
                          inset +
                              (box.maxWidth - 2 * inset) *
                                  (rtl ? 1 - amount : amount),
                          box.maxHeight / 2,
                        ),
                        lift,
                      ),
                    ),
                  ),
                ),
              slider!,
              Positioned.fill(
                child: IgnorePointer(
                  child: Align(
                    alignment: AlignmentDirectional(2 * amount - 1, 0),
                    child: SizedBox(
                      width: inset * 2,
                      height: 26,
                      child: optics.liquid
                          ? OverflowBox(
                              minWidth: 2 * (inset + rise),
                              maxWidth: 2 * (inset + rise),
                              minHeight: 26 + 2 * rise,
                              maxHeight: 26 + 2 * rise,
                              child: optics.marker(
                                lift,
                                key: const ValueKey('slider_thumb'),
                                child: Center(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: lift > 0
                                          ? optics.liftedInk
                                          : optics.selectedInk,
                                      borderRadius: BorderRadius.circular(2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: tint.withValues(alpha: .42),
                                          blurRadius: 5,
                                        ),
                                      ],
                                    ),
                                    child: const SizedBox(width: 3, height: 12),
                                  ),
                                ),
                              ),
                            )
                          : DecoratedBox(
                              key: const ValueKey('slider_thumb'),
                              decoration: ShapeDecoration(
                                color: widget.onChanged == null
                                    ? theme.textDim
                                    : theme.text,
                                shape: prism.AppShape.full,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 主色渐变轨道渲染器（高对比度纯色模式下退化为单色轨道且关闭模糊光晕）。
class _TonalSliderTrack extends prism.SliderShape {
  _TonalSliderTrack(this.theme, this.plain);

  final OpticalThemeData theme;
  final bool plain;

  @override
  double get height => 48;

  @override
  double get thumbInset => 17;

  late final List<Color> _colors = plain
      ? [theme.primaryOnSurface, theme.primaryOnSurface]
      : [
          Color.lerp(theme.primary, theme.surface, theme.isDark ? 0.16 : 0.22)!,
          theme.signal,
          Color.lerp(theme.signal, theme.accent, 0.45)!,
        ];

  Color colorAt(double fraction) {
    final t = fraction.clamp(0.0, 1.0) * (_colors.length - 1);
    final i = t.floor();
    return Color.lerp(_colors[i], _colors[t.ceil()], t - i)!;
  }

  @override
  void paint(
    Canvas canvas,
    Size size, {
    required double value,
    required double activation,
    required bool enabled,
    required int? divisions,
    required TextDirection textDirection,
  }) {
    if (size.width <= thumbInset * 2) return;
    final top = size.height / 2;
    final w = size.width - thumbInset * 2;
    final rect = Rect.fromLTWH(thumbInset, top - 3, w, 6);
    const r = Radius.circular(4);
    canvas.save();
    if (textDirection == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, r),
      Paint()..color = theme.text.withValues(alpha: .15),
    );
    if (value > 0) {
      final live = RRect.fromRectAndRadius(
        Rect.fromLTWH(thumbInset, top - 3, w * value, 6),
        r,
      );
      final paint = Paint()..color = theme.textDim;
      if (enabled) {
        paint.shader = LinearGradient(colors: _colors).createShader(rect);
        if (!plain) {
          canvas.drawRRect(
            live,
            Paint()
              ..color = theme.primary.withValues(alpha: .28 + activation * .18)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
          );
        }
      }
      canvas.drawRRect(live, paint);
    }
    canvas.restore();
  }
}

// 通用光学玻璃控件集：底托容器、步进圆形按钮、偏好开关与可选胶囊标签。
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../theme/optical_tokens.dart';
import 'optical_glass_host.dart';

export 'intensity_slider.dart';

/// 单个控件的光学玻璃底托。
class ControlGlass extends StatelessWidget {
  const ControlGlass({
    super.key,
    required this.child,
    this.color,
    this.radius = 99,
    this.pressed = false,
    this.clear = false,
  });

  final Widget child;
  final Color? color;
  final double radius;
  final bool pressed, clear;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final corner = BorderRadius.circular(radius);
    // `clear` 透明轨道模式在无折射宿主下直接透出子节点，避免多余背景层。
    if (clear && !OpticalGlassHost.admitsTrack(context)) return child;
    if (!OpticalGlassHost.admitsFrost(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: color ?? theme.bubble,
          borderRadius: corner,
        ),
        child: child,
      );
    }
    final frost = OpticalGlassHost.usesFrost(context);
    final tint = color ?? theme.bubble;
    return prism.LiquidGlass(
      borderRadius: radius == 99 ? null : corner,
      style: clear
          ? prism.LiquidGlassStyle(
              tint: theme.text.withValues(alpha: .035),
              blur: 0,
              bevel: 3,
              refraction: frost ? 0 : 3,
              saturation: 1.08,
              rim: .31,
              rimWidth: .75,
              rimTail: .14,
              rimAdded: .15,
              endShade: .08,
            )
          : frost
              ? frostedStyle(theme, tint: tint.withValues(alpha: .9))
              : prism.LiquidGlassStyle(
                  tint: tint.withValues(alpha: color == null ? .66 : .93),
                  refraction: 12,
                  bevel: 8,
                  saturation: 1.3,
                  blur: 2.5,
                  rim: .42,
                  rimWidth: 1,
                  rimAdded: .22,
                  rimTail: .22,
                  rimFocus: .8,
                  endShade: .08,
                ),
      pressed: pressed,
      child: child,
    );
  }
}

/// 48dp 可点击区域的紧凑玻璃步进按钮。
class GlassStepButton extends StatelessWidget {
  const GlassStepButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      enabled: onPressed != null,
      excludeSemantics: true,
      onTap: onPressed,
      child: prism.ElasticPress(
        enabled: onPressed != null && !OpticalTheme.motionOff(context),
        maxGrowth: 2,
        maxPull: 1,
        child: prism.PressSurface(
          shape: prism.AppShape.full,
          tapTarget: const Size.square(48),
          fill: const Color(0x00000000),
          onPressed: onPressed,
          child: ControlGlass(
            child: SizedBox.square(
              dimension: 34,
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(
                    size: 19,
                    color: onPressed == null ? theme.textDim : theme.text,
                  ),
                  child: icon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 整行可点的偏好开关。
class PreferenceSwitch extends StatelessWidget {
  const PreferenceSwitch({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: prism.ListRow(
          padding: EdgeInsets.zero,
          minHeight: 52,
          title: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onChanged == null ? null : () => onChanged!(!value),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  if (subtitle != null)
                    DefaultTextStyle.merge(
                      style: TextStyle(
                        fontSize: 12,
                        color: OpticalTheme.of(context).textDim,
                      ),
                      child: subtitle!,
                    ),
                ],
              ),
            ),
          ),
          trailing: prism.Switch(value: value, onChanged: onChanged),
        ),
      );
}

/// 可选胶囊标签（48dp 最小触控热区）。
class PreferenceChoice extends StatelessWidget {
  const PreferenceChoice({
    super.key,
    required this.label,
    this.avatar,
    required this.selected,
    required this.onSelected,
  });

  final Widget label;
  final Widget? avatar;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return prism.PressSurface(
      fill: selected ? theme.activeFill : theme.bubble,
      shape: prism.AppShape.full,
      tapTarget: const Size.square(48),
      minimum: const BoxConstraints(minWidth: 48, minHeight: 40),
      selected: selected,
      onPressed: onSelected == null ? null : () => onSelected!(!selected),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: DefaultTextStyle.merge(
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          height: 18 / 13,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w600,
          color: selected ? theme.activeInk : theme.bubbleInk,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            ?avatar,
            Flexible(child: label),
          ],
        ),
      ),
    );
  }
}

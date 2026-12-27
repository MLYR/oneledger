// `OpticalGlassHost` 拆分部分：磨砂玻璃预设参数与静态光学玻璃面板容器。
part of 'optical_glass_host.dart';

/// 构造无折射纯磨砂样式（`light` 档或帧预算受限时使用）。
prism.LiquidGlassStyle frostedStyle(OpticalThemeData theme, {Color? tint}) =>
    prism.LiquidGlassStyle(
      tint: tint ??
          theme.surfaceFloating.withValues(alpha: theme.isDark ? .71 : .79),
      blur: 10,
      refraction: 0,
      saturation: 1,
      rim: 0,
      hairline: 0,
      dispersion: 0,
    );

/// 静态光学玻璃容器（用于降级底栏、详情弹层与静态面板）。
class OpticalGlassPane extends StatelessWidget {
  const OpticalGlassPane({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.padding = EdgeInsets.zero,
    this.tierOverride,
    this.onResolvedTier,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final OpticalGlassTier? tierOverride;
  final ValueChanged<OpticalGlassResolution>? onResolvedTier;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final resolution = OpticalGlassHost.resolve(context, tierOverride);
    onResolvedTier?.call(OpticalGlassHost.rendered(resolution));
    final tier = resolution.effectiveTier;
    final content = Padding(
      padding: padding,
      child: OpticalGlassGroup(isInsideGlass: true, child: child),
    );
    if (tier == OpticalGlassTier.solid ||
        resolution.fallbackReason == 'frame_budget_exceeded') {
      return DecoratedBox(
        key: ValueKey(
          tier == OpticalGlassTier.solid ? 'optical_solid' : 'optical_satin',
        ),
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          color: tier == OpticalGlassTier.solid
              ? theme.surfaceFloating
              : theme.surfaceFloating.withValues(alpha: .90),
        ),
        child: content,
      );
    }
    final frost = tier == OpticalGlassTier.light;
    return RepaintBoundary(
      child: prism.LiquidGlass(
        key: ValueKey(frost ? 'optical_frost' : 'optical_liquid'),
        borderRadius: borderRadius,
        style: frost
            ? frostedStyle(theme)
            : prism.LiquidGlassStyle.regular(
                prism.Theme.of(context).colorScheme,
              ),
        child: content,
      ),
    );
  }
}

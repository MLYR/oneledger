// 焦点卡片与主题工作室实时预览共用的标准 `prism_ui` 折射/磨砂玻璃底材层。
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../theme/optical_tokens.dart';
import 'optical_glass_host.dart';

/// 紧凑主卡片与工作室预览卡片的 `prism_ui` 常规玻璃材质包装；
/// 系统切换透明策略时保留 [child] 挂载，避免子树状态丢失。
class OpticalFeatureLens extends StatelessWidget {
  const OpticalFeatureLens({
    super.key,
    required this.radius,
    required this.fill,
    required this.child,
  });

  final double radius;
  final Color fill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final frost =
        OpticalTheme.frostedOf(context) ||
        OpticalGlassHost.usesFrost(context);
    final glass = OpticalGlassHost.admitsFrost(context);
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: glass
                ? prism.LiquidGlass(
                    key: const ValueKey('prism_feature_pane'),
                    borderRadius: BorderRadius.circular(radius),
                    style: frost
                        ? frostedStyle(theme, tint: theme.frostFill)
                        : prism.LiquidGlassStyle.regular(
                            prism.Theme.of(context).colorScheme,
                          ),
                  )
                : ColoredBox(color: theme.surface),
          ),
        ),
        // 可调半透明遮罩内缩 1px，避免盖住 `prism_ui` 玻璃边缘高光。
        if (glass)
          Positioned.fill(
            left: 1,
            right: 1,
            top: 1,
            bottom: 1,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(radius - 1),
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

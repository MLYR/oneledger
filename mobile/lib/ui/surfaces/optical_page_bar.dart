// 通用光学玻璃页头与圆形玻璃图标按钮。
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../glass/prism_controls.dart';
import '../theme/optical_tokens.dart';
import 'optical_surface_card.dart';

/// OneLedger 通用光学玻璃页头。
class OpticalPageBar extends StatelessWidget {
  const OpticalPageBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final titleInk = OpticalSurfaceCard.inkOnPlane(context, theme.text);
    final subtitleInk = OpticalSurfaceCard.inkOnPlane(context, theme.textDim);
    final planeShadows = OpticalSurfaceCard.planeTextShadows(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 10),
          ] else if (onBack != null) ...[
            OpticalCircleButton(
              icon: LucideIcons.arrowLeft,
              tooltip: '返回',
              onPressed: onBack!,
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        color: titleInk,
                        fontWeight: FontWeight.w700,
                        shadows: planeShadows,
                      ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: subtitleInk,
                          fontWeight:
                              planeShadows != null ? FontWeight.w500 : null,
                          shadows: planeShadows,
                        ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// 基于 `prism_ui` 与 [ControlGlass] 的圆形光学玻璃图标按钮。
class OpticalCircleButton extends StatelessWidget {
  const OpticalCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return ControlGlass(
      color: active ? theme.activeFill : null,
      child: prism.IconButton(
        tooltip: tooltip,
        isSelected: active,
        onPressed: onPressed,
        style: prism.ButtonStyle.from(
          padding: EdgeInsets.zero,
          fixedSize: const Size.square(40),
          minimumSize: const Size.square(40),
          backgroundColor: Colors.transparent,
          foregroundColor: active ? theme.activeInk : theme.text,
        ),
        icon: Icon(icon, size: 18),
      ),
    );
  }
}

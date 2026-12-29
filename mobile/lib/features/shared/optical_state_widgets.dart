import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../ui/buttons/optical_button.dart';
import '../../ui/motion/motion_tokens.dart';
import '../../ui/surfaces/optical_surface_card.dart';
import '../../ui/theme/optical_theme.dart';

part 'optical_skeleton_view.dart';

/// 将异步异常转换为面向用户的简短中文文案；若带服务端 `requestId` 则附带短编号。
String formatFriendlyError(
  Object err, {
  String fallback = '数据加载失败，请检查网络后重试',
}) {
  if (err is ApiException && err.message.trim().isNotEmpty) {
    final msg = err.message.trim();
    final rid = err.requestId?.trim();
    return (rid != null && rid.isNotEmpty) ? '$msg（#$rid）' : msg;
  }
  return fallback;
}

/// 统一圆角底托图标徽章。
class OpticalIconBadge extends StatelessWidget {
  const OpticalIconBadge({
    super.key,
    required this.icon,
    this.color,
    this.size = 36,
    this.borderRadius = 11,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final tone = color ?? theme.primary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: theme.isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(icon, size: size * 0.5, color: tone),
    );
  }
}

/// 统一可访问光学筛选胶囊（替代零散 ChoiceChip / 私有 Chip）。
class OpticalFilterPill extends StatelessWidget {
  const OpticalFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leadingIcon,
    this.trailingIcon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? leadingIcon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final fg = selected ? theme.primaryOnContainer : dimInk;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: OpticalMotion.resolveFeedback(context),
            curve: OpticalMotion.standardCurve,
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? theme.primaryContainer
                  : theme.bubble.withValues(alpha: theme.isDark ? 0.50 : 0.75),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? theme.primary.withValues(alpha: 0.48)
                    : theme.rimBorder,
                width: selected ? 1.0 : 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leadingIcon != null) ...[
                  Icon(leadingIcon, size: 12.5, color: fg),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.15,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
                if (trailingIcon != null) ...[
                  const SizedBox(width: 4),
                  Icon(trailingIcon, size: 12.5, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 分组设置/列表页柔和区块标题。
class OpticalSectionLabel extends StatelessWidget {
  const OpticalSectionLabel(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final ink = OpticalSurfaceCard.inkOnPlane(context, theme.textDim);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
      ),
    );
  }
}

/// 统一异常重试卡片。
class OpticalErrorStateCard extends StatelessWidget {
  const OpticalErrorStateCard({
    super.key,
    required this.message,
    required this.onRetry,
    this.title = '加载失败',
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          OpticalIconBadge(
            icon: LucideIcons.wifiOff,
            color: theme.finance.warning,
            size: 44,
            borderRadius: 14,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: theme.text),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.45, color: dimInk),
          ),
          const SizedBox(height: 14),
          OpticalButton(
            label: '重试',
            icon: LucideIcons.refreshCw,
            variant: OpticalButtonVariant.primary,
            size: OpticalButtonSize.md,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

/// 统一空状态卡片（支持 `compact: true` 嵌入已有卡片内）。
class OpticalEmptyStateCard extends StatelessWidget {
  const OpticalEmptyStateCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = LucideIcons.inbox,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final inner = Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 16 : 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          OpticalIconBadge(
            icon: icon,
            color: theme.textDim,
            size: compact ? 36 : 44,
            borderRadius: compact ? 11 : 14,
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 12.5 : 13.5,
              fontWeight: FontWeight.w600,
              color: theme.text,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.4, color: dimInk),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            OpticalButton(
              label: actionLabel!,
              icon: LucideIcons.plus,
              variant: OpticalButtonVariant.tonal,
              size: OpticalButtonSize.sm,
              pill: true,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
    if (compact) return Center(child: inner);
    return OpticalSurfaceCard(padding: EdgeInsets.zero, child: Center(child: inner));
  }
}

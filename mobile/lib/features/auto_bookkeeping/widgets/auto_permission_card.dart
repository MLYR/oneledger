import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/optical_state_widgets.dart';
import '../auto_bookkeeping_models.dart';

/// 自动记账权限体检与双通道状态卡片。
class AutoPermissionCard extends StatelessWidget {
  const AutoPermissionCard({
    super.key,
    required this.permissions,
    required this.onOpenAccessibility,
    required this.onOpenNotificationListener,
    required this.onOpenOverlay,
  });

  final AutoPermissionsState permissions;
  final VoidCallback onOpenAccessibility;
  final VoidCallback onOpenNotificationListener;
  final VoidCallback onOpenOverlay;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    // 权限状态机：无障碍与通知栏任一开启即可捕获；缺少悬浮窗权限时降级为页内确认。
    final statusLabel = !permissions.supported
        ? '仅支持 Android 原生监听'
        : permissions.allReady
            ? '三项权限已就绪'
            : permissions.anyCaptureChannelReady
                ? '部分通道已启用'
                : '待开启权限';
    final statusColor = !permissions.supported
        ? theme.textDim
        : permissions.allReady
            ? theme.finance.success
            : permissions.anyCaptureChannelReady
                ? theme.finance.warning
                : theme.finance.danger;

    return OpticalSurfaceCard(
      highlighted: permissions.allReady,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.shieldCheck, size: 20, color: theme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '权限体检与双通道状态',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _PermissionRow(
            icon: LucideIcons.scanLine,
            title: '无障碍服务',
            subtitle: '识别微信支付、支付宝动账结果页',
            enabled: permissions.accessibilityEnabled,
            supported: permissions.supported,
            onTap: onOpenAccessibility,
          ),
          Divider(height: 14, color: theme.divider),
          _PermissionRow(
            icon: LucideIcons.bell,
            title: '通知栏监听',
            subtitle: '捕获微信/支付宝/招行/云闪付通知',
            enabled: permissions.notificationListenerEnabled,
            supported: permissions.supported,
            onTap: onOpenNotificationListener,
          ),
          Divider(height: 14, color: theme.divider),
          _PermissionRow(
            icon: LucideIcons.layers,
            title: '悬浮窗权限',
            subtitle: '弹出轻量 1 秒确认条，未开启则页内确认',
            enabled: permissions.overlayEnabled,
            supported: permissions.supported,
            onTap: onOpenOverlay,
          ),
          const SizedBox(height: 10),
          Text(
            '隐私保护：仅在本机提取动账金额与商户摘要，自动过滤验证码/密码/卡号长数字，不上传原始页面文本。',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.45,
              color: theme.textDim,
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.supported,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final bool supported;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final dotColor = !supported
        ? dimInk
        : enabled
            ? theme.finance.success
            : theme.finance.warning;

    return Row(
      children: [
        OpticalIconBadge(
          icon: icon,
          color: enabled ? theme.primary : dimInk,
          size: 34,
          borderRadius: 10,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: theme.text,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11.5, color: dimInk),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        prism.TextButton(
          onPressed: supported ? onTap : null,
          style: prism.ButtonStyle.from(
            foregroundColor: enabled ? theme.finance.success : theme.primary,
            minimumSize: const Size(56, 38),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          ),
          child: Text(
            !supported
                ? '不支持'
                : enabled
                    ? '已开启'
                    : '去开启',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

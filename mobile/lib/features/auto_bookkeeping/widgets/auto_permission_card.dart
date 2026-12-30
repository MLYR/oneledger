import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/optical_state_widgets.dart';
import '../auto_bookkeeping_models.dart';

/// 自动记账权限体检、通知降级提醒与后台保活引导卡片。
class AutoPermissionCard extends StatelessWidget {
  const AutoPermissionCard({
    super.key,
    required this.permissions,
    required this.onOpenAccessibility,
    required this.onOpenNotificationListener,
    required this.onOpenOverlay,
    required this.onOpenNotifications,
    required this.onOpenBatteryOptimization,
  });

  final AutoPermissionsState permissions;
  final VoidCallback onOpenAccessibility;
  final VoidCallback onOpenNotificationListener;
  final VoidCallback onOpenOverlay;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenBatteryOptimization;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final statusLabel = !permissions.supported
        ? '仅支持 Android 原生监听'
        : permissions.allReady
            ? '核心权限已就绪'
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
                  '权限体检与双链路保活',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: theme.text),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: statusColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _PermissionRow(
            icon: LucideIcons.scanLine,
            title: '无障碍服务',
            subtitle: '识别微信/支付宝/美团/京东等 13 个应用动账页，免悬浮窗可弹确认卡',
            enabled: permissions.accessibilityEnabled,
            supported: permissions.supported,
            onTap: onOpenAccessibility,
          ),
          Divider(height: 14, color: theme.divider),
          _PermissionRow(
            icon: LucideIcons.bell,
            title: '通知栏监听',
            subtitle: '捕获微信/支付宝/云闪付及 15+ 银行通知与动账短信',
            enabled: permissions.notificationListenerEnabled,
            supported: permissions.supported,
            onTap: onOpenNotificationListener,
          ),
          Divider(height: 14, color: theme.divider),
          _PermissionRow(
            icon: LucideIcons.layers,
            title: '悬浮窗权限',
            subtitle: '支持通知/OCR 通道弹出浮卡及边缘截屏悬浮球',
            enabled: permissions.overlayEnabled,
            supported: permissions.supported,
            onTap: onOpenOverlay,
          ),
          Divider(height: 14, color: theme.divider),
          _PermissionRow(
            icon: LucideIcons.bellRing,
            title: '应用通知权限',
            subtitle: '无浮窗权限时降级为可点击「1秒入账」的高优通知',
            enabled: permissions.notificationsEnabled,
            supported: permissions.supported,
            onTap: onOpenNotifications,
          ),
          Divider(height: 14, color: theme.divider),
          _PermissionRow(
            icon: LucideIcons.batteryCharging,
            title: '忽略电池优化',
            subtitle: '减少国产系统杀后台导致的无障碍/通知监听断开',
            enabled: permissions.batteryOptimizedIgnored,
            supported: permissions.supported,
            onTap: onOpenBatteryOptimization,
          ),
          const SizedBox(height: 10),
          Text(
            '隐私保护：无障碍、通知栏与端侧离线 OCR 均在本机运行，自动拦截纯验证码/密码页并脱敏长数字，不上传原始屏幕文本或截图。',
            style: TextStyle(fontSize: 11.5, height: 1.45, color: theme.textDim),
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
          size: 32,
          borderRadius: 10,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: theme.text)),
                  const SizedBox(width: 6),
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
                ],
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 11, height: 1.3, color: dimInk)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OpticalButton(
          label: !supported ? '不支持' : (enabled ? '已开启' : '去开启'),
          variant: enabled ? OpticalButtonVariant.secondary : OpticalButtonVariant.tonal,
          size: OpticalButtonSize.xs,
          pill: true,
          accentColor: enabled ? theme.finance.success : null,
          onPressed: supported ? onTap : null,
        ),
      ],
    );
  }
}

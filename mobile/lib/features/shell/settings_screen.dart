import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/core_providers.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../auth/auth_controller.dart';

/// 4. 设置 Tab（直达外观与材质、自动记账中心与系统安全偏好）。
class SettingsTab extends ConsumerWidget {
  const SettingsTab({super.key});

  Future<void> _confirmLogout(
    BuildContext context,
    AuthController authController,
    int pendingOutbox,
  ) async {
    if (pendingOutbox > 0) {
      final confirmed = await OpticalConfirmDialog.show(
        context,
        title: '仍有待同步离线账单',
        message: '当前有 $pendingOutbox 笔离线账单尚未补发至服务端，退出登录可能影响补发进度，确定仍要退出吗？',
        confirmLabel: '仍要退出',
        destructive: true,
      );
      if (confirmed == null) return;
    }
    await authController.logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final authState = ref.watch(authControllerProvider);
    final authController = ref.read(authControllerProvider.notifier);
    final pendingOutbox = ref.watch(pendingOutboxCountProvider).valueOrNull ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 116),
      children: [
        OpticalSurfaceCard(
          highlighted: true,
          onTap: () => context.push('/settings/theme-studio'),
          child: Row(
            children: [
              Icon(LucideIcons.palette, color: theme.primary, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '外观与材质',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: theme.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      theme.preset.displayName,
                      style: TextStyle(fontSize: 12.5, color: theme.textDim),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, color: theme.textDim, size: 18),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OpticalSurfaceCard(
          onTap: () => context.push('/settings/auto-bookkeeping'),
          child: Row(
            children: [
              Icon(LucideIcons.scanLine, color: theme.primary, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '自动记账中心（Android）',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: theme.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '无障碍 + 通知栏双通道监控 · 悬浮窗 1 秒确认（P2-M5）',
                      style: TextStyle(fontSize: 12, color: theme.textDim),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, color: theme.textDim, size: 18),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OpticalSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    LucideIcons.fingerprintPattern,
                    color: theme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '指纹 / 面容解锁',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: theme.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          authState.biometricAvailable
                              ? '重新打开应用时需验证本地生物识别'
                              : '当前设备未启用系统生物识别',
                          style: TextStyle(fontSize: 12, color: theme.textDim),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: authState.biometricLockEnabled,
                    onChanged: (value) =>
                        authController.setBiometricLockEnabled(value),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: theme.divider),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(LucideIcons.database, color: theme.textDim, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '离线待发队列：$pendingOutbox 笔',
                      style: TextStyle(fontSize: 13, color: theme.text),
                    ),
                  ),
                  TextButton(
                    onPressed: pendingOutbox > 0
                        ? () async {
                            final result = await ref
                                .read(outboxSyncServiceProvider)
                                .flushPending();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  '离线补发完成：成功 ${result.succeeded} 笔，失败 ${result.failed} 笔',
                                ),
                              ),
                            );
                          }
                        : null,
                    child: const Text('立即补发'),
                  ),
                  TextButton(
                    onPressed: () async {
                      await ref.read(appDatabaseProvider).clearAllCache();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已清理本地读缓存')),
                      );
                    },
                    child: const Text('清缓存'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OpticalSurfaceCard(
          child: Row(
            children: [
              Icon(LucideIcons.userCheck, color: theme.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authState.user?.email ?? '已登录会话',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: theme.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      kDebugMode
                          ? AppConfig.apiBaseUrl
                          : '加密同步连接 · ${authState.user?.baseCurrency ?? 'CNY'}',
                      style: theme.monoStyle(
                        fontSize: 11.5,
                        color: theme.textDim,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () =>
                    _confirmLogout(context, authController, pendingOutbox),
                icon: Icon(
                  LucideIcons.logOut,
                  size: 16,
                  color: theme.finance.danger,
                ),
                label: Text(
                  '退出登录',
                  style: TextStyle(color: theme.finance.danger),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 自动记账中心占位页（P2-M5 接入 Kotlin 原生无障碍与通知栏桥接）。
class AutoBookkeepingPlaceholderScreen extends StatelessWidget {
  const AutoBookkeepingPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                OpticalPageBar(
                  title: '自动记账中心',
                  subtitle: '无障碍 + 通知栏双通道 · 本地规则引擎',
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: OpticalSurfaceCard(
                    child: Text(
                      '将在 P2-M5 通过 pigeon 桥接 Android Kotlin 原生层，支持微信支付、支付宝及银行/云闪付动账通知捕获，并弹出轻量悬浮窗 1 秒确认入账（支持白名单静默直写与离线 Outbox）。',
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: theme.textDim,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

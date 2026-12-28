import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/core_providers.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import '../auth/auth_controller.dart';
import '../settings/system_logs_repository.dart';
import '../shared/optical_state_widgets.dart';
import '../update/app_update_controller.dart';

part 'settings_rows.dart';

/// 4. 设置 Tab（外观与自动同步、偏好与安全、数据与账号三组清晰层级）。
class SettingsTab extends ConsumerWidget {
  const SettingsTab({super.key});

  /// 退出登录前检查离线待发 Outbox，若有未补发账单则强弹窗提醒防止丢失。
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
    final privacyMode = ref.watch(
      themeControllerProvider.select((s) => s.privacyMode),
    );
    final themeController = ref.read(themeControllerProvider.notifier);
    final pendingOutbox = ref.watch(pendingOutboxCountProvider).valueOrNull ?? 0;
    final updateState = ref.watch(appUpdateControllerProvider);
    final unreadLogErrors =
        ref.watch(systemLogsSummaryProvider).valueOrNull?.unreadErrors24h ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 116),
      children: [
        const OpticalSectionLabel('外观与自动同步'),
        _SettingEntryCard(
          highlighted: true,
          icon: LucideIcons.palette,
          title: '外观与材质',
          subtitle: theme.preset.displayName,
          onTap: () => context.push('/settings/theme-studio'),
        ),
        const SizedBox(height: 10),
        OpticalSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              _InlineSettingRow(
                icon: LucideIcons.scanLine,
                title: '自动记账中心（Android）',
                subtitle: '无障碍 + 通知栏双通道监控 · 悬浮窗 1 秒确认',
                onTap: () => context.push('/settings/auto-bookkeeping'),
              ),
              Divider(height: 1, color: theme.divider),
              _InlineSettingRow(
                icon: LucideIcons.link2,
                title: '交易所同步（币安）',
                subtitle: '只读 API · 统一账户、现货与合约历史',
                onTap: () => context.push('/settings/exchanges'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const OpticalSectionLabel('偏好与安全'),
        OpticalSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              _InlineSettingRow(
                icon: LucideIcons.slidersHorizontal,
                title: '偏好设置',
                subtitle: '主币种 · 主时区 · 离线手动刷新模式',
                onTap: () => context.push('/settings/preferences'),
              ),
              Divider(height: 1, color: theme.divider),
              _InlineSettingRow(
                icon: LucideIcons.shieldCheck,
                title: '双因素认证（2FA）',
                subtitle: authState.user?.totpEnabled == true
                    ? '已开启 TOTP 动态验证码保护'
                    : '未开启，建议绑定动态口令提升安全',
                onTap: () => context.push('/settings/totp'),
              ),
              Divider(height: 1, color: theme.divider),
              _InlineSettingRow(
                icon: LucideIcons.hardDrive,
                title: '运维与备份',
                subtitle: '历史日快照回补 · 本地加密备份管理',
                onTap: () => context.push('/settings/ops'),
              ),
              Divider(height: 1, color: theme.divider),
              _InlineSettingRow(
                icon: LucideIcons.terminal,
                title: '系统诊断与日志',
                subtitle: unreadLogErrors > 0
                    ? '近 24 小时有 $unreadLogErrors 条未读错误 · 点击排查'
                    : '服务端异常台账 · 本机崩溃与网络诊断',
                badgeCount: unreadLogErrors,
                onTap: () => context.push('/settings/logs'),
              ),
              Divider(height: 1, color: theme.divider),
              _InlineSettingRow(
                icon: LucideIcons.download,
                title: '应用更新',
                subtitle: updateState.hasUpdate && updateState.remote != null
                    ? '发现新版本 v${updateState.remote!.versionName} · 点击升级'
                    : '检查服务端新版本 · 支持应用内下载安装',
                onTap: () => context.push('/settings/update'),
              ),
              Divider(height: 1, color: theme.divider),
              _PrivacySwitchRow(
                enabled: privacyMode,
                onChanged: (_) => themeController.togglePrivacyMode(),
              ),
              Divider(height: 1, color: theme.divider),
              _BiometricSwitchRow(
                available: authState.biometricAvailable,
                enabled: authState.biometricLockEnabled,
                onChanged: authController.setBiometricLockEnabled,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const OpticalSectionLabel('数据与账号'),
        OpticalSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OpticalIconBadge(
                    icon: LucideIcons.database,
                    color: pendingOutbox > 0
                        ? theme.finance.warning
                        : theme.textDim,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '离线待发队列：$pendingOutbox 笔',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(48, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              onPressed: pendingOutbox > 0
                                  ? () async {
                                      final result = await ref
                                          .read(outboxSyncServiceProvider)
                                          .flushPending();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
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
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(48, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                              onPressed: () async {
                                await ref
                                    .read(appDatabaseProvider)
                                    .clearAllCache();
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
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: theme.divider),
              const SizedBox(height: 10),
              Row(
                children: [
                  OpticalIconBadge(
                    icon: LucideIcons.userCheck,
                    color: theme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          authState.user?.email ?? '已登录会话',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        // 严格仅 kDebugMode 暴露后端 API_BASE_URL，Release 版仅显示连接摘要。
                        Text(
                          kDebugMode
                              ? AppConfig.apiBaseUrl
                              : '加密同步连接 · ${authState.user?.baseCurrency ?? 'CNY'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.monoStyle(
                            fontSize: 11.5,
                            color: OpticalSurfaceCard.inkOnCard(
                              context,
                              theme.textDim,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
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
            ],
          ),
        ),
      ],
    );
  }
}

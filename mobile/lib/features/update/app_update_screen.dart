// 应用内更新全屏页：版本展示、检查更新、进度下载与安装授权引导。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../shared/optical_state_widgets.dart';
import 'app_update_controller.dart';
import 'app_update_models.dart';

part 'app_update_cards.dart';

/// 应用内检查更新与一键下载安装全屏页。
class AppUpdateScreen extends ConsumerStatefulWidget {
  const AppUpdateScreen({super.key});

  @override
  ConsumerState<AppUpdateScreen> createState() => _AppUpdateScreenState();
}

class _AppUpdateScreenState extends ConsumerState<AppUpdateScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final ctrl = ref.read(appUpdateControllerProvider.notifier);
      await ctrl.loadLocalVersion();
      if (!mounted) return;
      if (ref.read(appUpdateControllerProvider).status == AppUpdateStatus.idle) {
        await ctrl.checkForUpdate();
      }
    });
  }

  String _formatPublishedAt(DateTime dt) {
    final local = dt.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  String _statusBadgeLabel(AppUpdateState state) {
    if (state.isReconnecting) return '重连中';
    return switch (state.status) {
      AppUpdateStatus.idle => '待检查',
      AppUpdateStatus.checking => '检查中',
      AppUpdateStatus.upToDate => '已是最新',
      AppUpdateStatus.available => '发现新版',
      AppUpdateStatus.downloading => '下载中',
      AppUpdateStatus.paused => '已暂停',
      AppUpdateStatus.verifying => '校验中',
      AppUpdateStatus.permissionRequired => '需授权',
      AppUpdateStatus.readyToInstall => '待安装',
      AppUpdateStatus.error => '异常',
    };
  }

  Color _statusBadgeColor(OpticalThemeData theme, AppUpdateState state) {
    if (state.isReconnecting) return theme.finance.warning;
    return switch (state.status) {
      AppUpdateStatus.available ||
      AppUpdateStatus.downloading ||
      AppUpdateStatus.readyToInstall =>
        theme.primary,
      AppUpdateStatus.upToDate => theme.finance.income,
      AppUpdateStatus.paused ||
      AppUpdateStatus.permissionRequired =>
        theme.finance.warning,
      AppUpdateStatus.error => theme.finance.danger,
      _ => theme.textDim,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final state = ref.watch(appUpdateControllerProvider);
    final ctrl = ref.read(appUpdateControllerProvider.notifier);
    final badgeColor = _statusBadgeColor(theme, state);
    final showRemoteCard = state.remote != null &&
        (state.hasUpdate ||
            state.status == AppUpdateStatus.downloading ||
            state.status == AppUpdateStatus.paused ||
            state.status == AppUpdateStatus.verifying ||
            state.status == AppUpdateStatus.permissionRequired ||
            state.status == AppUpdateStatus.readyToInstall);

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
                  title: '应用更新',
                  subtitle: '自托管服务端版本检查与覆盖安装',
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                    children: [
                      _CurrentVersionCard(
                        local: state.local,
                        statusLabel: _statusBadgeLabel(state),
                        statusColor: badgeColor,
                        isChecking: state.status == AppUpdateStatus.checking,
                        disableCheck: state.isBusy,
                        onCheck: ctrl.checkForUpdate,
                      ),
                      if (showRemoteCard && state.remote != null) ...[
                        const SizedBox(height: 12),
                        _RemoteReleaseCard(
                          remote: state.remote!,
                          state: state,
                          publishedLabel:
                              _formatPublishedAt(state.remote!.publishedAt),
                          onDownload: ctrl.downloadAndInstall,
                          onPause: ctrl.pauseDownload,
                          onRestart: ctrl.restartDownload,
                          onInstall: ctrl.installDownloadedApk,
                          onOpenPermission: ctrl.openInstallPermissionSettings,
                        ),
                      ],
                      if (state.infoMessage != null &&
                          state.infoMessage!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _NoticeBannerCard(
                          icon: state.status == AppUpdateStatus.permissionRequired
                              ? LucideIcons.shieldAlert
                              : LucideIcons.circleCheck,
                          color:
                              state.status == AppUpdateStatus.permissionRequired
                                  ? theme.finance.warning
                                  : theme.finance.income,
                          message: state.infoMessage!,
                        ),
                      ],
                      if (state.errorMessage != null &&
                          state.errorMessage!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _NoticeBannerCard(
                          icon: LucideIcons.triangleAlert,
                          color: theme.finance.danger,
                          message: state.errorMessage!,
                        ),
                      ],
                      const SizedBox(height: 14),
                      OpticalSurfaceCard(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          '更新包直接从当前连接的 OneLedger 后端下载，支持 HTTP Range '
                          '断点续传与弱网自动重连，安装前自动校验 SHA-256 摘要。'
                          '覆盖安装不会清除本地登录态与离线账单。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: OpticalSurfaceCard.inkOnCard(
                              context,
                              theme.textDim,
                            ),
                          ),
                        ),
                      ),
                    ],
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

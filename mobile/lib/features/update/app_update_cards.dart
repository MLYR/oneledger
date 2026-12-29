// 应用内更新页面子卡片组件：当前版本卡、远端发版卡与轻提示卡。
part of 'app_update_screen.dart';

/// 当前已安装版本卡片。
class _CurrentVersionCard extends StatelessWidget {
  const _CurrentVersionCard({
    required this.local,
    required this.statusLabel,
    required this.statusColor,
    required this.isChecking,
    required this.disableCheck,
    required this.onCheck,
  });

  final LocalAppVersion? local;
  final String statusLabel;
  final Color statusColor;
  final bool isChecking;
  final bool disableCheck;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              OpticalIconBadge(icon: LucideIcons.smartphone, color: theme.primary, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OneLedger Android',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      local != null ? '当前版本 ${local!.displayLabel}' : '正在读取本地版本...',
                      style: theme.monoStyle(fontSize: 12, color: dimInk),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: theme.isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          OpticalButton(
            label: isChecking ? '正在检查更新...' : '检查更新',
            icon: LucideIcons.refreshCw,
            variant: OpticalButtonVariant.tonal,
            size: OpticalButtonSize.md,
            expand: true,
            loading: isChecking,
            onPressed: disableCheck ? null : onCheck,
          ),
        ],
      ),
    );
  }
}

/// 远端新版本详情与下载安装操作卡片。
class _RemoteReleaseCard extends StatelessWidget {
  const _RemoteReleaseCard({
    required this.remote,
    required this.state,
    required this.publishedLabel,
    required this.onDownload,
    required this.onPause,
    required this.onRestart,
    required this.onInstall,
    required this.onOpenPermission,
  });

  final MobileReleaseInfo remote;
  final AppUpdateState state;
  final String publishedLabel;
  final VoidCallback onDownload;
  final VoidCallback onPause;
  final VoidCallback onRestart;
  final VoidCallback onInstall;
  final VoidCallback onOpenPermission;

  String _progressCaption(String pct) {
    final total = state.totalBytes > 0 ? state.totalBytes : remote.fileSize;
    final sizeText =
        '${formatUpdateBytes(state.receivedBytes)} / ${formatUpdateBytes(total)}';
    if (state.status == AppUpdateStatus.verifying) {
      return '正在校验安装包完整性...';
    }
    if (state.isReconnecting) {
      return '网络波动，正在自动重连（第 ${state.retryAttempt}/${state.maxRetries} 次）'
          '· 已保存 $sizeText';
    }
    if (state.status == AppUpdateStatus.paused) {
      return '已暂停 $pct%（已保留 $sizeText）';
    }
    if (state.status == AppUpdateStatus.error && state.hasPartialDownload) {
      return '下载中断 $pct%（已保留 $sizeText，支持断点续传）';
    }
    final speed = state.formattedSpeed;
    return speed.isNotEmpty
        ? '下载中 $pct% · $speed（$sizeText）'
        : '下载中 $pct%（$sizeText）';
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final isDownloading = state.status == AppUpdateStatus.downloading;
    final isPaused = state.status == AppUpdateStatus.paused;
    final isVerifying = state.status == AppUpdateStatus.verifying;
    final showResumeButtons =
        isPaused || (state.status == AppUpdateStatus.error && state.hasPartialDownload);
    final showProgressBar = isDownloading ||
        isVerifying ||
        isPaused ||
        (state.status == AppUpdateStatus.error && state.hasPartialDownload);
    final hasDownloadedFile =
        state.downloadedPath != null && state.downloadedPath!.isNotEmpty;
    final pct = (state.progress * 100).clamp(0, 100).toStringAsFixed(0);

    return OpticalSurfaceCard(
      highlighted: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              OpticalIconBadge(icon: LucideIcons.sparkles, color: theme.primary, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '发现新版本 ${remote.displayLabel}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${remote.formattedSize} · $publishedLabel · SHA256 ${remote.shortSha256}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.monoStyle(fontSize: 11, color: dimInk),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (remote.changelog.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: theme.divider),
            const SizedBox(height: 10),
            Text(
              '更新内容',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: theme.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              remote.changelog.trim(),
              style: TextStyle(fontSize: 13, height: 1.5, color: dimInk),
            ),
          ],
          if (showProgressBar) ...[
            const SizedBox(height: 14),
            LinearProgressIndicator(
              value: isVerifying ? null : state.progress.clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(999),
            ),
            const SizedBox(height: 6),
            Text(
              _progressCaption(pct),
              style: theme.monoStyle(fontSize: 11.5, color: dimInk),
            ),
          ],
          const SizedBox(height: 14),
          if (isDownloading)
            OpticalButton(
              label: '暂停下载',
              icon: LucideIcons.pause,
              variant: OpticalButtonVariant.secondary,
              size: OpticalButtonSize.md,
              expand: true,
              onPressed: onPause,
            )
          else if (showResumeButtons)
            Row(
              children: [
                Expanded(
                  child: OpticalButton(
                    label: '继续下载',
                    icon: LucideIcons.play,
                    variant: OpticalButtonVariant.primary,
                    size: OpticalButtonSize.md,
                    expand: true,
                    onPressed: onDownload,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OpticalButton(
                    label: '重新下载',
                    icon: LucideIcons.rotateCcw,
                    variant: OpticalButtonVariant.secondary,
                    size: OpticalButtonSize.md,
                    expand: true,
                    onPressed: onRestart,
                  ),
                ),
              ],
            )
          else if (state.status == AppUpdateStatus.permissionRequired)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OpticalButton(
                  label: '前往开启安装权限',
                  icon: LucideIcons.settings,
                  variant: OpticalButtonVariant.primary,
                  size: OpticalButtonSize.md,
                  expand: true,
                  onPressed: onOpenPermission,
                ),
                const SizedBox(height: 8),
                OpticalButton(
                  label: '已授权，立即安装',
                  icon: LucideIcons.download,
                  variant: OpticalButtonVariant.secondary,
                  size: OpticalButtonSize.md,
                  expand: true,
                  onPressed: onInstall,
                ),
              ],
            )
          else if (hasDownloadedFile &&
              state.status == AppUpdateStatus.readyToInstall)
            OpticalButton(
              label: '立即安装',
              icon: LucideIcons.packageCheck,
              variant: OpticalButtonVariant.primary,
              size: OpticalButtonSize.lg,
              expand: true,
              onPressed: onInstall,
            )
          else
            OpticalButton(
              label: '下载并安装',
              icon: LucideIcons.download,
              variant: OpticalButtonVariant.primary,
              size: OpticalButtonSize.lg,
              expand: true,
              loading: isVerifying,
              onPressed: onDownload,
            ),
        ],
      ),
    );
  }
}

/// 轻提示状态卡片（成功、需授权或错误信息）。
class _NoticeBannerCard extends StatelessWidget {
  const _NoticeBannerCard({
    required this.icon,
    required this.color,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return OpticalSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 13, height: 1.4, color: theme.text),
            ),
          ),
        ],
      ),
    );
  }
}

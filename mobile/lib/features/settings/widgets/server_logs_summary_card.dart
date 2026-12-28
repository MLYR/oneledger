// 移动端服务端日志顶部概览与定时任务台账卡片。
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../system_logs_models.dart';

/// 服务端日志 24h 概览指标、标已读/临时 DEBUG 快捷按钮与定时任务状态胶囊卡片。
class ServerLogsSummaryCard extends StatelessWidget {
  const ServerLogsSummaryCard({
    super.key,
    required this.summary,
    required this.busyAction,
    required this.onAcknowledge,
    required this.onToggleDebug,
  });

  final SystemLogsSummaryData summary;
  final bool busyAction;
  final VoidCallback onAcknowledge;
  final VoidCallback onToggleDebug;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _MetricCell(
                label: '24h 未读错误',
                value: '${summary.unreadErrors24h}',
                accent: summary.unreadErrors24h > 0
                    ? theme.finance.danger
                    : theme.text,
              ),
              _MetricCell(
                label: '24h 错误/警告',
                value: '${summary.errors24h} / ${summary.warnings24h}',
                accent: theme.text,
              ),
              _MetricCell(
                label: '当前级别',
                value: summary.effectiveLevel,
                accent: summary.debugEnabled
                    ? theme.finance.warning
                    : theme.primary,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busyAction || summary.unreadErrors24h == 0
                    ? null
                    : onAcknowledge,
                icon: const Icon(LucideIcons.checkCheck, size: 15),
                label: const Text('全部标已读'),
              ),
              OutlinedButton.icon(
                onPressed: busyAction ? null : onToggleDebug,
                icon: const Icon(LucideIcons.bug, size: 15),
                label: Text(
                  summary.debugEnabled ? '关闭 DEBUG' : '开启 DEBUG (30m)',
                ),
              ),
            ],
          ),
          if (summary.recentJobs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: theme.divider),
            const SizedBox(height: 8),
            Text(
              '最近后台定时任务',
              style: TextStyle(fontSize: 11.5, color: dimInk),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: summary.recentJobs.take(6).map((job) {
                final isErr = job.status == 'failed' || job.level == 'ERROR';
                final isWarn =
                    job.status == 'partial' || job.level == 'WARNING';
                final tone = isErr
                    ? theme.finance.danger
                    : isWarn
                        ? theme.finance.warning
                        : dimInk;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    job.durationMs != null
                        ? '${job.jobId} · ${job.durationMs!.round()}ms'
                        : job.jobId,
                    style: theme.monoStyle(fontSize: 10.5, color: tone),
                  ),
                );
              }).toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: dimInk)),
          const SizedBox(height: 2),
          Text(
            value,
            style: theme.monoStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

// 移动端「系统诊断与日志」本机诊断 Tab：查看手机双文件轮转日志、复制全文与一键上传诊断包。
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/optical_state_widgets.dart';
import '../system_logs_repository.dart';
import 'system_log_tiles.dart';

/// 手机端本地轮转日志诊断 Tab。
class LocalLogsTab extends ConsumerStatefulWidget {
  const LocalLogsTab({super.key});

  @override
  ConsumerState<LocalLogsTab> createState() => _LocalLogsTabState();
}

class _LocalLogsTabState extends ConsumerState<LocalLogsTab> {
  String _levelFilter = '';
  bool _loading = true;
  bool _uploading = false;
  List<LocalLogEntry> _entries = const <LocalLogEntry>[];
  int _pendingUploadCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final entries = await AppLogger.instance.readRecentEntries(limit: 200);
    final pending = await AppLogger.instance.readPendingUploads();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _pendingUploadCount = pending.length;
      _loading = false;
    });
  }

  Future<void> _copyAll() async {
    final text = await AppLogger.instance.exportAsPlainText(limit: 200);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制本机脱敏诊断日志到剪贴板')),
    );
  }

  Future<void> _uploadToServer() async {
    setState(() => _uploading = true);
    try {
      final count = await ref
          .read(clientLogReporterProvider)
          .uploadRecentDiagnostics(limit: 200);
      ref.invalidate(systemLogsSummaryProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0 ? '已上传 $count 条本机诊断日志至服务端' : '本机暂无可上传日志',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatFriendlyError(e, fallback: '上传诊断日志失败'))),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _clearLocal() async {
    await AppLogger.instance.clearLocalLogs();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已清空本机诊断日志文件')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final filtered = _levelFilter.isEmpty
        ? _entries
        : _entries
            .where((e) => e.level == _levelFilter)
            .toList(growable: false);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          6,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 28,
        ),
        children: [
          OpticalSurfaceCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '本机保留最近 ${_entries.length} 条记录（双文件轮转上限 2MB · 已脱敏）',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _pendingUploadCount > 0
                      ? '待静默补传严重错误 $_pendingUploadCount 条，联网后自动同步至服务端。'
                      : '严重崩溃与 5xx 异常会自动离线排队补传，也可手动一键上传完整诊断包。',
                  style: TextStyle(fontSize: 11.5, color: dimInk),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _uploading || _entries.isEmpty
                          ? null
                          : _uploadToServer,
                      icon: const Icon(LucideIcons.upload, size: 15),
                      label: Text(_uploading ? '上传中...' : '一键上传至服务端'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _entries.isEmpty ? null : _copyAll,
                      icon: const Icon(LucideIcons.copy, size: 15),
                      label: const Text('复制全文'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _entries.isEmpty ? null : _clearLocal,
                      icon: const Icon(LucideIcons.trash2, size: 15),
                      label: const Text('清空'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final pair in const <(String, String)>[
                  ('', '全部'),
                  ('ERROR', '仅错误'),
                  ('WARNING', '仅警告'),
                  ('INFO', 'INFO'),
                ]) ...[
                  OpticalFilterPill(
                    label: pair.$2,
                    selected: _levelFilter == pair.$1,
                    onTap: () => setState(() => _levelFilter = pair.$1),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (filtered.isEmpty)
            const OpticalEmptyStateCard(
              icon: LucideIcons.smartphone,
              title: '暂无本机诊断日志',
              subtitle: '当前运行平稳，无异常或网络失败记录。',
            )
          else
            for (final item in filtered) ...[
              ExpandableLogEntryCard(
                createdAt: item.occurredAt,
                level: item.level,
                source: 'mobile',
                category: item.category,
                loggerName: item.loggerName,
                message: item.message,
                requestId: item.requestId,
                contextMap: item.context,
                traceback: item.traceback,
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

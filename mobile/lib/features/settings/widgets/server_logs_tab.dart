// 移动端「系统诊断与日志」服务端日志 Tab：24h 未读告警、临时 DEBUG 开关、任务台账与多维检索。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/optical_state_widgets.dart';
import '../system_logs_models.dart';
import '../system_logs_repository.dart';
import 'server_logs_summary_card.dart';
import 'system_log_tiles.dart';

/// 服务端持久化日志 Tab。
class ServerLogsTab extends ConsumerStatefulWidget {
  const ServerLogsTab({super.key});

  @override
  ConsumerState<ServerLogsTab> createState() => _ServerLogsTabState();
}

class _ServerLogsTabState extends ConsumerState<ServerLogsTab> {
  final TextEditingController _searchCtrl = TextEditingController();

  String _scope = 'all';
  bool _includeHealth = false;
  String _level = '';
  String _source = 'backend';
  String _query = '';
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _busyAction = false;
  String? _error;
  int _total = 0;
  List<SystemLogItemData> _items = const <SystemLogItemData>[];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload({bool refreshSummary = true}) async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    if (refreshSummary) {
      ref.invalidate(systemLogsSummaryProvider);
    }
    try {
      final res = await ref.read(systemLogsRepositoryProvider).fetchLogs(
            scope: _scope,
            level: _level.isEmpty ? null : _level,
            source: _source.isEmpty ? null : _source,
            query: _query.isEmpty ? null : _query,
            includeHealth: _includeHealth,
            page: 1,
            pageSize: 40,
          );
      if (!mounted) return;
      setState(() {
        _items = res.items;
        _total = res.total;
        _page = 1;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = formatFriendlyError(e, fallback: '加载服务端日志失败'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _items.length >= _total) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final res = await ref.read(systemLogsRepositoryProvider).fetchLogs(
            scope: _scope,
            level: _level.isEmpty ? null : _level,
            source: _source.isEmpty ? null : _source,
            query: _query.isEmpty ? null : _query,
            includeHealth: _includeHealth,
            page: nextPage,
            pageSize: 40,
          );
      if (!mounted) return;
      setState(() {
        _items = <SystemLogItemData>[..._items, ...res.items];
        _total = res.total;
        _page = nextPage;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatFriendlyError(e, fallback: '加载更多失败'))),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _acknowledge() async {
    setState(() => _busyAction = true);
    try {
      await ref.read(systemLogsRepositoryProvider).acknowledgeLogs();
      ref.invalidate(systemLogsSummaryProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已标记近 24 小时错误日志为已读')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatFriendlyError(e, fallback: '标记已读失败'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _toggleDebug(bool currentlyEnabled) async {
    setState(() => _busyAction = true);
    try {
      await ref.read(systemLogsRepositoryProvider).setDebugMode(
            enabled: !currentlyEnabled,
            durationMinutes: 30,
          );
      ref.invalidate(systemLogsSummaryProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !currentlyEnabled
                ? '已临时开启后端 DEBUG 日志（30 分钟后自动恢复）'
                : '已关闭后端临时 DEBUG 模式',
          ),
        ),
      );
      await _reload(refreshSummary: false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatFriendlyError(e, fallback: '切换 DEBUG 失败'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  void _filterByRequestId(String rid) {
    _searchCtrl.text = rid;
    setState(() => _query = rid);
    _reload(refreshSummary: false);
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(systemLogsSummaryProvider).valueOrNull;

    return RefreshIndicator(
      onRefresh: () => _reload(refreshSummary: true),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          6,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 28,
        ),
        children: [
          if (summary != null) ...[
            ServerLogsSummaryCard(
              summary: summary,
              busyAction: _busyAction,
              onAcknowledge: _acknowledge,
              onToggleDebug: () => _toggleDebug(summary.debugEnabled),
            ),
            const SizedBox(height: 10),
          ],
          // 范围切换（全量实时 vs 关键告警）+ 级别/来源筛选胶囊
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                OpticalFilterPill(
                  label: '全量实时',
                  selected: _scope == 'all',
                  onTap: () {
                    setState(() => _scope = 'all');
                    _reload(refreshSummary: false);
                  },
                ),
                const SizedBox(width: 6),
                OpticalFilterPill(
                  label: '关键告警',
                  selected: _scope == 'events',
                  onTap: () {
                    setState(() => _scope = 'events');
                    _reload(refreshSummary: false);
                  },
                ),
                if (_scope == 'all') ...[
                  const SizedBox(width: 6),
                  OpticalFilterPill(
                    label: _includeHealth ? '含探针' : '隐藏探针',
                    selected: _includeHealth,
                    onTap: () {
                      setState(() => _includeHealth = !_includeHealth);
                      _reload(refreshSummary: false);
                    },
                  ),
                ],
                const SizedBox(width: 8),
                for (final pair in const <(String, String)>[
                  ('', '全部级别'),
                  ('ERROR,CRITICAL', '仅错误'),
                  ('WARNING', '仅警告'),
                  ('INFO', 'INFO'),
                  ('DEBUG', 'DEBUG'),
                ]) ...[
                  OpticalFilterPill(
                    label: pair.$2,
                    selected: _level == pair.$1,
                    onTap: () {
                      setState(() => _level = pair.$1);
                      _reload(refreshSummary: false);
                    },
                  ),
                  const SizedBox(width: 6),
                ],
                for (final src in const <(String, String)>[
                  ('backend', 'API 端'),
                  ('web', 'Web 端'),
                  ('mobile', '移动端'),
                  ('scheduler', '后台任务'),
                  ('', '全部应用'),
                ]) ...[
                  OpticalFilterPill(
                    label: src.$2,
                    selected: _source == src.$1,
                    onTap: () {
                      setState(() => _source = src.$1);
                      _reload(refreshSummary: false);
                    },
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: '搜索关键词或 #request_id',
                    isDense: true,
                    prefixIcon: const Icon(LucideIcons.search, size: 16),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 15),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                              _reload(refreshSummary: false);
                            },
                          )
                        : null,
                  ),
                  onSubmitted: (v) {
                    setState(() => _query = v.trim());
                    _reload(refreshSummary: false);
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  setState(() => _query = _searchCtrl.text.trim());
                  _reload(refreshSummary: false);
                },
                child: const Text('查询'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            OpticalErrorStateCard(
              message: _error!,
              onRetry: () => _reload(refreshSummary: true),
            )
          else if (_items.isEmpty)
            const OpticalEmptyStateCard(
              icon: LucideIcons.fileText,
              title: '暂无匹配日志',
              subtitle: '当前筛选条件下没有服务端系统日志记录。',
            )
          else ...[
            for (final item in _items) ...[
              ExpandableLogEntryCard(
                createdAt: item.createdAt,
                level: item.level,
                source: item.source,
                category: item.category,
                loggerName: item.loggerName,
                message: item.message,
                requestId: item.requestId,
                contextMap: item.context,
                traceback: item.traceback,
                onTapRequestId: _filterByRequestId,
              ),
              const SizedBox(height: 8),
            ],
            if (_items.length < _total)
              Center(
                child: TextButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: Text(
                    _loadingMore
                        ? '正在加载...'
                        : '加载更多（${_items.length}/$_total）',
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

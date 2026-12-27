import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../shared/optical_calendar_dialog.dart';
import '../shared/optical_state_widgets.dart';
import 'settings_models.dart';
import 'settings_providers.dart';
import 'widgets/ops_tool_widgets.dart';

/// 运维工具全屏页：历史日快照回补 + 本地加密备份列表与立即备份。
class OpsToolsScreen extends ConsumerStatefulWidget {
  const OpsToolsScreen({super.key});

  @override
  ConsumerState<OpsToolsScreen> createState() => _OpsToolsScreenState();
}

class _OpsToolsScreenState extends ConsumerState<OpsToolsScreen> {
  late DateTime _startDate;
  late DateTime _endDate;
  bool _fetchOfficialNav = true;
  bool _backfilling = false;
  bool _backingUp = false;
  SnapshotBackfillResult? _backfillResult;
  BackupNowResult? _backupResult;
  String? _backfillError;
  String? _backupError;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _endDate = DateTime(now.year, now.month, now.day);
    _startDate = _endDate.subtract(const Duration(days: 30));
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final picked = await showOpticalSingleDateDialog(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
      title: isStart ? '选择起始日期' : '选择结束日期',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) _endDate = _startDate;
      } else {
        _endDate = picked;
        if (_startDate.isAfter(_endDate)) _startDate = _endDate;
      }
    });
  }

  Future<void> _runBackfill() async {
    final spanDays = _endDate.difference(_startDate).inDays + 1;
    if (spanDays > 366) {
      setState(() => _backfillError = '单次回补日期范围不能超过 366 天');
      return;
    }
    setState(() {
      _backfilling = true;
      _backfillError = null;
      _backfillResult = null;
    });
    try {
      final res = await ref.read(settingsRepositoryProvider).backfillSnapshots(
            startDate: _startDate,
            endDate: _endDate,
            fetchOfficialNav: _fetchOfficialNav,
          );
      if (!mounted) return;
      setState(() => _backfillResult = res);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '快照回补完成：重算 ${res.snapshotsRecalculated} 天，补录 K 线 ${res.navBarsUpserted} 条',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _backfillError = e.message);
    } catch (_) {
      if (mounted) setState(() => _backfillError = '快照回补执行失败');
    } finally {
      if (mounted) setState(() => _backfilling = false);
    }
  }

  Future<void> _runBackupNow() async {
    setState(() {
      _backingUp = true;
      _backupError = null;
      _backupResult = null;
    });
    try {
      final res = await ref.read(settingsRepositoryProvider).triggerBackupNow();
      ref.invalidate(localBackupsProvider);
      if (!mounted) return;
      setState(() => _backupResult = res);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '备份完成：${res.filename}（${formatFileSizeBytes(res.sizeBytes)}）',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _backupError = e.message);
    } catch (_) {
      if (mounted) setState(() => _backupError = '数据库备份执行失败');
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final backupsAsync = ref.watch(localBackupsProvider);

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
                  title: '快照回补与备份',
                  subtitle: '历史日快照重算 · 本地加密数据库备份',
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => ref.refresh(localBackupsProvider.future),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        4,
                        16,
                        MediaQuery.viewPaddingOf(context).bottom + 28,
                      ),
                      children: [
                        OpticalSurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(LucideIcons.history, size: 18, color: theme.primary),
                                  const SizedBox(width: 8),
                                  Text(
                                    '历史日快照回补',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: theme.text,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '按区间重算每日净资产、现金与投资盈亏快照（单次最多 366 天）。',
                                style: TextStyle(fontSize: 12, color: theme.textDim),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: OpsDatePickTile(
                                      label: '起始日期',
                                      value: formatDateYmd(_startDate),
                                      onTap: _backfilling
                                          ? null
                                          : () => _pickDate(isStart: true),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OpsDatePickTile(
                                      label: '结束日期',
                                      value: formatDateYmd(_endDate),
                                      onTap: _backfilling
                                          ? null
                                          : () => _pickDate(isStart: false),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '同时补拉官方净值 / 日 K 线',
                                      style: TextStyle(fontSize: 13, color: theme.text),
                                    ),
                                  ),
                                  Switch(
                                    value: _fetchOfficialNav,
                                    onChanged: _backfilling
                                        ? null
                                        : (v) => setState(() => _fetchOfficialNav = v),
                                  ),
                                ],
                              ),
                              if (_backfillResult != null) ...[
                                const SizedBox(height: 8),
                                OpsResultBanner(
                                  color: theme.finance.success,
                                  text:
                                      '已完成 ${_backfillResult!.startDate} ~ ${_backfillResult!.endDate}：处理 ${_backfillResult!.datesProcessed} 天，重算快照 ${_backfillResult!.snapshotsRecalculated} 天，补录 K 线 ${_backfillResult!.navBarsUpserted} 条。',
                                ),
                              ],
                              if (_backfillError != null) ...[
                                const SizedBox(height: 8),
                                OpsResultBanner(
                                  color: theme.finance.danger,
                                  text: _backfillError!,
                                ),
                              ],
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed: _backfilling ? null : _runBackfill,
                                icon: _backfilling
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(LucideIcons.refreshCw, size: 16),
                                label: Text(_backfilling ? '回补执行中...' : '执行快照回补'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        OpticalSurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(LucideIcons.databaseBackup, size: 18, color: theme.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '本地加密备份',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: theme.text,
                                      ),
                                    ),
                                  ),
                                  FilledButton.icon(
                                    onPressed: _backingUp ? null : _runBackupNow,
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      minimumSize: const Size(0, 38),
                                    ),
                                    icon: _backingUp
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : const Icon(LucideIcons.hardDriveDownload, size: 15),
                                    label: Text(_backingUp ? '备份中' : '立即备份'),
                                  ),
                                ],
                              ),
                              if (_backupResult != null) ...[
                                const SizedBox(height: 10),
                                OpsResultBanner(
                                  color: theme.finance.success,
                                  text:
                                      '新备份 ${_backupResult!.filename}（${formatFileSizeBytes(_backupResult!.sizeBytes)}）'
                                      '${_backupResult!.prunedCount > 0 ? ' · 已清理旧备份 ${_backupResult!.prunedCount} 份' : ''}'
                                      '${_backupResult!.remoteSynced ? ' · 已同步远端' : ''}',
                                ),
                              ],
                              if (_backupError != null) ...[
                                const SizedBox(height: 10),
                                OpsResultBanner(
                                  color: theme.finance.danger,
                                  text: _backupError!,
                                ),
                              ],
                              const SizedBox(height: 12),
                              backupsAsync.when(
                                loading: () => const OpticalSkeletonView(
                                  preset: OpticalSkeletonPreset.listPage,
                                  caption: '正在读取备份列表...',
                                ),
                                error: (err, _) => OpticalErrorStateCard(
                                  message: formatFriendlyError(err, fallback: '读取备份列表失败'),
                                  onRetry: () => ref.invalidate(localBackupsProvider),
                                ),
                                data: (files) {
                                  if (files.isEmpty) {
                                    return const OpticalEmptyStateCard(
                                      compact: true,
                                      icon: LucideIcons.hardDrive,
                                      title: '暂无本地备份文件',
                                      subtitle: '点击右上角「立即备份」创建加密快照',
                                    );
                                  }
                                  return Column(
                                    children: [
                                      for (var i = 0; i < files.length; i++) ...[
                                        if (i > 0) Divider(height: 12, color: theme.divider),
                                        OpsBackupFileRow(item: files[i]),
                                      ],
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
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

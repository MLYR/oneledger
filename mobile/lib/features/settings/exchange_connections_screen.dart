import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';
import '../../core/network/api_exception.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../shared/optical_state_widgets.dart';
import 'settings_models.dart';
import 'settings_providers.dart';
import 'widgets/exchange_connection_card.dart';
import 'widgets/exchange_connection_dialog.dart';

/// 币安只读 API 连接管理全屏页。
class ExchangeConnectionsScreen extends ConsumerStatefulWidget {
  const ExchangeConnectionsScreen({super.key});

  @override
  ConsumerState<ExchangeConnectionsScreen> createState() =>
      _ExchangeConnectionsScreenState();
}

class _ExchangeConnectionsScreenState
    extends ConsumerState<ExchangeConnectionsScreen> {
  String? _busyId;

  Future<void> _openEditor({ExchangeConnectionData? editing}) async {
    final saved = await ExchangeConnectionDialog.show(context, editing: editing);
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          editing == null ? '已绑定「${saved.label}」' : '已更新「${saved.label}」配置',
        ),
      ),
    );
    ref.invalidate(exchangeConnectionsProvider);
  }

  Future<void> _test(ExchangeConnectionData conn) async {
    setState(() => _busyId = conn.id);
    try {
      final res =
          await ref.read(settingsRepositoryProvider).testExchangeConnection(conn.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${conn.label}：${res.message}')),
      );
      ref.invalidate(exchangeConnectionsProvider);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('测试失败：${e.message}')),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _sync(ExchangeConnectionData conn) async {
    setState(() => _busyId = conn.id);
    try {
      final res =
          await ref.read(settingsRepositoryProvider).syncExchangeConnection(conn.id);
      if (!mounted) return;
      final msg = res.status == 'error'
          ? (res.errorMessage ?? '「${conn.label}」同步失败')
          : '「${conn.label}」已同步：现货 ${res.spotSyncedCount} 项，净权益 ${MoneyUtils.formatCurrency(res.actualEquityUsd, currency: 'USD')}';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      ref.invalidate(exchangeConnectionsProvider);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('同步失败：${e.message}')),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(ExchangeConnectionData conn) async {
    final confirm = await OpticalConfirmDialog.show(
      context,
      title: '删除币安连接？',
      message: '将移除「${conn.label}」的 API 配置及只读合约持仓缓存；已同步的资金账户与现货流水会保留。',
      confirmLabel: '确认删除',
      destructive: true,
    );
    if (confirm == null || !mounted) return;
    setState(() => _busyId = conn.id);
    try {
      await ref.read(settingsRepositoryProvider).deleteExchangeConnection(conn.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已删除连接「${conn.label}」')),
      );
      ref.invalidate(exchangeConnectionsProvider);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('删除失败：${e.message}')),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncList = ref.watch(exchangeConnectionsProvider);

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
                  title: '币安交易所连接',
                  subtitle: '只读 API · 现货/理财/合约权益同步',
                  onBack: () => Navigator.of(context).maybePop(),
                  trailing: OpticalButton(
                    label: '绑定',
                    icon: LucideIcons.plus,
                    variant: OpticalButtonVariant.primary,
                    size: OpticalButtonSize.sm,
                    pill: true,
                    onPressed: () => _openEditor(),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () =>
                        ref.refresh(exchangeConnectionsProvider.future),
                    child: asyncList.when(
                      loading: () => ListView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
                        children: const [
                          OpticalSkeletonView(
                            preset: OpticalSkeletonPreset.listPage,
                            caption: '正在读取币安连接...',
                          ),
                        ],
                      ),
                      error: (err, _) => ListView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.all(16),
                        children: [
                          OpticalErrorStateCard(
                            message: formatFriendlyError(err, fallback: '加载交易所连接失败'),
                            onRetry: () => ref.invalidate(exchangeConnectionsProvider),
                          ),
                        ],
                      ),
                      data: (items) {
                        if (items.isEmpty) {
                          return ListView(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            padding: const EdgeInsets.all(16),
                            children: [
                              OpticalEmptyStateCard(
                                icon: LucideIcons.shieldCheck,
                                title: '尚未绑定币安账户',
                                subtitle: '添加只读 API Key 后即可自动同步现货、理财、资金及合约净权益',
                                actionLabel: '绑定币安连接',
                                onAction: () => _openEditor(),
                              ),
                            ],
                          );
                        }
                        return ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          padding: EdgeInsets.fromLTRB(
                            16,
                            4,
                            16,
                            MediaQuery.viewPaddingOf(context).bottom + 28,
                          ),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (_, idx) {
                            final conn = items[idx];
                            return ExchangeConnectionCard(
                              conn: conn,
                              busy: _busyId == conn.id,
                              onTest: () => _test(conn),
                              onSync: () => _sync(conn),
                              onEdit: () => _openEditor(editing: conn),
                              onDelete: () => _delete(conn),
                            );
                          },
                        );
                      },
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

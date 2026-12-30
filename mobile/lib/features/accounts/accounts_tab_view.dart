import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../../ui/theme/theme_controller.dart';
import '../investments/investment_providers.dart';
import '../ledger/ledger_providers.dart';
import '../overview/overview_providers.dart';
import '../shared/optical_state_widgets.dart';
import '../shell/shell_state.dart';
import 'account_models.dart';
import 'account_providers.dart';
import 'widgets/account_form_sheet.dart';
import 'widgets/account_group_card.dart';
import 'widgets/account_holdings_card.dart';
import 'widgets/account_transfer_sheet.dart';

/// 多账户资产总览 Tab 视图（底栏第 3 槽）。
class AccountsTabView extends ConsumerWidget {
  const AccountsTabView({super.key});

  static const _filterTabs = <(String, String)>[
    ('all', '全部'),
    ('cash', '日常资金'),
    ('investment', '投资账户'),
    ('liability', '信用卡负债'),
  ];

  void _openPositions(WidgetRef ref, AccountSummaryItem item) {
    // 依据该账户实际持仓市值最大的品类智能直达（基金→1、币现货→2、合约→3、股票→0）。
    final allPositions = ref.read(positionsProvider).valueOrNull?.items ?? const [];
    navigateInShell(
      ref,
      branchIndex: 1,
      ledgerPrimaryTab: 1,
      ledgerInvestSubTab: resolveAccountInvestSubTab(item, allPositions),
    );
  }

  void _openQuickEntry(WidgetRef ref, AccountSummaryItem item) {
    final open = ref.read(openQuickEntryCallbackProvider);
    open?.call(
      QuickEntryPrefill(
        txType: 'expense',
        accountId: item.id,
      ),
    );
  }

  Future<void> _onRefresh(WidgetRef ref) async {
    ref.invalidate(accountsSummaryProvider);
    ref.invalidate(accountsListProvider);
    await ref.read(accountsSummaryProvider.future).catchError(
          (_) => throw const ApiException(message: '刷新失败'),
        );
  }

  Future<void> _deleteArchived(
    BuildContext context,
    WidgetRef ref,
    AccountSummaryItem item,
  ) async {
    final confirmed = await OpticalConfirmDialog.show(
      context,
      title: '永久删除已归档账户',
      message: '确认永久删除「${item.name}」及其关联历史流水与校准记录？此操作不可撤销。',
      confirmLabel: '永久删除',
      destructive: true,
    );
    if (confirmed != 'confirmed' || !context.mounted) return;
    try {
      await ref.read(accountRepositoryProvider).deleteAccountPermanently(item.id);
      ref.invalidate(accountsSummaryProvider);
      unawaited(refreshOverviewAll(ref));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已删除归档账户「${item.name}」')),
        );
      }
    } on ApiException catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final privacy = ref.watch(themeControllerProvider.select((s) => s.privacyMode));
    final groupFilter = ref.watch(accountGroupFilterProvider);
    final showArchived = ref.watch(showArchivedAccountsProvider);
    final summaryAsync = ref.watch(accountsSummaryProvider);
    // 轻度预热持仓缓存，用于跨分组账户（如支付宝基金）点击「看持仓」时精准直达品类子页。
    ref.watch(positionsProvider);

    return summaryAsync.when(
      loading: () => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: const [
          OpticalSkeletonView(
            preset: OpticalSkeletonPreset.heroAndList,
            caption: '正在加载账户资产...',
          ),
        ],
      ),
      error: (err, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        child: OpticalErrorStateCard(
          message: formatFriendlyError(err, fallback: '加载账户列表失败'),
          onRetry: () => ref.invalidate(accountsSummaryProvider),
        ),
      ),
      data: (summary) {
        final filtered = groupFilter == 'all'
            ? summary.items
            : summary.items
                .where((a) => a.group == groupFilter)
                .toList(growable: false);
        // 按现金日常、投资、信用卡负债三组拆分展示，与 Web 账户语义对齐。
        final cashItems =
            filtered.where((a) => a.group == 'cash').toList(growable: false);
        final investItems = filtered
            .where((a) => a.group == 'investment')
            .toList(growable: false);
        final liabilityItems = filtered
            .where((a) => a.group == 'liability')
            .toList(growable: false);

        return RefreshIndicator(
          onRefresh: () => _onRefresh(ref),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: [
              if (summary.fromCache) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: theme.finance.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '当前展示离线缓存数据，联网后下拉刷新获取最新余额。',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.finance.warning,
                    ),
                  ),
                ),
              ],
              AccountSummaryBanner(summary: summary, privacyMode: privacy),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _filterTabs.map((pair) {
                          final selected = groupFilter == pair.$1;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: OpticalFilterPill(
                              label: pair.$2,
                              selected: selected,
                              onTap: () => ref
                                  .read(accountGroupFilterProvider.notifier)
                                  .state = pair.$1,
                            ),
                          );
                        }).toList(growable: false),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OpticalIconAction(
                    icon: LucideIcons.plus,
                    tooltip: '新建账户',
                    variant: OpticalIconActionVariant.tonal,
                    size: OpticalIconActionSize.md,
                    circular: true,
                    onPressed: () => showAccountFormSheet(context),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(
                    '显示已归档',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: OpticalSurfaceCard.inkOnPlane(
                        context,
                        theme.textDim,
                      ),
                      shadows: OpticalSurfaceCard.planeTextShadows(context),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch(
                    value: showArchived,
                    onChanged: (v) => ref
                        .read(showArchivedAccountsProvider.notifier)
                        .state = v,
                  ),
                  const Spacer(),
                  // 少于 2 个账户时禁用资金划转入口。
                  OpticalButton(
                    label: '资金划转',
                    icon: LucideIcons.arrowLeftRight,
                    variant: OpticalButtonVariant.tonal,
                    size: OpticalButtonSize.xs,
                    pill: true,
                    onPressed: summary.items.length < 2
                        ? null
                        : () => showAccountTransferSheet(
                              context,
                              accounts: summary.items,
                            ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (filtered.isEmpty)
                OpticalEmptyStateCard(
                  icon: LucideIcons.wallet,
                  title: '当前分组暂无账户',
                  subtitle: '创建银行卡、现金、券商或信用卡账户以统一汇总资产',
                  actionLabel: '新建账户',
                  onAction: () => showAccountFormSheet(context),
                ),
              if (cashItems.isNotEmpty) ...[
                AccountGroupCard(
                  title: '日常资金',
                  groupKind: 'cash',
                  items: cashItems,
                  baseCurrency: summary.baseCurrency,
                  privacyMode: privacy,
                  onTapAccount: (a) => context.push('/accounts/${a.id}'),
                  onQuickEntry: (a) => _openQuickEntry(ref, a),
                  onTransferOrRepay: (a) => showAccountTransferSheet(
                    context,
                    accounts: summary.items,
                    fromAccount: a,
                  ),
                  onViewPositions: (a) => _openPositions(ref, a),
                  onCalibrate: (a) => showAccountFormSheet(
                    context,
                    editing: a,
                    focusCalibration: true,
                  ),
                  onDeleteArchived: (a) => _deleteArchived(context, ref, a),
                ),
                const SizedBox(height: 10),
              ],
              if (investItems.isNotEmpty) ...[
                AccountGroupCard(
                  title: '投资账户',
                  groupKind: 'investment',
                  items: investItems,
                  baseCurrency: summary.baseCurrency,
                  privacyMode: privacy,
                  onTapAccount: (a) => context.push('/accounts/${a.id}'),
                  onQuickEntry: (a) => _openQuickEntry(ref, a),
                  onTransferOrRepay: (a) => showAccountTransferSheet(
                    context,
                    accounts: summary.items,
                    fromAccount: a,
                  ),
                  onViewPositions: (a) => _openPositions(ref, a),
                  onCalibrate: (a) => showAccountFormSheet(
                    context,
                    editing: a,
                    focusCalibration: true,
                  ),
                  onDeleteArchived: (a) => _deleteArchived(context, ref, a),
                ),
                const SizedBox(height: 10),
              ],
              if (liabilityItems.isNotEmpty)
                AccountGroupCard(
                  title: '信用卡负债',
                  groupKind: 'liability',
                  items: liabilityItems,
                  baseCurrency: summary.baseCurrency,
                  privacyMode: privacy,
                  onTapAccount: (a) => context.push('/accounts/${a.id}'),
                  onQuickEntry: (a) => _openQuickEntry(ref, a),
                  onTransferOrRepay: (a) => showAccountTransferSheet(
                    context,
                    accounts: summary.items,
                    toAccount: a,
                    isRepayment: true,
                  ),
                  onViewPositions: (a) => _openPositions(ref, a),
                  onCalibrate: (a) => showAccountFormSheet(
                    context,
                    editing: a,
                    focusCalibration: true,
                  ),
                  onDeleteArchived: (a) => _deleteArchived(context, ref, a),
                ),
            ],
          ),
        );
      },
    );
  }
}

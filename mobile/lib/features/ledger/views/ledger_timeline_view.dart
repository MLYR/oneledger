import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../../ui/theme/theme_controller.dart';
import '../../shared/optical_state_widgets.dart';
import '../../shared/stats_date_range_bar.dart';
import '../../shell/shell_state.dart';
import '../ledger_models.dart';
import '../ledger_providers.dart';
import '../widgets/ledger_timeline_widgets.dart';
import '../widgets/transaction_detail_sheet.dart';

/// 账单流水时间轴：StatsDateRangeBar + 3-KPI + 筛选胶囊 + 周块（可折叠）→ 天块 → 明细行。
class LedgerTimelineView extends ConsumerWidget {
  const LedgerTimelineView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final range = ref.watch(ledgerRangeProvider);
    final txTypeFilter = ref.watch(ledgerTxTypeFilterProvider);
    final catFilter = ref.watch(ledgerCategoryFilterProvider);
    final collapsedWeeks = ref.watch(ledgerCollapsedWeeksProvider);
    final pendingCount = ref.watch(pendingOutboxCountProvider).valueOrNull ?? 0;

    final txAsync = ref.watch(ledgerTransactionsProvider);
    final accounts =
        ref.watch(accountsListProvider).valueOrNull ?? const <AccountOption>[];
    final categories =
        ref.watch(categoriesTreeProvider).valueOrNull ?? const <CategoryNode>[];
    final accountNames = <String, String>{
      for (final a in accounts) a.id: a.name,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsDateRangeBar(
          filter: range,
          onChanged: (next) {
            ref.read(ledgerRangeProvider.notifier).state = next;
          },
        ),
        const SizedBox(height: 10),
        if (pendingCount > 0) ...[
          _OfflineOutboxBanner(
            pendingCount: pendingCount,
            // 补发完成后立刻失效流水/统计缓存，确保离线写入与远端视图一致。
            onSync: () async {
              final result =
                  await ref.read(outboxSyncServiceProvider).flushPending();
              invalidateAfterLedgerMutation(ref);
              if (!context.mounted) return;
              final msg = result.failed > 0
                  ? '已补发 ${result.succeeded} 笔，${result.failed} 笔待网络恢复重试'
                  : '已同步 ${result.succeeded} 笔离线账单';
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(msg)),
              );
            },
          ),
          const SizedBox(height: 10),
        ],
        txAsync.when(
          loading: () => const OpticalSkeletonView(
            preset: OpticalSkeletonPreset.listPage,
            caption: '正在加载账单流水...',
          ),
          error: (err, _) => OpticalErrorStateCard(
            message: formatFriendlyError(err, fallback: '无法加载账单流水'),
            onRetry: () => ref.invalidate(ledgerTransactionsProvider),
          ),
          data: (page) {
            final weeks = groupTransactionsByWeekAndDay(page.items);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LedgerKpiSummaryCard(
                  expense: page.filteredExpenseBase,
                  income: page.filteredIncomeBase,
                  net: page.filteredNetBase,
                  totalCount: page.total,
                  baseCurrency: page.baseCurrency,
                  privacyMode: privacy,
                ),
                const SizedBox(height: 10),
                _FilterStrip(
                  selectedType: txTypeFilter,
                  categoryFilter: catFilter,
                  onSelectType: (next) {
                    ref.read(ledgerTxTypeFilterProvider.notifier).state = next;
                  },
                  onClearCategory: () {
                    ref.read(ledgerCategoryFilterProvider.notifier).state = null;
                  },
                ),
                const SizedBox(height: 10),
                if (weeks.isEmpty)
                  OpticalEmptyStateCard(
                    icon: LucideIcons.receiptText,
                    title: '当前筛选范围暂无账单记录',
                    subtitle: '切换日期范围或点击下方记一笔开始记录收支',
                    actionLabel: '记一笔',
                    onAction: () =>
                        ref.read(openQuickEntryCallbackProvider)?.call(null),
                  )
                else
                  for (var i = 0; i < weeks.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    LedgerWeekGroupCard(
                      week: weeks[i],
                      collapsed: collapsedWeeks.contains(weeks[i].weekKey),
                      privacyMode: privacy,
                      baseCurrency: page.baseCurrency,
                      accountNames: accountNames,
                      categories: categories,
                      onToggleCollapse: () {
                        final key = weeks[i].weekKey;
                        final next = Set<String>.from(collapsedWeeks);
                        if (!next.add(key)) {
                          next.remove(key);
                        }
                        ref.read(ledgerCollapsedWeeksProvider.notifier).state =
                            next;
                      },
                      onTapTransaction: (tx) {
                        TransactionDetailSheet.show(context, transaction: tx);
                      },
                    ),
                  ],
                // 仅展示最新页时提示缩小日期范围，避免前端静默遗漏历史记录。
                if (page.total > page.items.length) ...[
                  const SizedBox(height: 10),
                  Center(
                    child: Text(
                      '当前展示最新 ${page.items.length} / ${page.total} 笔，请缩小日期范围查看全部',
                      style: TextStyle(fontSize: 11, color: theme.textDim),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _OfflineOutboxBanner extends StatelessWidget {
  const _OfflineOutboxBanner({
    required this.pendingCount,
    required this.onSync,
  });

  final int pendingCount;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return OpticalSurfaceCard(
      flat: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      backgroundColor: theme.finance.warning.withValues(alpha: 0.12),
      child: Row(
        children: [
          Icon(LucideIcons.cloudOff, size: 16, color: theme.finance.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '有 $pendingCount 笔离线账单待同步',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: theme.text,
              ),
            ),
          ),
          TextButton(
            onPressed: onSync,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: const Text('立即补发'),
          ),
        ],
      ),
    );
  }
}

class _FilterStrip extends StatelessWidget {
  const _FilterStrip({
    required this.selectedType,
    required this.categoryFilter,
    required this.onSelectType,
    required this.onClearCategory,
  });

  final String? selectedType;
  final LedgerCategoryFilter? categoryFilter;
  final ValueChanged<String?> onSelectType;
  final VoidCallback onClearCategory;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    const options = <(String?, String)>[
      (null, '全部'),
      ('expense', '支出'),
      ('income', '收入'),
      ('transfer', '转账'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            _TypeChip(
              label: options[i].$2,
              selected: selectedType == options[i].$1,
              onTap: () => onSelectType(options[i].$1),
            ),
          ],
          if (categoryFilter != null) ...[
            const SizedBox(width: 8),
            InkWell(
              key: const ValueKey('ledger_clear_category_filter'),
              borderRadius: BorderRadius.circular(999),
              onTap: onClearCategory,
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: theme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: theme.primary.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.tag,
                      size: 12,
                      color: theme.primaryOnContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      categoryFilter!.name,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.primaryOnContainer,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      LucideIcons.x,
                      size: 12,
                      color: theme.primaryOnContainer,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OpticalFilterPill(
      label: label,
      selected: selected,
      onTap: onTap,
    );
  }
}

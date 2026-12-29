import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../core/network/api_exception.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/oneledger_category_icon.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../../ui/theme/theme_controller.dart';
import '../../shared/optical_state_widgets.dart';
import '../../shell/shell_state.dart';
import '../ledger_models.dart';
import '../ledger_providers.dart';
import '../widgets/budget_edit_dialog.dart';

/// 月度预算视图：本月总预算与一级分类进度条，点击分类带筛选跳回 `账单流水`。
class LedgerBudgetsView extends ConsumerWidget {
  const LedgerBudgetsView({super.key});

  // 80% 预算使用率进入预警色，超过 100% 切换为超支警示色。
  static final Decimal _warnRatio = Decimal.parse('0.8');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final range = ref.watch(ledgerRangeProvider);
    final yearMonth =
        '${range.calendarYear.toString().padLeft(4, '0')}-${range.calendarMonth.toString().padLeft(2, '0')}';

    final budgetsAsync = ref.watch(ledgerBudgetsProvider(yearMonth));
    final allCats =
        ref.watch(categoriesTreeProvider).valueOrNull ?? const <CategoryNode>[];
    final expenseRoots = allCats
        .where((c) => c.flowType == 'expense')
        .toList(growable: false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpticalSurfaceCard(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              OpticalIconAction(
                icon: LucideIcons.chevronLeft,
                tooltip: '上个月',
                variant: OpticalIconActionVariant.surface,
                size: OpticalIconActionSize.sm,
                onPressed: () {
                  ref.read(ledgerRangeProvider.notifier).state =
                      range.shiftMonth(-1);
                },
              ),
              Expanded(
                child: Text(
                  '${range.calendarYear}年${range.calendarMonth}月',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
              ),
              OpticalIconAction(
                icon: LucideIcons.chevronRight,
                tooltip: '下个月',
                variant: OpticalIconActionVariant.surface,
                size: OpticalIconActionSize.sm,
                onPressed: () {
                  ref.read(ledgerRangeProvider.notifier).state =
                      range.shiftMonth(1);
                },
              ),
              const SizedBox(width: 8),
              OpticalButton(
                label: '新增预算',
                icon: LucideIcons.plus,
                variant: OpticalButtonVariant.primary,
                size: OpticalButtonSize.sm,
                pill: true,
                onPressed: () => BudgetEditDialog.show(
                  context,
                  yearMonth: yearMonth,
                  expenseCategories: expenseRoots,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        budgetsAsync.when(
          loading: () => const OpticalSkeletonView(
            preset: OpticalSkeletonPreset.listPage,
            caption: '正在加载预算...',
          ),
          error: (err, _) => OpticalErrorStateCard(
            message: formatFriendlyError(err, fallback: '加载预算失败'),
            onRetry: () => ref.invalidate(ledgerBudgetsProvider(yearMonth)),
          ),
          data: (budgets) {
            if (budgets.isEmpty) {
              return OpticalEmptyStateCard(
                icon: LucideIcons.wallet,
                title: '本月尚未设置预算',
                subtitle: '为总支出或餐饮、购物等分类设置月度上限',
                actionLabel: '新增预算',
                onAction: () => BudgetEditDialog.show(
                  context,
                  yearMonth: yearMonth,
                  expenseCategories: expenseRoots,
                ),
              );
            }

            final totalBudget =
                budgets.where((b) => b.isTotal).firstOrNull;
            final categoryBudgets =
                budgets.where((b) => !b.isTotal).toList(growable: false);

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (totalBudget != null) ...[
                  _BudgetCard(
                    item: totalBudget,
                    highlighted: true,
                    privacyMode: privacy,
                    onTap: null,
                    onEdit: () => BudgetEditDialog.show(
                      context,
                      yearMonth: yearMonth,
                      expenseCategories: expenseRoots,
                      existing: totalBudget,
                    ),
                    onDelete: () => _confirmDelete(context, ref, totalBudget),
                  ),
                  const SizedBox(height: 10),
                ],
                for (var i = 0; i < categoryBudgets.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _BudgetCard(
                    item: categoryBudgets[i],
                    iconKey: CategoryNode.findIcon(
                      expenseRoots,
                      categoryBudgets[i].categoryId,
                    ),
                    highlighted: false,
                    privacyMode: privacy,
                    onTap: () {
                      final item = categoryBudgets[i];
                      ref.read(ledgerCategoryFilterProvider.notifier).state =
                          LedgerCategoryFilter(
                        id: item.categoryId,
                        name: item.displayName,
                      );
                      navigateInShell(
                        ref,
                        branchIndex: 1,
                        ledgerPrimaryTab: 0,
                        ledgerBookSubTab: 0,
                      );
                    },
                    onEdit: () => BudgetEditDialog.show(
                      context,
                      yearMonth: yearMonth,
                      expenseCategories: expenseRoots,
                      existing: categoryBudgets[i],
                    ),
                    onDelete: () =>
                        _confirmDelete(context, ref, categoryBudgets[i]),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    BudgetItem item,
  ) async {
    final confirmed = await OpticalConfirmDialog.show(
      context,
      title: '删除预算',
      message: '确认删除「${item.displayName}」（${item.yearMonth}）预算？不影响已入账流水。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (confirmed != 'confirmed') return;
    try {
      await ref.read(ledgerRepositoryProvider).deleteBudget(item.id);
      invalidateAfterLedgerMutation(ref);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除预算')),
      );
    } on ApiException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.item,
    this.iconKey,
    required this.highlighted,
    required this.privacyMode,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetItem item;
  final String? iconKey;
  final bool highlighted;
  final bool privacyMode;
  final VoidCallback? onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(
      context,
      theme.textDim,
      hero: highlighted,
    );
    final over = item.usageRatio > Decimal.one;
    final warning =
        !over && item.usageRatio >= LedgerBudgetsView._warnRatio;
    final barColor = over
        ? theme.finance.danger
        : warning
            ? theme.finance.warning
            : theme.primary;
    final pctInt = MoneyUtils.roundHalfUp(
      item.usageRatio * MoneyUtils.hundred,
      1,
    );
    // 进度条占比严格经 Decimal 钳制并转为整数 flex（0..1000），杜绝 double 误差。
    final clampedRatio = item.usageRatio <= Decimal.zero
        ? Decimal.zero
        : (item.usageRatio >= Decimal.one ? Decimal.one : item.usageRatio);
    final visualWidth = int.tryParse(
          MoneyUtils.roundHalfUp(clampedRatio * Decimal.fromInt(1000), 0)
              .toString(),
        ) ??
        0;

    return OpticalSurfaceCard(
      heroHighlight: highlighted,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    CategoryIconBadge(
                      iconKey: item.isTotal ? 'wallet' : iconKey,
                      size: highlighted ? 30 : 28,
                      borderRadius: 9,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        item.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: highlighted ? 15 : 13.5,
                          fontWeight: FontWeight.w700,
                          color: theme.text,
                        ),
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 4),
                      Icon(LucideIcons.chevronRight, size: 14, color: dimInk),
                    ],
                  ],
                ),
              ),
              Text(
                '${MoneyUtils.formatAmount(pctInt, fractionDigits: 1, privacyMode: privacyMode)}%',
                style: theme.monoStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: barColor,
                ),
              ),
              const SizedBox(width: 4),
              OpticalIconAction(
                icon: LucideIcons.pencil,
                tooltip: '编辑预算',
                variant: OpticalIconActionVariant.ghost,
                size: OpticalIconActionSize.sm,
                iconColor: dimInk,
                onPressed: onEdit,
              ),
              const SizedBox(width: 2),
              OpticalIconAction(
                icon: LucideIcons.trash2,
                tooltip: '删除预算',
                variant: OpticalIconActionVariant.danger,
                size: OpticalIconActionSize.sm,
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: highlighted ? 8 : 6,
              color: theme.surfaceRaised,
              child: Row(
                children: [
                  if (visualWidth > 0)
                    Expanded(
                      flex: visualWidth,
                      child: Container(color: barColor),
                    ),
                  if (visualWidth < 1000)
                    Expanded(
                      flex: 1000 - visualWidth,
                      child: const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Flexible(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '已用 ${MoneyUtils.formatCurrency(item.spentAmount, currency: item.currency, privacyMode: privacyMode)} / ${MoneyUtils.formatCurrency(item.amountLimit, currency: item.currency, privacyMode: privacyMode)}',
                    maxLines: 1,
                    style: theme.monoStyle(fontSize: 11.5, color: dimInk),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    over
                        ? '超支 ${MoneyUtils.formatCurrency(item.remainingAmount.abs(), currency: item.currency, privacyMode: privacyMode)}'
                        : '剩 ${MoneyUtils.formatCurrency(item.remainingAmount, currency: item.currency, privacyMode: privacyMode)}',
                    maxLines: 1,
                    style: theme.monoStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: over ? theme.finance.danger : theme.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

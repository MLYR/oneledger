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
import '../widgets/recurring_edit_dialog.dart';

/// 周期账单列表：下次执行倒计时、启停开关、`记一笔` 预填与新增/编辑/删除弹窗。
class LedgerRecurringView extends ConsumerWidget {
  const LedgerRecurringView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final rulesAsync = ref.watch(ledgerRecurringProvider);
    final accounts =
        ref.watch(accountsListProvider).valueOrNull ?? const <AccountOption>[];
    final categories =
        ref.watch(categoriesTreeProvider).valueOrNull ?? const <CategoryNode>[];
    final accountMap = <String, AccountOption>{
      for (final a in accounts) a.id: a,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpticalSurfaceCard(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(LucideIcons.repeat, size: 17, color: theme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '固定收支规则',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
              ),
              OpticalButton(
                label: '新增规则',
                icon: LucideIcons.plus,
                variant: OpticalButtonVariant.primary,
                size: OpticalButtonSize.sm,
                pill: true,
                onPressed: accounts.isEmpty
                    ? null
                    : () => RecurringEditDialog.show(
                          context,
                          accounts: accounts,
                          categories: categories,
                        ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        rulesAsync.when(
          loading: () => const OpticalSkeletonView(
            preset: OpticalSkeletonPreset.listPage,
            caption: '正在加载周期账单...',
          ),
          error: (err, _) => OpticalErrorStateCard(
            message: formatFriendlyError(err, fallback: '加载周期账单失败'),
            onRetry: () => ref.invalidate(ledgerRecurringProvider),
          ),
          data: (rules) {
            if (rules.isEmpty) {
              return OpticalEmptyStateCard(
                icon: LucideIcons.repeat,
                title: '暂无周期账单规则',
                subtitle: '可添加房租、工资或订阅扣费提醒',
                actionLabel: accounts.isEmpty ? null : '新增规则',
                onAction: accounts.isEmpty
                    ? null
                    : () => RecurringEditDialog.show(
                          context,
                          accounts: accounts,
                          categories: categories,
                        ),
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rules.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _RecurringCard(
                    rule: rules[i],
                    accountName: accountMap[rules[i].accountId]?.name ?? '未知账户',
                    categoryName: CategoryNode.findDisplayName(
                      categories,
                      rules[i].categoryId,
                    ),
                    categoryIcon: CategoryNode.findIcon(
                      categories,
                      rules[i].categoryId,
                    ),
                    privacyMode: privacy,
                    onToggleActive: (active) async {
                      try {
                        await ref
                            .read(ledgerRepositoryProvider)
                            .updateRecurringRule(
                              rules[i].id,
                              isActive: active,
                            );
                        invalidateAfterLedgerMutation(ref);
                      } on ApiException catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.message)),
                        );
                      }
                    },
                    // 周期规则仅提供到期提醒与一键预填，需用户确认保存后才会正式入账。
                    onQuickEntry: () {
                      final r = rules[i];
                      final open = ref.read(openQuickEntryCallbackProvider);
                      if (open == null) return;
                      open(
                        QuickEntryPrefill(
                          txType: r.txType,
                          amount: r.amount,
                          accountId: r.accountId,
                          toAccountId: r.toAccountId,
                          categoryId: r.categoryId,
                          categoryName: CategoryNode.findDisplayName(
                            categories,
                            r.categoryId,
                          ),
                          note: r.name,
                        ),
                      );
                    },
                    onEdit: () => RecurringEditDialog.show(
                      context,
                      accounts: accounts,
                      categories: categories,
                      existing: rules[i],
                    ),
                    onDelete: () => _confirmDelete(context, ref, rules[i]),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  /// 确认删除规则（仅删除规则配置，已生成的历史流水不受影响）。
  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    RecurringRuleItem rule,
  ) async {
    final confirmed = await OpticalConfirmDialog.show(
      context,
      title: '删除周期账单',
      message: '确认删除规则「${rule.name}」？已生成的历史流水不会被删除。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (confirmed != 'confirmed') return;
    try {
      await ref.read(ledgerRepositoryProvider).deleteRecurringRule(rule.id);
      invalidateAfterLedgerMutation(ref);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除周期账单')),
      );
    } on ApiException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }
}

class _RecurringCard extends StatelessWidget {
  const _RecurringCard({
    required this.rule,
    required this.accountName,
    this.categoryName,
    this.categoryIcon,
    required this.privacyMode,
    required this.onToggleActive,
    required this.onQuickEntry,
    required this.onEdit,
    required this.onDelete,
  });

  final RecurringRuleItem rule;
  final String accountName;
  final String? categoryName;
  final String? categoryIcon;
  final bool privacyMode;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onQuickEntry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final isIncome = rule.txType == 'income';
    final amountStr = isIncome
        ? MoneyUtils.formatCurrency(
            rule.amount,
            currency: rule.currency,
            showPlus: true,
            privacyMode: privacyMode,
          )
        : rule.txType == 'transfer'
            ? MoneyUtils.formatCurrency(
                rule.amount,
                currency: rule.currency,
                privacyMode: privacyMode,
              )
            : '−${MoneyUtils.formatCurrency(rule.amount, currency: rule.currency, privacyMode: privacyMode)}';

    return OpticalSurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CategoryIconBadge(
                iconKey: categoryIcon,
                txType: rule.txType,
                size: 32,
                borderRadius: 9,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            rule.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: rule.isActive ? theme.text : dimInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: rule.isActive
                                ? theme.primaryContainer
                                : theme.surfaceRaised,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            rule.countdownText(),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: rule.isActive
                                  ? theme.primaryOnContainer
                                  : dimInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${rule.cycleLabel} · $accountName${categoryName != null ? ' · $categoryName' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: dimInk),
                    ),
                  ],
                ),
              ),
              Switch(
                value: rule.isActive,
                onChanged: onToggleActive,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    amountStr,
                    maxLines: 1,
                    style: theme.monoStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isIncome ? theme.finance.income : theme.text,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OpticalButton(
                label: '记一笔',
                icon: LucideIcons.plusCircle,
                variant: OpticalButtonVariant.tonal,
                size: OpticalButtonSize.xs,
                pill: true,
                onPressed: onQuickEntry,
              ),
              const SizedBox(width: 4),
              OpticalIconAction(
                icon: LucideIcons.pencil,
                tooltip: '编辑规则',
                variant: OpticalIconActionVariant.ghost,
                size: OpticalIconActionSize.sm,
                iconColor: dimInk,
                onPressed: onEdit,
              ),
              const SizedBox(width: 2),
              OpticalIconAction(
                icon: LucideIcons.trash2,
                tooltip: '删除规则',
                variant: OpticalIconActionVariant.danger,
                size: OpticalIconActionSize.sm,
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

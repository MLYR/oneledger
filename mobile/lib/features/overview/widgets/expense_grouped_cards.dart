// 收支统计多层嵌套流水卡片子组件（月折叠卡 / 单日卡 / 明细行，纯 Decimal 展示）。
import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/icons/oneledger_category_icon.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../ledger/ledger_models.dart';
import 'expense_grouping_helpers.dart';
import 'overview_cards.dart';

/// 可折叠自然月汇总卡片（内嵌可折叠周块列表；支/收为 0 均隐藏）。
class ExpenseMonthAccordionCard extends StatelessWidget {
  const ExpenseMonthAccordionCard({
    super.key,
    required this.month,
    required this.expanded,
    required this.baseCurrency,
    required this.privacyMode,
    required this.onToggle,
    required this.child,
  });

  final ExpenseMonthGroup month;
  final bool expanded;
  final String baseCurrency;
  final bool privacyMode;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return OpticalSurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('expense_month_${month.monthKey}'),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(theme.cardCornerRadius),
              bottom: expanded
                  ? Radius.zero
                  : Radius.circular(theme.cardCornerRadius),
            ),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  Text(
                    month.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${month.count}笔',
                    style: TextStyle(fontSize: 11, color: dimInk),
                  ),
                  const Spacer(),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (month.expenseTotal > Decimal.zero)
                            Text(
                              '支 ${MoneyUtils.formatCurrency(month.expenseTotal, currency: baseCurrency, privacyMode: privacyMode)}',
                              style: theme.monoStyle(fontSize: 11, color: dimInk),
                            ),
                          if (month.expenseTotal > Decimal.zero &&
                              month.incomeTotal > Decimal.zero)
                            const SizedBox(width: 6),
                          if (month.incomeTotal > Decimal.zero)
                            Text(
                              '收 ${MoneyUtils.formatCurrency(month.incomeTotal, currency: baseCurrency, showPlus: true, privacyMode: privacyMode)}',
                              style: theme.monoStyle(
                                fontSize: 11,
                                color: theme.finance.income,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: expanded ? 0 : -0.25,
                    duration: OpticalMotion.resolveFeedback(context),
                    curve: OpticalMotion.standardCurve,
                    child: Icon(LucideIcons.chevronDown, size: 17, color: dimInk),
                  ),
                ],
              ),
            ),
          ),
          OpticalExpandable(expanded: expanded, child: child),
        ],
      ),
    );
  }
}

/// 单日直出流水卡片（仅当选单日或今天/昨天范围时使用；支/收为 0 均隐藏）。
class ExpenseCompactDayCard extends StatelessWidget {
  const ExpenseCompactDayCard({
    super.key,
    required this.group,
    required this.baseCurrency,
    required this.accountNames,
    required this.categories,
    required this.privacyMode,
    required this.onTapTransaction,
  });

  final ExpenseTxGroup group;
  final String baseCurrency;
  final Map<String, String> accountNames;
  final List<CategoryNode> categories;
  final bool privacyMode;
  final ValueChanged<LedgerTransaction> onTapTransaction;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return OpticalSurfaceCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                group.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${group.count}笔',
                style: TextStyle(fontSize: 11, color: dimInk),
              ),
              const Spacer(),
              if (group.expenseTotal > Decimal.zero)
                Text(
                  '支 ${MoneyUtils.formatCurrency(group.expenseTotal, currency: baseCurrency, privacyMode: privacyMode)}',
                  style: theme.monoStyle(fontSize: 11, color: dimInk),
                ),
              if (group.expenseTotal > Decimal.zero &&
                  group.incomeTotal > Decimal.zero)
                const SizedBox(width: 6),
              if (group.incomeTotal > Decimal.zero)
                Text(
                  '收 ${MoneyUtils.formatCurrency(group.incomeTotal, currency: baseCurrency, showPlus: true, privacyMode: privacyMode)}',
                  style: theme.monoStyle(
                    fontSize: 11,
                    color: theme.finance.income,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (final tx in group.items) ...[
            Divider(height: 1, color: theme.divider),
            _DayTxRow(
              tx: tx,
              accountNames: accountNames,
              categories: categories,
              privacyMode: privacyMode,
              onTap: () => onTapTransaction(tx),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayTxRow extends StatelessWidget {
  const _DayTxRow({
    required this.tx,
    required this.accountNames,
    required this.categories,
    required this.privacyMode,
    required this.onTap,
  });

  final LedgerTransaction tx;
  final Map<String, String> accountNames;
  final List<CategoryNode> categories;
  final bool privacyMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final catName = CategoryNode.findDisplayName(categories, tx.categoryId);
    final iconKey = CategoryNode.findIcon(categories, tx.categoryId);
    final title = (tx.note != null && tx.note!.trim().isNotEmpty)
        ? tx.note!.trim()
        : (catName ??
            switch (tx.txType) {
              'income' => '收入',
              'transfer' => '转账',
              _ => '支出',
            });
    final accText = tx.txType == 'transfer' && tx.toAccountId != null
        ? '${accountNames[tx.accountId] ?? '账户'} → ${accountNames[tx.toAccountId!] ?? '账户'}'
        : (accountNames[tx.accountId] ?? '账户');
    final amtStr = tx.txType == 'income'
        ? MoneyUtils.formatCurrency(
            tx.amount.abs(),
            currency: tx.currency,
            showPlus: true,
            privacyMode: privacyMode,
          )
        : (tx.txType == 'expense'
            ? (privacyMode
                ? '****'
                : '−${MoneyUtils.formatCurrency(tx.amount.abs(), currency: tx.currency)}')
            : MoneyUtils.formatCurrency(
                tx.amount.abs(),
                currency: tx.currency,
                privacyMode: privacyMode,
              ));
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            CategoryIconBadge(
              iconKey: iconKey,
              txType: tx.txType,
              size: 30,
              borderRadius: 9,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: theme.text,
                    ),
                  ),
                  Text(
                    '${catName != null && tx.note?.trim().isNotEmpty == true ? '$catName · ' : ''}$accText · ${formatLocalMdHm(tx.occurredAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: dimInk),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              amtStr,
              style: theme.monoStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: tx.txType == 'income' ? theme.finance.income : theme.text,
              ),
            ),
            const SizedBox(width: 2),
            Icon(LucideIcons.chevronRight, size: 14, color: theme.textDim),
          ],
        ),
      ),
    );
  }
}

import 'package:decimal/decimal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../ledger_models.dart';

export 'ledger_kpi_card.dart';

/// 可折叠自然周块（周汇总 → 天块 → 明细行）。
class LedgerWeekGroupCard extends StatelessWidget {
  const LedgerWeekGroupCard({
    super.key,
    required this.week,
    required this.collapsed,
    required this.privacyMode,
    required this.baseCurrency,
    required this.accountNames,
    required this.categories,
    required this.onToggleCollapse,
    required this.onTapTransaction,
  });

  final LedgerWeekGroup week;
  final bool collapsed;
  final bool privacyMode;
  final String baseCurrency;
  final Map<String, String> accountNames;
  final List<CategoryNode> categories;
  final VoidCallback onToggleCollapse;
  final ValueChanged<LedgerTransaction> onTapTransaction;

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
            key: ValueKey('ledger_week_${week.weekKey}'),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(theme.cardCornerRadius),
              bottom: collapsed
                  ? Radius.circular(theme.cardCornerRadius)
                  : Radius.zero,
            ),
            onTap: onToggleCollapse,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              week.label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: theme.text,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${week.count}笔',
                              style: TextStyle(fontSize: 11, color: dimInk),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 10,
                          runSpacing: 2,
                          children: [
                            Text(
                              '支 ${MoneyUtils.formatCurrency(week.expenseTotal, currency: baseCurrency, privacyMode: privacyMode)}',
                              style: theme.monoStyle(
                                fontSize: 11.5,
                                color: theme.textDim,
                              ),
                            ),
                            if (week.incomeTotal > Decimal.zero)
                              Text(
                                '收 ${MoneyUtils.formatCurrency(week.incomeTotal, currency: baseCurrency, showPlus: true, privacyMode: privacyMode)}',
                                style: theme.monoStyle(
                                  fontSize: 11.5,
                                  color: theme.finance.income,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: collapsed ? -0.25 : 0,
                    duration: OpticalTheme.motionOff(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 18,
                      color: dimInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!collapsed) ...[
            Divider(height: 1, thickness: 0.8, color: theme.divider),
            for (var dIdx = 0; dIdx < week.days.length; dIdx++) ...[
              if (dIdx > 0)
                Divider(height: 1, thickness: 0.6, color: theme.divider),
              _DayBlock(
                day: week.days[dIdx],
                baseCurrency: baseCurrency,
                privacyMode: privacyMode,
                accountNames: accountNames,
                categories: categories,
                onTapTransaction: onTapTransaction,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DayBlock extends StatelessWidget {
  const _DayBlock({
    required this.day,
    required this.baseCurrency,
    required this.privacyMode,
    required this.accountNames,
    required this.categories,
    required this.onTapTransaction,
  });

  final LedgerDayGroup day;
  final String baseCurrency;
  final bool privacyMode;
  final Map<String, String> accountNames;
  final List<CategoryNode> categories;
  final ValueChanged<LedgerTransaction> onTapTransaction;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.42 : 0.6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              Text(
                day.titleLabel,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: dimInk,
                ),
              ),
              const Spacer(),
              if (day.expenseTotal > Decimal.zero)
                Text(
                  '支 ${MoneyUtils.formatCurrency(day.expenseTotal, currency: baseCurrency, privacyMode: privacyMode)}',
                  style: theme.monoStyle(fontSize: 11, color: dimInk),
                ),
              if (day.expenseTotal > Decimal.zero &&
                  day.incomeTotal > Decimal.zero)
                const SizedBox(width: 8),
              if (day.incomeTotal > Decimal.zero)
                Text(
                  '收 ${MoneyUtils.formatCurrency(day.incomeTotal, currency: baseCurrency, showPlus: true, privacyMode: privacyMode)}',
                  style: theme.monoStyle(
                    fontSize: 11,
                    color: theme.finance.income,
                  ),
                ),
            ],
          ),
        ),
        for (var i = 0; i < day.items.length; i++) ...[
          if (i > 0)
            Divider(height: 1, thickness: 0.5, indent: 58, color: theme.divider),
          _TransactionRow(
            tx: day.items[i],
            privacyMode: privacyMode,
            accountNames: accountNames,
            categories: categories,
            onTap: () => onTapTransaction(day.items[i]),
          ),
        ],
      ],
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({
    required this.tx,
    required this.privacyMode,
    required this.accountNames,
    required this.categories,
    required this.onTap,
  });

  final LedgerTransaction tx;
  final bool privacyMode;
  final Map<String, String> accountNames;
  final List<CategoryNode> categories;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final isIncome = tx.txType == 'income';
    final isTransfer = tx.txType == 'transfer';
    final icon = isTransfer
        ? LucideIcons.arrowLeftRight
        : isIncome
            ? LucideIcons.arrowDownLeft
            : LucideIcons.receiptText;
    final iconColor = isTransfer
        ? theme.primary
        : isIncome
            ? theme.finance.income
            : theme.textDim;

    final catName = isTransfer
        ? '账户转账'
        : (CategoryNode.findDisplayName(categories, tx.categoryId) ?? '未分类');
    final noteText = (tx.note ?? '').trim();
    final accName = accountNames[tx.accountId] ?? '未知账户';
    final toAccName =
        tx.toAccountId != null ? accountNames[tx.toAccountId!] : null;
    final accountLabel =
        isTransfer && toAccName != null ? '$accName → $toAccName' : accName;
    final timeStr =
        '${tx.occurredAt.hour.toString().padLeft(2, '0')}:${tx.occurredAt.minute.toString().padLeft(2, '0')}';

    final amountStr = isTransfer
        ? MoneyUtils.formatCurrency(
            tx.amount,
            currency: tx.currency,
            privacyMode: privacyMode,
          )
        : isIncome
            ? MoneyUtils.formatCurrency(
                tx.amount,
                currency: tx.currency,
                showPlus: true,
                privacyMode: privacyMode,
              )
            : '−${MoneyUtils.formatCurrency(tx.amount, currency: tx.currency, privacyMode: privacyMode)}';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: iconColor),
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
                          noteText.isNotEmpty ? noteText : catName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: theme.text,
                          ),
                        ),
                      ),
                      if (tx.source != 'manual') ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color:
                                theme.primaryContainer.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tx.sourceLabel,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: theme.primaryOnContainer,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$catName · $accountLabel · $timeStr',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: dimInk),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              amountStr,
              style: theme.monoStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: isIncome ? theme.finance.income : theme.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

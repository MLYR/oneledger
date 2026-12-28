import 'package:decimal/decimal.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/icons/oneledger_category_icon.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/date_range_state.dart';
import '../../shared/optical_state_widgets.dart';
import '../ledger_models.dart';

/// 记一笔抽屉顶栏（标题 + 自动记账入口胶囊 + 关闭按钮）。
class QuickEntryHeader extends StatelessWidget {
  const QuickEntryHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Row(
      children: [
        Text(
          '手动记一笔',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: theme.text,
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          key: const Key('quick_entry_auto_bookkeeping_chip'),
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            Navigator.of(context).pop();
            context.push('/settings/auto-bookkeeping');
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: theme.primaryContainer,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: theme.primary.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.scanLine,
                  size: 13,
                  color: theme.primaryOnContainer,
                ),
                const SizedBox(width: 4),
                Text(
                  '自动记账',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.primaryOnContainer,
                  ),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        IconButton(
          tooltip: '关闭',
          visualDensity: VisualDensity.compact,
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(LucideIcons.x, size: 19, color: theme.textDim),
        ),
      ],
    );
  }
}

/// 记一笔金额展示栏（含实时表达式求值预览）。
class QuickEntryAmountBar extends StatelessWidget {
  const QuickEntryAmountBar({
    super.key,
    required this.currency,
    required this.expression,
    required this.evaluated,
    required this.hasOperator,
  });

  final String currency;
  final String expression;
  final Decimal evaluated;
  final bool hasOperator;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.surfaceRaised,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.primary.withValues(alpha: 0.25),
          width: 0.9,
        ),
      ),
      child: Row(
        children: [
          Text(
            MoneyUtils.currencySymbol(currency),
            style: theme.monoStyle(fontSize: 20, color: theme.textDim),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                expression.isEmpty ? '0.00' : expression,
                maxLines: 1,
                style: theme.monoStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  color: expression.isEmpty ? theme.textDim : theme.text,
                ),
              ),
            ),
          ),
          if (hasOperator)
            Text(
              '= ${MoneyUtils.formatAmount(evaluated, fractionDigits: 2)}',
              style: theme.monoStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: theme.primary,
              ),
            ),
        ],
      ),
    );
  }
}

/// 记一笔账户（含转账双账户）与日期选择行。
class QuickEntryAccountDateRow extends StatelessWidget {
  const QuickEntryAccountDateRow({
    super.key,
    required this.txType,
    required this.accounts,
    required this.activeAccountId,
    required this.toAccountId,
    required this.occurredAt,
    required this.onAccountChanged,
    required this.onToAccountChanged,
    required this.onPickDate,
  });

  final String txType;
  final List<AccountOption> accounts;
  final String? activeAccountId;
  final String? toAccountId;
  final DateTime occurredAt;
  final ValueChanged<String?> onAccountChanged;
  final ValueChanged<String?> onToAccountChanged;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final safeToId = toAccountId != null &&
            accounts.any((a) => a.id == toAccountId && a.id != activeAccountId)
        ? toAccountId
        : accounts.where((a) => a.id != activeAccountId).firstOrNull?.id;

    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          filled: true,
          fillColor: theme.surfaceRaised,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: theme.divider),
          ),
        );

    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: activeAccountId,
            isExpanded: true,
            decoration: deco(txType == 'transfer' ? '转出' : '账户'),
            items: [
              for (final a in accounts)
                DropdownMenuItem(
                  value: a.id,
                  child: Text(a.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onAccountChanged,
          ),
        ),
        if (txType == 'transfer' && accounts.length > 1) ...[
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: safeToId,
              isExpanded: true,
              decoration: deco('转入'),
              items: [
                for (final a in accounts.where((a) => a.id != activeAccountId))
                  DropdownMenuItem(
                    value: a.id,
                    child: Text(a.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: onToAccountChanged,
            ),
          ),
        ],
        const SizedBox(width: 8),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPickDate,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: theme.surfaceRaised,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.divider),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.calendar, size: 14, color: theme.textDim),
                const SizedBox(width: 4),
                Text(
                  DateRangeFilter.formatMd(occurredAt),
                  style: theme.monoStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 记一笔两级分类级联选择器。
class QuickEntryCategoryPicker extends StatelessWidget {
  const QuickEntryCategoryPicker({
    super.key,
    required this.roots,
    required this.activeParent,
    required this.selectedCategoryId,
    required this.onSelectParent,
    required this.onSelectChild,
  });

  final List<CategoryNode> roots;
  final CategoryNode? activeParent;
  final String? selectedCategoryId;
  final ValueChanged<CategoryNode> onSelectParent;
  final void Function(CategoryNode parent, CategoryNode child, bool selected)
      onSelectChild;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < roots.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                OpticalFilterPill(
                  label: roots[i].name,
                  leadingIcon: categoryIconData(roots[i].icon),
                  selected: activeParent?.id == roots[i].id,
                  onTap: () => onSelectParent(roots[i]),
                ),
              ],
            ],
          ),
        ),
        if (activeParent != null && activeParent!.children.isNotEmpty) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < activeParent!.children.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  OpticalFilterPill(
                    label: activeParent!.children[i].name,
                    selected:
                        selectedCategoryId == activeParent!.children[i].id,
                    onTap: () {
                      final child = activeParent!.children[i];
                      onSelectChild(
                        activeParent!,
                        child,
                        selectedCategoryId != child.id,
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

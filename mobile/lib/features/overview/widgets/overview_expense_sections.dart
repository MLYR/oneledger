import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../../ui/buttons/optical_button.dart';
import '../../../ui/icons/oneledger_category_icon.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../shared/category_donut_chart.dart';
import '../../shared/date_range_state.dart';
import '../../shell/shell_state.dart';
import '../overview_models.dart';
import '../overview_providers.dart';
import 'overview_cards.dart';

/// 收支统计选中日摘要卡（含「+ 补记该日」快捷入口）。
class ExpenseSelectedDayCard extends StatelessWidget {
  const ExpenseSelectedDayCard({
    super.key,
    required this.date,
    required this.point,
    required this.baseCurrency,
    required this.privacyMode,
    required this.onBackfillDay,
    this.onClearSelectedDay,
  });

  final DateTime date;
  final DailyExpensePoint? point;
  final String baseCurrency;
  final bool privacyMode;
  final VoidCallback onBackfillDay;
  final VoidCallback? onClearSelectedDay;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final exp = point?.amount ?? Decimal.zero;
    final inc = point?.incomeAmount ?? Decimal.zero;
    final net = point?.netAmount ?? Decimal.zero;

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${DateRangeFilter.formatYmd(date)} ${DateRangeFilter.weekdayZh(date)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.monoStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onClearSelectedDay != null) ...[
                const SizedBox(width: 6),
                OpticalButton(
                  label: '查看整段',
                  variant: OpticalButtonVariant.ghost,
                  size: OpticalButtonSize.xs,
                  pill: true,
                  accentColor: theme.primaryOnRaised,
                  onPressed: onClearSelectedDay,
                ),
              ],
              const SizedBox(width: 4),
              OpticalButton(
                label: '补记该日',
                icon: LucideIcons.plus,
                variant: OpticalButtonVariant.tonal,
                size: OpticalButtonSize.xs,
                pill: true,
                onPressed: onBackfillDay,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '支 ${MoneyUtils.formatCurrency(exp, currency: baseCurrency, privacyMode: privacyMode)}',
                    maxLines: 1,
                    style: theme.monoStyle(fontSize: 12, color: theme.text),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '收 ${MoneyUtils.formatCurrency(inc, currency: baseCurrency, privacyMode: privacyMode)}',
                    maxLines: 1,
                    style: theme.monoStyle(
                      fontSize: 12,
                      color: theme.finance.income,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${point?.txCount ?? 0}笔 · 净${MoneyUtils.formatAmount(net, fractionDigits: 0, showPlus: true, privacyMode: privacyMode)}',
                    maxLines: 1,
                    style: TextStyle(fontSize: 11, color: dimInk),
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

/// 分类环形图二级下钻卡（支持返回一级与携带分类筛选跳消费账本）。
class ExpenseCategoryDrillCard extends ConsumerWidget {
  const ExpenseCategoryDrillCard({
    super.key,
    required this.categories,
    required this.drillCategoryName,
    required this.privacyMode,
  });

  final List<CategoryExpenseItem> categories;
  final String? drillCategoryName;
  final bool privacyMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OpticalTheme.of(context);
    final palette = deriveOverviewPalette(theme);
    CategoryExpenseItem? drilled;
    if (drillCategoryName != null) {
      for (final c in categories) {
        if (c.categoryName == drillCategoryName) {
          drilled = c;
          break;
        }
      }
    }

    final slices = drilled != null
        ? [
            for (var i = 0; i < drilled.children.length; i++)
              DonutSlice(
                key: drilled.children[i].categoryName,
                label: drilled.children[i].categoryName,
                value: drilled.children[i].amount,
                color: palette[i % palette.length],
                categoryId: drilled.children[i].categoryId,
              ),
          ]
        : [
            for (var i = 0; i < categories.length; i++)
              DonutSlice(
                key: categories[i].categoryName,
                label: categories[i].categoryName,
                value: categories[i].amount,
                color: palette[i % palette.length],
                categoryId: categories[i].categoryId,
              ),
          ];

    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  drilled != null ? '分类占比 · ${drilled.categoryName}' : '支出分类占比',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
              ),
              if (drilled != null) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => ref
                      .read(expenseDrillCategoryProvider.notifier)
                      .state = null,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Text(
                      '返回一级',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.textDim,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _jumpToLedger(
                    ref,
                    id: drilled!.categoryId,
                    name: drilled.categoryName,
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Text(
                      '看账本流水 ›',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.primaryOnSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          OpticalDonutChart(
            slices: slices,
            centerLabel: drilled != null ? drilled.categoryName : '总支出',
            privacyMode: privacyMode,
            onSelectSlice: (slice) {
              if (drilled == null) {
                CategoryExpenseItem? target;
                for (final c in categories) {
                  if (c.categoryName == slice.key) {
                    target = c;
                    break;
                  }
                }
                if (target != null && target.children.isNotEmpty) {
                  ref.read(expenseDrillCategoryProvider.notifier).state =
                      target.categoryName;
                } else {
                  _jumpToLedger(
                    ref,
                    id: slice.categoryId,
                    name: slice.label,
                  );
                }
              } else {
                _jumpToLedger(ref, id: slice.categoryId, name: slice.label);
              }
            },
          ),
        ],
      ),
    );
  }

  void _jumpToLedger(WidgetRef ref, {String? id, required String name}) {
    ref.read(ledgerCategoryFilterProvider.notifier).state =
        LedgerCategoryFilter(id: id, name: name);
    navigateInShell(
      ref,
      branchIndex: 1,
      ledgerPrimaryTab: 0,
      ledgerBookSubTab: 0,
    );
  }
}

/// 大额消费 Top 5 卡片。
class ExpenseTopExpensesCard extends StatelessWidget {
  const ExpenseTopExpensesCard({
    super.key,
    required this.items,
    required this.privacyMode,
    this.onTapItem,
  });

  final List<RecentTxItem> items;
  final bool privacyMode;
  final ValueChanged<RecentTxItem>? onTapItem;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final shown = items.take(5).toList(growable: false);
    return OpticalSurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OverviewSectionHeader(title: '大额消费 Top 5'),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: Text(
                  '当前区间暂无大额支出',
                  style: TextStyle(fontSize: 12, color: dimInk),
                ),
              ),
            )
          else
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) Divider(height: 10, color: theme.divider),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onTapItem != null ? () => onTapItem!(shown[i]) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        CategoryIconBadge(
                          iconKey: shown[i].categoryIcon,
                          txType: shown[i].txType,
                          size: 32,
                          borderRadius: 9,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                shown[i].note?.isNotEmpty == true
                                    ? shown[i].note!
                                    : (shown[i].categoryName ?? '消费支出'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: theme.text,
                                ),
                              ),
                              Text(
                                '${shown[i].accountName} · ${formatLocalMdHm(shown[i].occurredAt)}',
                                style: TextStyle(fontSize: 11, color: dimInk),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          privacyMode
                              ? '****'
                              : '−${MoneyUtils.formatCurrency(shown[i].amount.abs(), currency: shown[i].currency)}',
                          style: theme.monoStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: theme.text,
                          ),
                        ),
                        if (onTapItem != null) ...[
                          const SizedBox(width: 2),
                          Icon(
                            LucideIcons.chevronRight,
                            size: 14,
                            color: theme.textDim,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}

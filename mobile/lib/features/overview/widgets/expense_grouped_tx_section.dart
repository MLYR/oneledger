// 收支统计多层嵌套流水明细组件：与账本记账一致采用「周→日→明细」，长周期外包可折叠「月」。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/optical_surface.dart';
import '../../../ui/theme/optical_theme.dart';
import '../../ledger/ledger_models.dart';
import '../../ledger/widgets/ledger_timeline_widgets.dart';
import '../../shared/date_range_state.dart';
import '../../shared/optical_state_widgets.dart';
import 'expense_grouped_cards.dart';
import 'expense_grouping_helpers.dart';
import 'overview_cards.dart';

export 'expense_grouping_helpers.dart';

/// 收支页多层嵌套流水区块（位于大额 Top 5 下方，支/收为 0 均隐藏，支持折叠与点击详情）。
class ExpenseGroupedTxSection extends StatefulWidget {
  const ExpenseGroupedTxSection({
    super.key,
    required this.txAsync,
    required this.unit,
    required this.baseCurrency,
    required this.accountNames,
    required this.categories,
    required this.privacyMode,
    required this.onRetry,
    required this.onTapTransaction,
    this.filterDate,
    this.range,
  });

  final AsyncValue<LedgerTransactionPage> txAsync;
  final ExpenseGroupingUnit unit;
  final String baseCurrency;
  final Map<String, String> accountNames;
  final List<CategoryNode> categories;
  final bool privacyMode;
  final VoidCallback onRetry;
  final ValueChanged<LedgerTransaction> onTapTransaction;
  final DateTime? filterDate;
  final DateRangeFilter? range;

  @override
  State<ExpenseGroupedTxSection> createState() =>
      _ExpenseGroupedTxSectionState();
}

class _ExpenseGroupedTxSectionState extends State<ExpenseGroupedTxSection> {
  final Set<String> _collapsedWeeks = <String>{};
  final Set<String> _expandedMonths = <String>{};
  String? _lastRangeKey;
  bool _monthDefaultSeeded = false;

  ExpenseHierarchyMode _resolveMode() {
    if (widget.filterDate != null) return ExpenseHierarchyMode.day;
    if (widget.range != null) return resolveExpenseHierarchyMode(widget.range!);
    return switch (widget.unit) {
      ExpenseGroupingUnit.day => ExpenseHierarchyMode.day,
      ExpenseGroupingUnit.week => ExpenseHierarchyMode.weekDay,
      _ => ExpenseHierarchyMode.monthWeekDay,
    };
  }

  @override
  void didUpdateWidget(ExpenseGroupedTxSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextKey = widget.range?.queryKey ?? widget.unit.name;
    if (_lastRangeKey != nextKey) {
      _lastRangeKey = nextKey;
      _collapsedWeeks.clear();
      _expandedMonths.clear();
      _monthDefaultSeeded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    final mode = _resolveMode();
    _lastRangeKey ??= widget.range?.queryKey ?? widget.unit.name;

    final sectionTitle = widget.filterDate != null
        ? '当日流水明细（${DateRangeFilter.formatMd(widget.filterDate!)}）'
        : switch (mode) {
            ExpenseHierarchyMode.day => '流水明细（按天）',
            ExpenseHierarchyMode.weekDay => '流水明细（周 · 日）',
            ExpenseHierarchyMode.monthWeekDay => '流水明细（月 · 周 · 日）',
          };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: OverviewSectionHeader(title: sectionTitle),
        ),
        widget.txAsync.when(
          loading: () => const OpticalSkeletonView(
            preset: OpticalSkeletonPreset.inlineCard,
            caption: '正在加载区间流水...',
          ),
          error: (err, _) => OpticalErrorStateCard(
            message: formatFriendlyError(err, fallback: '加载区间流水失败'),
            onRetry: widget.onRetry,
          ),
          data: (page) {
            final filtered = widget.filterDate == null
                ? page.items
                : page.items
                    .where(
                      (tx) =>
                          DateRangeFilter.dateOnly(tx.occurredAt.toLocal()) ==
                          DateRangeFilter.dateOnly(widget.filterDate!),
                    )
                    .toList(growable: false);
            if (filtered.isEmpty) {
              return OpticalEmptyStateCard(
                compact: true,
                icon: LucideIcons.receiptText,
                title: widget.filterDate != null ? '当日暂无流水记录' : '当前范围暂无流水记录',
              );
            }
            final clampStart = widget.range != null && !widget.range!.isAll
                ? widget.range!.start
                : null;
            final clampEnd = widget.range != null && !widget.range!.isAll
                ? widget.range!.end
                : null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (mode == ExpenseHierarchyMode.day)
                  ..._buildDayCards(filtered)
                else if (mode == ExpenseHierarchyMode.weekDay)
                  ..._buildWeekCards(
                    groupExpenseTransactionsByWeekClamped(
                      filtered,
                      rangeStart: clampStart,
                      rangeEnd: clampEnd,
                    ),
                  )
                else
                  ..._buildMonthCards(
                    groupExpenseTransactionsByMonthWeekDay(
                      filtered,
                      rangeStart: clampStart,
                      rangeEnd: clampEnd,
                    ),
                  ),
                if (widget.filterDate == null &&
                    page.total > page.items.length) ...[
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      '当前展示最新 ${page.items.length} / ${page.total} 笔，请缩小范围查看全部',
                      style: TextStyle(fontSize: 11, color: dimInk),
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

  List<Widget> _buildDayCards(List<LedgerTransaction> items) {
    final groups = groupExpenseTransactions(items, ExpenseGroupingUnit.day);
    return [
      for (var i = 0; i < groups.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        ExpenseCompactDayCard(
          group: groups[i],
          baseCurrency: widget.baseCurrency,
          accountNames: widget.accountNames,
          categories: widget.categories,
          privacyMode: widget.privacyMode,
          onTapTransaction: widget.onTapTransaction,
        ),
      ],
    ];
  }

  List<Widget> _buildWeekCards(List<LedgerWeekGroup> weeks) {
    if (weeks.isEmpty) {
      return const [
        OpticalEmptyStateCard(
          compact: true,
          icon: LucideIcons.receiptText,
          title: '当前范围暂无流水记录',
        ),
      ];
    }
    return [
      for (var i = 0; i < weeks.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        LedgerWeekGroupCard(
          week: weeks[i],
          collapsed: _collapsedWeeks.contains(weeks[i].weekKey),
          privacyMode: widget.privacyMode,
          baseCurrency: widget.baseCurrency,
          accountNames: widget.accountNames,
          categories: widget.categories,
          onToggleCollapse: () => setState(() {
            final key = weeks[i].weekKey;
            if (!_collapsedWeeks.add(key)) _collapsedWeeks.remove(key);
          }),
          onTapTransaction: widget.onTapTransaction,
        ),
      ],
    ];
  }

  List<Widget> _buildMonthCards(List<ExpenseMonthGroup> months) {
    if (months.isEmpty) {
      return const [
        OpticalEmptyStateCard(
          compact: true,
          icon: LucideIcons.receiptText,
          title: '当前范围暂无流水记录',
        ),
      ];
    }
    // 年/全部等长周期默认仅展开最新 1 个月，其余月份折叠避免首屏过长。
    if (!_monthDefaultSeeded) {
      _expandedMonths.add(months.first.monthKey);
      _monthDefaultSeeded = true;
    }
    return [
      for (var i = 0; i < months.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        ExpenseMonthAccordionCard(
          month: months[i],
          expanded: _expandedMonths.contains(months[i].monthKey),
          baseCurrency: widget.baseCurrency,
          privacyMode: widget.privacyMode,
          onToggle: () => setState(() {
            final key = months[i].monthKey;
            if (!_expandedMonths.add(key)) _expandedMonths.remove(key);
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _buildWeekCards(months[i].weeks),
            ),
          ),
        ),
      ],
    ];
  }
}

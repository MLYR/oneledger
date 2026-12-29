// 收支统计页流水自动分块与单日分类聚合纯 Decimal 辅助函数。
import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money_utils.dart';
import '../../ledger/ledger_models.dart';
import '../../shared/date_range_state.dart';
import '../overview_models.dart';

/// 收支流水自动分块粒度（严格跟随顶部时间范围）。
enum ExpenseGroupingUnit { day, week, month, year }

/// 根据顶部时间范围自动匹配流水明细的分块粒度。
ExpenseGroupingUnit resolveExpenseGroupingUnit(DateRangeFilter range) {
  switch (range.preset) {
    case DateRangePreset.week:
    case DateRangePreset.today:
    case DateRangePreset.yesterday:
      return ExpenseGroupingUnit.day;
    case DateRangePreset.thisMonth:
    case DateRangePreset.lastMonth:
      return ExpenseGroupingUnit.week;
    case DateRangePreset.year:
      return ExpenseGroupingUnit.month;
    case DateRangePreset.all:
      return ExpenseGroupingUnit.year;
    case DateRangePreset.custom:
      final span = range.end.difference(range.start).inDays + 1;
      if (span <= 14) return ExpenseGroupingUnit.day;
      if (span <= 62) return ExpenseGroupingUnit.week;
      if (span <= 400) return ExpenseGroupingUnit.month;
      return ExpenseGroupingUnit.year;
  }
}

/// 分块粒度中文标签。
String expenseGroupingUnitLabel(ExpenseGroupingUnit unit) => switch (unit) {
      ExpenseGroupingUnit.day => '按天',
      ExpenseGroupingUnit.week => '按周',
      ExpenseGroupingUnit.month => '按月',
      ExpenseGroupingUnit.year => '按年',
    };

/// 单个时间分块及其纯 Decimal 收支小计。
@immutable
class ExpenseTxGroup {
  const ExpenseTxGroup({
    required this.key,
    required this.label,
    required this.items,
    required this.expenseTotal,
    required this.incomeTotal,
  });

  final String key;
  final String label;
  final List<LedgerTransaction> items;
  final Decimal expenseTotal;
  final Decimal incomeTotal;

  int get count => items.length;
}

/// 按指定粒度倒序分块流水并汇总各块收支（零 double）。
List<ExpenseTxGroup> groupExpenseTransactions(
  List<LedgerTransaction> items,
  ExpenseGroupingUnit unit,
) {
  if (items.isEmpty) return const <ExpenseTxGroup>[];
  final sorted = List<LedgerTransaction>.from(items)
    ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

  final buckets = <String, (String label, List<LedgerTransaction> txs)>{};
  for (final tx in sorted) {
    final day = DateRangeFilter.dateOnly(tx.occurredAt.toLocal());
    late final String key;
    late final String label;
    switch (unit) {
      case ExpenseGroupingUnit.day:
        key = DateRangeFilter.formatYmd(day);
        label = '${DateRangeFilter.formatMd(day)} ${DateRangeFilter.weekdayZh(day)}';
      case ExpenseGroupingUnit.week:
        final mon = DateRangeFilter.weekStartMonday(day);
        final sun = DateRangeFilter.weekEndSunday(day);
        key = DateRangeFilter.formatYmd(mon);
        label = '${DateRangeFilter.formatMd(mon)} ~ ${DateRangeFilter.formatMd(sun)}';
      case ExpenseGroupingUnit.month:
        key = '${day.year}-${day.month.toString().padLeft(2, '0')}';
        label = '${day.year}年${day.month}月';
      case ExpenseGroupingUnit.year:
        key = '${day.year}';
        label = '${day.year}年';
    }
    buckets.putIfAbsent(key, () => (label, <LedgerTransaction>[])).$2.add(tx);
  }

  return buckets.entries.map((entry) {
    var exp = Decimal.zero;
    var inc = Decimal.zero;
    for (final tx in entry.value.$2) {
      if (tx.txType == 'expense') {
        exp += tx.amount.abs();
      } else if (tx.txType == 'income') {
        inc += tx.amount.abs();
      }
    }
    return ExpenseTxGroup(
      key: entry.key,
      label: entry.value.$1,
      items: entry.value.$2,
      expenseTotal: exp,
      incomeTotal: inc,
    );
  }).toList(growable: false);
}

/// 收支流水展示层级：单日直出 / 周→日→明细 / 月→周→日→明细。
enum ExpenseHierarchyMode { day, weekDay, monthWeekDay }

/// 根据顶部时间范围解析收支明细层级模式。
ExpenseHierarchyMode resolveExpenseHierarchyMode(DateRangeFilter range) {
  switch (range.preset) {
    case DateRangePreset.today:
    case DateRangePreset.yesterday:
      return ExpenseHierarchyMode.day;
    case DateRangePreset.week:
    case DateRangePreset.thisMonth:
    case DateRangePreset.lastMonth:
      return ExpenseHierarchyMode.weekDay;
    case DateRangePreset.year:
    case DateRangePreset.all:
      return ExpenseHierarchyMode.monthWeekDay;
    case DateRangePreset.custom:
      final span = range.end.difference(range.start).inDays + 1;
      if (span <= 1) return ExpenseHierarchyMode.day;
      if (span <= 62) return ExpenseHierarchyMode.weekDay;
      return ExpenseHierarchyMode.monthWeekDay;
  }
}

/// 按自然月聚合块（年/全部/跨多月范围内包裹可折叠周块）。
@immutable
class ExpenseMonthGroup {
  const ExpenseMonthGroup({
    required this.monthKey,
    required this.label,
    required this.expenseTotal,
    required this.incomeTotal,
    required this.count,
    required this.weeks,
  });

  final String monthKey;
  final String label;
  final Decimal expenseTotal;
  final Decimal incomeTotal;
  final int count;
  final List<LedgerWeekGroup> weeks;
}

/// 按 [rangeStart, rangeEnd] 严格过滤并构建自然周→自然日分组；
/// 跨月首尾周标题自动钳制到区间边界内，仅汇总区间内流水（纯 Decimal）。
List<LedgerWeekGroup> groupExpenseTransactionsByWeekClamped(
  List<LedgerTransaction> items, {
  DateTime? rangeStart,
  DateTime? rangeEnd,
  DateTime? today,
}) {
  final startD = rangeStart != null ? DateRangeFilter.dateOnly(rangeStart) : null;
  final endD = rangeEnd != null ? DateRangeFilter.dateOnly(rangeEnd) : null;
  final scoped = items.where((tx) {
    final d = DateRangeFilter.dateOnly(tx.occurredAt.toLocal());
    if (startD != null && d.isBefore(startD)) return false;
    if (endD != null && d.isAfter(endD)) return false;
    return true;
  }).toList(growable: false);
  if (scoped.isEmpty) return const <LedgerWeekGroup>[];

  final rawWeeks = groupTransactionsByWeekAndDay(scoped, today: today);
  if (startD == null && endD == null) return rawWeeks;

  return rawWeeks.map((w) {
    final clampedStart =
        startD != null && w.weekStart.isBefore(startD) ? startD : w.weekStart;
    final clampedEnd =
        endD != null && w.weekEnd.isAfter(endD) ? endD : w.weekEnd;
    if (clampedStart == w.weekStart && clampedEnd == w.weekEnd) return w;
    final isThisWeek = w.label.startsWith('本周 · ');
    final rangeStr =
        '${clampedStart.month}月${clampedStart.day}日 - ${clampedEnd.month}月${clampedEnd.day}日';
    return LedgerWeekGroup(
      weekKey: w.weekKey,
      weekStart: clampedStart,
      weekEnd: clampedEnd,
      label: isThisWeek ? '本周 · $rangeStr' : rangeStr,
      expenseTotal: w.expenseTotal,
      incomeTotal: w.incomeTotal,
      count: w.count,
      days: w.days,
    );
  }).toList(growable: false);
}

/// 按自然月（倒序）→ 自然周（钳制在当月边界内）→ 自然日分组并汇总（纯 Decimal）。
List<ExpenseMonthGroup> groupExpenseTransactionsByMonthWeekDay(
  List<LedgerTransaction> items, {
  DateTime? rangeStart,
  DateTime? rangeEnd,
  DateTime? today,
}) {
  final startD = rangeStart != null ? DateRangeFilter.dateOnly(rangeStart) : null;
  final endD = rangeEnd != null ? DateRangeFilter.dateOnly(rangeEnd) : null;
  final byMonth = <String, (int, int, List<LedgerTransaction>)>{};
  for (final tx in items) {
    final d = DateRangeFilter.dateOnly(tx.occurredAt.toLocal());
    if (startD != null && d.isBefore(startD)) continue;
    if (endD != null && d.isAfter(endD)) continue;
    final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
    byMonth
        .putIfAbsent(key, () => (d.year, d.month, <LedgerTransaction>[]))
        .$3
        .add(tx);
  }
  if (byMonth.isEmpty) return const <ExpenseMonthGroup>[];

  final keys = byMonth.keys.toList()..sort((a, b) => b.compareTo(a));
  return keys.map((key) {
    final (year, month, monthTxs) = byMonth[key]!;
    final monthFirst = DateTime(year, month, 1);
    final monthLast = DateTime(year, month + 1, 0);
    final effStart =
        startD != null && monthFirst.isBefore(startD) ? startD : monthFirst;
    final effEnd = endD != null && monthLast.isAfter(endD) ? endD : monthLast;
    final weeks = groupExpenseTransactionsByWeekClamped(
      monthTxs,
      rangeStart: effStart,
      rangeEnd: effEnd,
      today: today,
    );
    var exp = Decimal.zero;
    var inc = Decimal.zero;
    var cnt = 0;
    for (final w in weeks) {
      exp += w.expenseTotal;
      inc += w.incomeTotal;
      cnt += w.count;
    }
    return ExpenseMonthGroup(
      monthKey: key,
      label: '$year年$month月',
      expenseTotal: exp,
      incomeTotal: inc,
      count: cnt,
      weeks: weeks,
    );
  }).toList(growable: false);
}

/// 聚合单日支出流水为一级→二级分类结构，驱动选中单日时环形图下钻（纯 Decimal）。
List<CategoryExpenseItem> aggregateDayExpenseCategories(
  List<LedgerTransaction> dayTxs,
  List<CategoryNode> categories,
) {
  final expenseRoots = categories.where((c) => c.flowType == 'expense').toList();
  final nodeById = <String, CategoryNode>{};
  final parentByChildId = <String, CategoryNode>{};
  for (final root in expenseRoots) {
    nodeById[root.id] = root;
    for (final ch in root.children) {
      nodeById[ch.id] = ch;
      parentByChildId[ch.id] = root;
    }
  }

  var grandTotal = Decimal.zero;
  final rootTotals = <String, (CategoryNode?, Decimal, int, Map<String, (CategoryNode?, Decimal, int)>)>{};

  for (final tx in dayTxs) {
    if (tx.txType != 'expense') continue;
    final amt = tx.amount.abs();
    grandTotal += amt;
    final cid = tx.categoryId;
    final childNode = (cid != null && parentByChildId.containsKey(cid))
        ? nodeById[cid]
        : null;
    final rootNode = childNode != null
        ? parentByChildId[cid!]
        : (cid != null ? nodeById[cid] : null);
    final rootKey = rootNode?.id ?? '__uncategorized__';
    final entry = rootTotals.putIfAbsent(
      rootKey,
      () => (rootNode, Decimal.zero, 0, {}),
    );
    final subs = entry.$4;
    if (childNode != null) {
      final subEntry = subs.putIfAbsent(
        childNode.id,
        () => (childNode, Decimal.zero, 0),
      );
      subs[childNode.id] = (childNode, subEntry.$2 + amt, subEntry.$3 + 1);
    }
    rootTotals[rootKey] = (rootNode, entry.$2 + amt, entry.$3 + 1, subs);
  }

  return (rootTotals.values.map((entry) {
    final rootNode = entry.$1;
    final rootAmt = entry.$2;
    final children = entry.$4.values.map((sub) {
      return SubCategoryExpenseItem(
        categoryId: sub.$1?.id,
        categoryName: sub.$1?.name ?? '未分类',
        amount: sub.$2,
        ratio: MoneyUtils.percentOf(sub.$2, rootAmt, scale: 2),
        txCount: sub.$3,
      );
    }).toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    return CategoryExpenseItem(
      categoryId: rootNode?.id,
      categoryName: rootNode?.name ?? '未分类',
      icon: rootNode?.icon,
      amount: rootAmt,
      ratio: MoneyUtils.percentOf(rootAmt, grandTotal, scale: 2),
      txCount: entry.$3,
      children: children,
    );
  }).toList()
    ..sort((a, b) => b.amount.compareTo(a.amount)));
}

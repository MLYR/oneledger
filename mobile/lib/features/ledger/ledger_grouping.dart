part of 'ledger_models.dart';

/// 按天聚合块。
@immutable
class LedgerDayGroup {
  const LedgerDayGroup({
    required this.date,
    required this.ymd,
    required this.titleLabel,
    required this.expenseTotal,
    required this.incomeTotal,
    required this.count,
    required this.items,
  });

  final DateTime date;
  final String ymd;
  final String titleLabel;
  final Decimal expenseTotal;
  final Decimal incomeTotal;
  final int count;
  final List<LedgerTransaction> items;
}

/// 按自然周（周一~周日）聚合块。
@immutable
class LedgerWeekGroup {
  const LedgerWeekGroup({
    required this.weekKey,
    required this.weekStart,
    required this.weekEnd,
    required this.label,
    required this.expenseTotal,
    required this.incomeTotal,
    required this.count,
    required this.days,
  });

  final String weekKey;
  final DateTime weekStart;
  final DateTime weekEnd;
  final String label;
  final Decimal expenseTotal;
  final Decimal incomeTotal;
  final int count;
  final List<LedgerDayGroup> days;
}

/// 记账写入结果（区分在线直写与断网进入 Outbox 待发队列）。
@immutable
class LedgerWriteResult {
  const LedgerWriteResult({
    this.transaction,
    this.queuedOffline = false,
    this.message,
  });

  final LedgerTransaction? transaction;
  final bool queuedOffline;
  final String? message;
}

/// 将交易流水严格按自然周（周一~周日）→ 自然日分组，并纯 [Decimal] 汇总收支与笔数。
///
/// 统计口径与后端 `listTransactions` 一致：`source == 'investment_link'` 与转账
/// 仍展示在明细列表内，但不计入日常收支汇总额。
List<LedgerWeekGroup> groupTransactionsByWeekAndDay(
  List<LedgerTransaction> items, {
  DateTime? today,
}) {
  if (items.isEmpty) return const <LedgerWeekGroup>[];

  final refToday = DateRangeFilter.dateOnly(today ?? DateTime.now());
  final refYesterday = DateTime(refToday.year, refToday.month, refToday.day - 1);
  final thisWeekStart = DateRangeFilter.weekStartMonday(refToday);

  final byWeek = <String, Map<String, List<LedgerTransaction>>>{};
  final weekStarts = <String, DateTime>{};
  final dayDates = <String, DateTime>{};

  // 按本地时区的自然周一作为周键，避免 UTC 偏移导致周一凌晨跨周归类错误。
  for (final tx in items) {
    final localDate = DateRangeFilter.dateOnly(tx.occurredAt.toLocal());
    final wStart = DateRangeFilter.weekStartMonday(localDate);
    final wKey = DateRangeFilter.formatYmd(wStart);
    final dKey = DateRangeFilter.formatYmd(localDate);
    weekStarts[wKey] = wStart;
    dayDates[dKey] = localDate;
    byWeek
        .putIfAbsent(wKey, () => <String, List<LedgerTransaction>>{})
        .putIfAbsent(dKey, () => <LedgerTransaction>[])
        .add(tx);
  }

  final sortedWeekKeys = byWeek.keys.toList()..sort((a, b) => b.compareTo(a));
  final weeks = <LedgerWeekGroup>[];

  for (final wKey in sortedWeekKeys) {
    final wStart = weekStarts[wKey]!;
    final wEnd = DateRangeFilter.weekEndSunday(wStart);
    final dayMap = byWeek[wKey]!;
    final sortedDayKeys = dayMap.keys.toList()..sort((a, b) => b.compareTo(a));

    var weekExpense = Decimal.zero;
    var weekIncome = Decimal.zero;
    var weekCount = 0;
    final dayGroups = <LedgerDayGroup>[];

    for (final dKey in sortedDayKeys) {
      final date = dayDates[dKey]!;
      final dayItems = List<LedgerTransaction>.from(dayMap[dKey]!)
        ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

      var dayExpense = Decimal.zero;
      var dayIncome = Decimal.zero;
      for (final tx in dayItems) {
        if (tx.source == 'investment_link') continue;
        if (tx.txType == 'expense') {
          dayExpense += tx.amount;
        } else if (tx.txType == 'income') {
          dayIncome += tx.amount;
        }
      }

      weekExpense += dayExpense;
      weekIncome += dayIncome;
      weekCount += dayItems.length;

      dayGroups.add(
        LedgerDayGroup(
          date: date,
          ymd: dKey,
          titleLabel: _formatDayTitle(date, refToday, refYesterday),
          expenseTotal: dayExpense,
          incomeTotal: dayIncome,
          count: dayItems.length,
          items: dayItems,
        ),
      );
    }

    final rangeStr =
        '${wStart.month}月${wStart.day}日 - ${wEnd.month}月${wEnd.day}日';
    final label = wStart == thisWeekStart ? '本周 · $rangeStr' : rangeStr;

    weeks.add(
      LedgerWeekGroup(
        weekKey: wKey,
        weekStart: wStart,
        weekEnd: wEnd,
        label: label,
        expenseTotal: weekExpense,
        incomeTotal: weekIncome,
        count: weekCount,
        days: dayGroups,
      ),
    );
  }

  return weeks;
}

String _formatDayTitle(DateTime date, DateTime today, DateTime yesterday) {
  final weekday = DateRangeFilter.weekdayZh(date);
  if (date == today) return '今天 · ${date.month}月${date.day}日 $weekday';
  if (date == yesterday) return '昨天 · ${date.month}月${date.day}日 $weekday';
  return '${date.month}月${date.day}日 $weekday';
}

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oneledger_mobile/features/ledger/ledger_models.dart';
import 'package:oneledger_mobile/features/shared/cross_month_calendar.dart';
import 'package:oneledger_mobile/features/shared/date_range_state.dart';
import 'package:oneledger_mobile/features/shell/quick_entry_keypad.dart';

LedgerTransaction _tx({
  required String id,
  required String type,
  required String amount,
  required DateTime occurredAt,
  String source = 'manual',
}) {
  return LedgerTransaction(
    id: id,
    txType: type,
    accountId: 'acc_1',
    amount: Decimal.parse(amount),
    currency: 'CNY',
    occurredAt: occurredAt,
    source: source,
    createdAt: occurredAt,
  );
}

void main() {
  group('DateRangeFilter', () {
    final today = DateTime(2026, 12, 26);

    test('computes current month, last month, 7d, 30d, and custom swap', () {
      final thisMonth = DateRangeFilter.forCurrentMonth(today);
      expect(thisMonth.startYmd, '2026-12-01');
      expect(thisMonth.endYmd, '2026-12-26');
      expect(thisMonth.rangeLabel, '12-01~12-26');
      expect(thisMonth.daysInRange().length, 26);

      final lastMonth = thisMonth.withPreset(DateRangePreset.lastMonth, now: today);
      expect(lastMonth.startYmd, '2026-11-01');
      expect(lastMonth.endYmd, '2026-11-30');
      expect(lastMonth.calendarYear, 2026);
      expect(lastMonth.calendarMonth, 11);

      final d7 = thisMonth.withPreset(DateRangePreset.last7Days, now: today);
      expect(d7.startYmd, '2026-12-20');
      expect(d7.endYmd, '2026-12-26');
      expect(d7.daysInRange().length, 7);

      final d30 = thisMonth.withPreset(DateRangePreset.last30Days, now: today);
      expect(d30.startYmd, '2026-11-27');
      expect(d30.endYmd, '2026-12-26');
      expect(d30.daysInRange().length, 30);

      final custom = thisMonth.withCustom(DateTime(2026, 12, 20), DateTime(2026, 12, 5));
      expect(custom.preset, DateRangePreset.custom);
      expect(custom.startYmd, '2026-12-05');
      expect(custom.endYmd, '2026-12-20');
    });

    test('shifts months cleanly and formats Monday-Sunday helpers', () {
      final dec = DateRangeFilter.forCurrentMonth(today);
      final nov = dec.shiftMonth(-1, today: today);
      expect(nov.preset, DateRangePreset.lastMonth);
      expect(nov.endYmd, '2026-11-30');

      final oct = nov.shiftMonth(-1, today: today);
      expect(oct.preset, DateRangePreset.custom);
      expect(oct.startYmd, '2026-10-01');
      expect(oct.endYmd, '2026-10-31');

      expect(DateRangeFilter.formatYmd(DateRangeFilter.weekStartMonday(DateTime(2026, 12, 27))), '2026-12-21');
      expect(DateRangeFilter.formatYmd(DateRangeFilter.weekEndSunday(DateTime(2026, 12, 26))), '2026-12-27');
      expect(DateRangeFilter.weekdayZh(DateTime(2026, 12, 26)), '周六');
      expect(DateRangeFilter.weekdayZh(DateTime(2026, 12, 27)), '周日');
    });
  });

  group('CrossMonthCalendar.buildGridDates', () {
    test('pads 2026-11 from 2026-10-26 and 2026-12 from 2026-11-30', () {
      final novGrid = CrossMonthCalendar.buildGridDates(2026, 11);
      expect(novGrid.length, 42);
      expect(DateRangeFilter.formatYmd(novGrid.first), '2026-10-26');
      expect(DateRangeFilter.formatYmd(novGrid.last), '2026-12-06');

      final decGrid = CrossMonthCalendar.buildGridDates(2026, 12);
      expect(decGrid.length, 35);
      expect(DateRangeFilter.formatYmd(decGrid.first), '2026-11-30');
      expect(DateRangeFilter.formatYmd(decGrid.last), '2027-01-03');
    });
  });

  group('groupTransactionsByWeekAndDay', () {
    test('groups Monday-Sunday weeks with pure Decimal totals and skips investment_link/transfer', () {
      final items = [
        _tx(id: '1', type: 'expense', amount: '12.30', occurredAt: DateTime(2026, 12, 26, 12)),
        _tx(id: '2', type: 'expense', amount: '0.70', occurredAt: DateTime(2026, 12, 26, 9)),
        _tx(id: '3', type: 'income', amount: '100.05', occurredAt: DateTime(2026, 12, 25, 18)),
        _tx(id: '4', type: 'expense', amount: '999.00', occurredAt: DateTime(2026, 12, 25, 15), source: 'investment_link'),
        _tx(id: '5', type: 'transfer', amount: '500.00', occurredAt: DateTime(2026, 12, 25, 10)),
        _tx(id: '6', type: 'expense', amount: '40.00', occurredAt: DateTime(2026, 12, 20, 20)),
      ];
      final weeks = groupTransactionsByWeekAndDay(items, today: DateTime(2026, 12, 26));
      expect(weeks.length, 2);

      final thisWeek = weeks.first;
      expect(thisWeek.weekKey, '2026-12-21');
      expect(thisWeek.count, 5);
      expect(thisWeek.expenseTotal, Decimal.parse('13.00'));
      expect(thisWeek.incomeTotal, Decimal.parse('100.05'));
      expect(thisWeek.days.length, 2);
      expect(thisWeek.days.first.ymd, '2026-12-26');
      expect(thisWeek.days.first.expenseTotal, Decimal.parse('13.00'));

      final prevWeek = weeks.last;
      expect(prevWeek.weekKey, '2026-12-14');
      expect(prevWeek.expenseTotal, Decimal.parse('40.00'));
    });
  });

  group('QuickEntryKeypad.evaluateAmountExpression', () {
    test('evaluates Decimal additions and subtractions accurately', () {
      expect(QuickEntryKeypad.evaluateAmountExpression('0.1+0.2'), Decimal.parse('0.3'));
      expect(QuickEntryKeypad.evaluateAmountExpression('100−38.5+2.25'), Decimal.parse('63.75'));
      expect(QuickEntryKeypad.evaluateAmountExpression('50+'), Decimal.parse('50'));
      expect(QuickEntryKeypad.evaluateAmountExpression(''), Decimal.zero);
    });
  });
}

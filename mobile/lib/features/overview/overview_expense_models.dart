import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money/money_utils.dart';

Decimal? _parseNullableDecimal(Object? value) {
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;
  return MoneyUtils.tryParse(raw);
}

DateTime? _parseDate(Object? value) {
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

/// 近期流水项（对齐后端 `RecentTxItem`）。
@immutable
class RecentTxItem {
  const RecentTxItem({
    required this.id,
    required this.txType,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.accountName,
    this.categoryName,
    this.categoryIcon,
    required this.amount,
    required this.currency,
    required this.amountBase,
    required this.occurredAt,
    this.note,
    this.source = 'manual',
  });

  final String id;
  final String txType;
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final String accountName;
  final String? categoryName;
  final String? categoryIcon;
  final Decimal amount;
  final String currency;
  final Decimal amountBase;
  final DateTime occurredAt;
  final String? note;
  final String source;

  factory RecentTxItem.fromJson(Map<String, dynamic> json) {
    return RecentTxItem(
      id: json['id']?.toString() ?? '',
      txType: json['tx_type']?.toString() ?? 'expense',
      accountId: json['account_id']?.toString(),
      toAccountId: json['to_account_id']?.toString(),
      categoryId: json['category_id']?.toString(),
      accountName: json['account_name']?.toString() ?? '账户',
      categoryName: json['category_name']?.toString(),
      categoryIcon: json['category_icon']?.toString(),
      amount: MoneyUtils.parse(json['amount']),
      currency: json['currency']?.toString() ?? 'CNY',
      amountBase: MoneyUtils.parse(json['amount_base']),
      occurredAt: _parseDate(json['occurred_at']) ?? DateTime.now(),
      note: json['note']?.toString(),
      source: json['source']?.toString() ?? 'manual',
    );
  }
}

/// 二级分类支出（对齐后端 `SubCategoryExpenseItem`）。
@immutable
class SubCategoryExpenseItem {
  const SubCategoryExpenseItem({
    this.categoryId,
    required this.categoryName,
    required this.amount,
    required this.ratio,
    required this.txCount,
  });

  final String? categoryId;
  final String categoryName;
  final Decimal amount;
  final Decimal ratio;
  final int txCount;

  factory SubCategoryExpenseItem.fromJson(Map<String, dynamic> json) {
    return SubCategoryExpenseItem(
      categoryId: json['category_id']?.toString(),
      categoryName: json['category_name']?.toString() ?? '未分类',
      amount: MoneyUtils.parse(json['amount']),
      ratio: MoneyUtils.parse(json['ratio']),
      txCount: (json['tx_count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 一级分类支出（对齐后端 `CategoryExpenseItem`）。
@immutable
class CategoryExpenseItem {
  const CategoryExpenseItem({
    this.categoryId,
    required this.categoryName,
    this.icon,
    required this.amount,
    required this.ratio,
    required this.txCount,
    this.children = const <SubCategoryExpenseItem>[],
  });

  final String? categoryId;
  final String categoryName;
  final String? icon;
  final Decimal amount;
  final Decimal ratio;
  final int txCount;
  final List<SubCategoryExpenseItem> children;

  factory CategoryExpenseItem.fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'] as List<dynamic>? ?? const <dynamic>[];
    return CategoryExpenseItem(
      categoryId: json['category_id']?.toString(),
      categoryName: json['category_name']?.toString() ?? '未分类',
      icon: json['icon']?.toString(),
      amount: MoneyUtils.parse(json['amount']),
      ratio: MoneyUtils.parse(json['ratio']),
      txCount: (json['tx_count'] as num?)?.toInt() ?? 0,
      children: rawChildren
          .whereType<Map<String, dynamic>>()
          .map(SubCategoryExpenseItem.fromJson)
          .toList(growable: false),
    );
  }
}

/// 账户支出分布（对齐后端 `AccountExpenseItem`）。
@immutable
class AccountExpenseItem {
  const AccountExpenseItem({
    required this.accountId,
    required this.accountName,
    required this.accountType,
    required this.amount,
    required this.ratio,
    required this.txCount,
  });

  final String accountId;
  final String accountName;
  final String accountType;
  final Decimal amount;
  final Decimal ratio;
  final int txCount;

  factory AccountExpenseItem.fromJson(Map<String, dynamic> json) {
    return AccountExpenseItem(
      accountId: json['account_id']?.toString() ?? '',
      accountName: json['account_name']?.toString() ?? '账户',
      accountType: json['account_type']?.toString() ?? 'cash',
      amount: MoneyUtils.parse(json['amount']),
      ratio: MoneyUtils.parse(json['ratio']),
      txCount: (json['tx_count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 单日收支点位（对齐后端 `DailyExpensePoint`）。
@immutable
class DailyExpensePoint {
  const DailyExpensePoint({
    required this.date,
    required this.amount,
    required this.incomeAmount,
    required this.netAmount,
    required this.txCount,
  });

  final DateTime date;
  final Decimal amount;
  final Decimal incomeAmount;
  final Decimal netAmount;
  final int txCount;

  factory DailyExpensePoint.fromJson(Map<String, dynamic> json) {
    return DailyExpensePoint(
      date: _parseDate(json['date']) ?? DateTime.now(),
      amount: MoneyUtils.parse(json['amount']),
      incomeAmount: MoneyUtils.parse(json['income_amount']),
      netAmount: MoneyUtils.parse(json['net_amount']),
      txCount: (json['tx_count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 收支统计响应（对齐后端 `DashboardExpensesResponse`）。
@immutable
class DashboardExpensesData {
  const DashboardExpensesData({
    required this.month,
    this.startDate,
    this.endDate,
    this.spanDays = 0,
    required this.baseCurrency,
    required this.totalExpense,
    required this.totalIncome,
    required this.netCashflow,
    this.savingRatePct,
    required this.avgDailyExpense,
    this.maxExpenseDate,
    required this.maxExpenseAmount,
    this.txCount = 0,
    this.expenseChangePct,
    this.incomeChangePct,
    this.byCategory = const <CategoryExpenseItem>[],
    this.byAccount = const <AccountExpenseItem>[],
    this.dailySeries = const <DailyExpensePoint>[],
    this.topExpenses = const <RecentTxItem>[],
    this.remainingDaysInMonth = 0,
  });

  final String month;
  final DateTime? startDate;
  final DateTime? endDate;
  final int spanDays;
  final String baseCurrency;
  final Decimal totalExpense;
  final Decimal totalIncome;
  final Decimal netCashflow;
  final Decimal? savingRatePct;
  final Decimal avgDailyExpense;
  final DateTime? maxExpenseDate;
  final Decimal maxExpenseAmount;
  final int txCount;
  final Decimal? expenseChangePct;
  final Decimal? incomeChangePct;
  final List<CategoryExpenseItem> byCategory;
  final List<AccountExpenseItem> byAccount;
  final List<DailyExpensePoint> dailySeries;
  final List<RecentTxItem> topExpenses;
  final int remainingDaysInMonth;

  factory DashboardExpensesData.fromJson(Map<String, dynamic> json) {
    final cats = json['by_category'] as List<dynamic>? ?? const <dynamic>[];
    final accs = json['by_account'] as List<dynamic>? ?? const <dynamic>[];
    final daily = json['daily_series'] as List<dynamic>? ?? const <dynamic>[];
    final tops = json['top_expenses'] as List<dynamic>? ?? const <dynamic>[];
    return DashboardExpensesData(
      month: json['month']?.toString() ?? '',
      startDate: _parseDate(json['start_date']),
      endDate: _parseDate(json['end_date']),
      spanDays: (json['span_days'] as num?)?.toInt() ?? 0,
      baseCurrency: json['base_currency']?.toString() ?? 'CNY',
      totalExpense: MoneyUtils.parse(json['total_expense']),
      totalIncome: MoneyUtils.parse(json['total_income']),
      netCashflow: MoneyUtils.parse(json['net_cashflow']),
      savingRatePct: _parseNullableDecimal(json['saving_rate_pct']),
      avgDailyExpense: MoneyUtils.parse(json['avg_daily_expense']),
      maxExpenseDate: _parseDate(json['max_expense_date']),
      maxExpenseAmount: MoneyUtils.parse(json['max_expense_amount']),
      txCount: (json['tx_count'] as num?)?.toInt() ?? 0,
      expenseChangePct: _parseNullableDecimal(json['expense_change_pct']),
      incomeChangePct: _parseNullableDecimal(json['income_change_pct']),
      byCategory: cats
          .whereType<Map<String, dynamic>>()
          .map(CategoryExpenseItem.fromJson)
          .toList(growable: false),
      byAccount: accs
          .whereType<Map<String, dynamic>>()
          .map(AccountExpenseItem.fromJson)
          .toList(growable: false),
      dailySeries: daily
          .whereType<Map<String, dynamic>>()
          .map(DailyExpensePoint.fromJson)
          .toList(growable: false),
      topExpenses: tops
          .whereType<Map<String, dynamic>>()
          .map(RecentTxItem.fromJson)
          .toList(growable: false),
      remainingDaysInMonth:
          (json['remaining_days_in_month'] as num?)?.toInt() ?? 0,
    );
  }
}

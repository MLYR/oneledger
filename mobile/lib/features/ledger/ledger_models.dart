import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/money/money_utils.dart';
import '../shared/date_range_state.dart';

part 'ledger_csv_models.dart';
part 'ledger_grouping.dart';

/// 账户精简选项模型（对齐后端 `AccountOut`）。
@immutable
class AccountOption {
  const AccountOption({
    required this.id,
    required this.name,
    required this.accountType,
    required this.currency,
    required this.initialBalance,
    required this.currentBalance,
    this.creditLimit,
    this.isArchived = false,
    this.sortOrder = 0,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String accountType;
  final String currency;
  final Decimal initialBalance;
  final Decimal currentBalance;
  final Decimal? creditLimit;
  final bool isArchived;
  final int sortOrder;
  final DateTime createdAt;

  bool get isLiability => accountType == 'credit_card';

  String get typeLabel => switch (accountType) {
        'cash' => '现金',
        'bank' => '银行卡',
        'alipay' => '支付宝',
        'wechat' => '微信',
        'credit_card' => '信用卡',
        'brokerage_cash' => '券商资金',
        'exchange_cash' => '交易所',
        _ => accountType,
      };

  factory AccountOption.fromJson(Map<String, dynamic> json) => AccountOption(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        accountType: json['account_type']?.toString() ?? 'bank',
        currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
        initialBalance: MoneyUtils.parse(json['initial_balance']),
        currentBalance: MoneyUtils.parse(json['current_balance']),
        creditLimit: json['credit_limit'] != null
            ? MoneyUtils.parse(json['credit_limit'])
            : null,
        isArchived: json['is_archived'] == true,
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
        createdAt: _parseLocalDateTime(json['created_at']),
      );
}

/// 分类树节点模型（对齐后端 `CategoryTreeOut` / `CategoryOut`）。
@immutable
class CategoryNode {
  const CategoryNode({
    required this.id,
    this.parentId,
    required this.name,
    required this.flowType,
    this.icon,
    this.sortOrder = 0,
    this.txCount = 0,
    this.children = const <CategoryNode>[],
  });

  final String id;
  final String? parentId;
  final String name;
  final String flowType;
  final String? icon;
  final int sortOrder;
  final int txCount;
  final List<CategoryNode> children;

  factory CategoryNode.fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'];
    return CategoryNode(
      id: json['id']?.toString() ?? '',
      parentId: json['parent_id']?.toString(),
      name: json['name']?.toString() ?? '',
      flowType: json['flow_type']?.toString() ?? 'expense',
      icon: json['icon']?.toString(),
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      txCount: (json['tx_count'] as num?)?.toInt() ?? 0,
      children: rawChildren is List
          ? rawChildren
              .whereType<Map<String, dynamic>>()
              .map(CategoryNode.fromJson)
              .toList(growable: false)
          : const <CategoryNode>[],
    );
  }

  /// 在分类树中查找指定 ID 的展示名称（二级分类返回 `父 / 子`）。
  static String? findDisplayName(List<CategoryNode> roots, String? categoryId) {
    if (categoryId == null || categoryId.isEmpty) return null;
    for (final root in roots) {
      if (root.id == categoryId) return root.name;
      for (final child in root.children) {
        if (child.id == categoryId) return '${root.name} / ${child.name}';
      }
    }
    return null;
  }

  /// 在分类树中定位指定 ID 所属的一级父节点。
  static CategoryNode? findRootParent(
    List<CategoryNode> roots,
    String? categoryId,
  ) {
    if (categoryId == null || categoryId.isEmpty) return null;
    for (final root in roots) {
      if (root.id == categoryId) return root;
      for (final child in root.children) {
        if (child.id == categoryId) return root;
      }
    }
    return null;
  }

  /// 在分类树中查找指定 ID 的图标键（子类缺失时自动继承一级父节点图标）。
  static String? findIcon(List<CategoryNode> roots, String? categoryId) {
    if (categoryId == null || categoryId.isEmpty) return null;
    for (final root in roots) {
      if (root.id == categoryId) return root.icon;
      for (final child in root.children) {
        if (child.id == categoryId) return child.icon ?? root.icon;
      }
    }
    return null;
  }
}

/// 单笔消费/收入/转账流水模型（对齐后端 `TransactionOut`）。
@immutable
class LedgerTransaction {
  const LedgerTransaction({
    required this.id,
    required this.txType,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.amount,
    required this.currency,
    this.toAmount,
    this.fxRateUsed,
    required this.occurredAt,
    this.note,
    this.tags = const <String>[],
    this.source = 'manual',
    required this.createdAt,
  });

  final String id;
  final String txType;
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final Decimal amount;
  final String currency;
  final Decimal? toAmount;
  final Decimal? fxRateUsed;
  final DateTime occurredAt;
  final String? note;
  final List<String> tags;
  final String source;
  final DateTime createdAt;

  String get sourceLabel => switch (source) {
        'manual' => '手动',
        'csv_alipay' => '支付宝CSV',
        'csv_wechat' => '微信CSV',
        'recurring' => '周期',
        'shortcut' => '快捷',
        'investment_link' => '投资关联',
        'auto_android' => '自动记账',
        _ => source,
      };

  factory LedgerTransaction.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    return LedgerTransaction(
      id: json['id']?.toString() ?? '',
      txType: json['tx_type']?.toString() ?? 'expense',
      accountId: json['account_id']?.toString() ?? '',
      toAccountId: json['to_account_id']?.toString(),
      categoryId: json['category_id']?.toString(),
      amount: MoneyUtils.parse(json['amount']),
      currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
      toAmount:
          json['to_amount'] != null ? MoneyUtils.parse(json['to_amount']) : null,
      fxRateUsed: json['fx_rate_used'] != null
          ? MoneyUtils.parse(json['fx_rate_used'])
          : null,
      occurredAt: _parseLocalDateTime(json['occurred_at']),
      note: json['note']?.toString(),
      tags: rawTags is List
          ? rawTags.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
      source: json['source']?.toString() ?? 'manual',
      createdAt: _parseLocalDateTime(json['created_at']),
    );
  }
}

/// 分页流水响应（对齐后端 `TransactionPageOut`）。
@immutable
class LedgerTransactionPage {
  const LedgerTransactionPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
    this.baseCurrency = 'CNY',
    required this.filteredExpenseBase,
    required this.filteredIncomeBase,
    required this.filteredNetBase,
    this.availableTags = const <String>[],
  });

  final List<LedgerTransaction> items;
  final int total;
  final int page;
  final int pageSize;
  final String baseCurrency;
  final Decimal filteredExpenseBase;
  final Decimal filteredIncomeBase;
  final Decimal filteredNetBase;
  final List<String> availableTags;

  factory LedgerTransactionPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final rawTags = json['available_tags'];
    return LedgerTransactionPage(
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(LedgerTransaction.fromJson)
              .toList(growable: false)
          : const <LedgerTransaction>[],
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: (json['page_size'] as num?)?.toInt() ?? 50,
      baseCurrency: (json['base_currency']?.toString() ?? 'CNY').toUpperCase(),
      filteredExpenseBase: MoneyUtils.parse(json['filtered_expense_base']),
      filteredIncomeBase: MoneyUtils.parse(json['filtered_income_base']),
      filteredNetBase: MoneyUtils.parse(json['filtered_net_base']),
      availableTags: rawTags is List
          ? rawTags.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
    );
  }
}

/// 月度预算模型（对齐后端 `BudgetOut`）。
@immutable
class BudgetItem {
  const BudgetItem({
    required this.id,
    this.categoryId,
    this.categoryName,
    required this.yearMonth,
    required this.amountLimit,
    required this.spentAmount,
    required this.remainingAmount,
    required this.usageRatio,
    this.currency = 'CNY',
  });

  final String id;
  final String? categoryId;
  final String? categoryName;
  final String yearMonth;
  final Decimal amountLimit;
  final Decimal spentAmount;
  final Decimal remainingAmount;
  final Decimal usageRatio;
  final String currency;

  bool get isTotal => categoryId == null;
  String get displayName => categoryName ?? '月度总预算';

  factory BudgetItem.fromJson(Map<String, dynamic> json) => BudgetItem(
        id: json['id']?.toString() ?? '',
        categoryId: json['category_id']?.toString(),
        categoryName: json['category_name']?.toString(),
        yearMonth: json['year_month']?.toString() ?? '',
        amountLimit: MoneyUtils.parse(json['amount_limit']),
        spentAmount: MoneyUtils.parse(json['spent_amount']),
        remainingAmount: MoneyUtils.parse(json['remaining_amount']),
        usageRatio: MoneyUtils.parse(json['usage_ratio']),
        currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
      );
}

/// 周期账单规则模型（对齐后端 `RecurringRuleOut`）。
@immutable
class RecurringRuleItem {
  const RecurringRuleItem({
    required this.id,
    required this.name,
    required this.txType,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.amount,
    this.currency = 'CNY',
    required this.cronExpr,
    required this.nextRunAt,
    this.isActive = true,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String txType;
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final Decimal amount;
  final String currency;
  final String cronExpr;
  final DateTime nextRunAt;
  final bool isActive;
  final DateTime createdAt;

  String get cycleLabel {
    final parts = cronExpr.trim().split(RegExp(r'\s+'));
    if (parts.length != 5) return cronExpr;
    final dom = parts[2];
    final mon = parts[3];
    final dow = parts[4];
    if (dom == '*' && mon == '*' && dow == '*') return '每天';
    if (dom == '*' && mon == '*' && dow != '*') {
      final zh = switch (dow) {
        '0' || '7' => '周日',
        '1' => '周一',
        '2' => '周二',
        '3' => '周三',
        '4' => '周四',
        '5' => '周五',
        '6' => '周六',
        _ => '周($dow)',
      };
      return '每$zh';
    }
    if (mon == '*' && dow == '*' && dom != '*') return '每月$dom日';
    return cronExpr;
  }

  String countdownText([DateTime? now]) {
    if (!isActive) return '已暂停';
    final today = DateRangeFilter.dateOnly(now ?? DateTime.now());
    final target = DateRangeFilter.dateOnly(nextRunAt.toLocal());
    final days = target.difference(today).inDays;
    if (days < 0) return '已到期';
    if (days == 0) return '今日执行';
    if (days == 1) return '明天执行';
    return '$days天后';
  }

  factory RecurringRuleItem.fromJson(Map<String, dynamic> json) =>
      RecurringRuleItem(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        txType: json['tx_type']?.toString() ?? 'expense',
        accountId: json['account_id']?.toString() ?? '',
        toAccountId: json['to_account_id']?.toString(),
        categoryId: json['category_id']?.toString(),
        amount: MoneyUtils.parse(json['amount']),
        currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
        cronExpr: json['cron_expr']?.toString() ?? '0 9 1 * *',
        nextRunAt: _parseLocalDateTime(json['next_run_at']),
        isActive: json['is_active'] != false,
        createdAt: _parseLocalDateTime(json['created_at']),
      );
}

DateTime _parseLocalDateTime(Object? raw) {
  if (raw == null) return DateTime.now();
  return (DateTime.tryParse(raw.toString()) ?? DateTime.now()).toLocal();
}

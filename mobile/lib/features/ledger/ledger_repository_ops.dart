import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';

import '../../core/money/money_utils.dart';
import 'ledger_models.dart';
import 'ledger_repository.dart';

/// 消费账本扩展操作：月度预算、周期账单与 CSV 导入接口。
extension LedgerRepositoryOps on LedgerRepository {
  Future<List<BudgetItem>> fetchBudgets(String yearMonth) {
    return getWithCache<List<BudgetItem>>(
      cacheKey: 'ledger:budgets:$yearMonth',
      request: () => dio.get<List<dynamic>>(
        '/budgets',
        queryParameters: <String, dynamic>{'month': yearMonth},
      ),
      parser: (raw) => raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(BudgetItem.fromJson)
              .toList(growable: false)
          : const <BudgetItem>[],
      fallback: '加载月度预算失败',
    );
  }

  Future<BudgetItem> upsertBudget({
    String? categoryId,
    required String yearMonth,
    required Decimal amountLimit,
    String currency = 'CNY',
  }) {
    return guard(() async {
      final resp = await dio.put<Map<String, dynamic>>(
        '/budgets',
        data: <String, dynamic>{
          'category_id': categoryId,
          'year_month': yearMonth,
          'amount_limit':
              MoneyUtils.toApiString(amountLimit, maxFractionDigits: 2),
          'currency': currency.toUpperCase(),
        },
      );
      await invalidateLedgerCache();
      return BudgetItem.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '保存预算失败');
  }

  Future<void> deleteBudget(String budgetId) {
    return guard(() async {
      await dio.delete<void>('/budgets/$budgetId');
      await invalidateLedgerCache();
    }, fallback: '删除预算失败');
  }

  Future<List<RecurringRuleItem>> fetchRecurringRules() {
    return getWithCache<List<RecurringRuleItem>>(
      cacheKey: 'ledger:recurring',
      request: () => dio.get<List<dynamic>>('/recurring-rules'),
      parser: (raw) => raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(RecurringRuleItem.fromJson)
              .toList(growable: false)
          : const <RecurringRuleItem>[],
      fallback: '加载周期账单失败',
    );
  }

  Future<RecurringRuleItem> createRecurringRule({
    required String name,
    required String txType,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    required Decimal amount,
    String currency = 'CNY',
    required String cronExpr,
    bool isActive = true,
  }) {
    return guard(() async {
      final resp = await dio.post<Map<String, dynamic>>(
        '/recurring-rules',
        data: <String, dynamic>{
          'name': name.trim(),
          'tx_type': txType,
          'account_id': accountId,
          if (txType == 'transfer' && toAccountId != null)
            'to_account_id': toAccountId,
          if (txType != 'transfer' && categoryId != null)
            'category_id': categoryId,
          'amount': MoneyUtils.toApiString(amount, maxFractionDigits: 2),
          'currency': currency.toUpperCase(),
          'cron_expr': cronExpr.trim(),
          'is_active': isActive,
        },
      );
      await invalidateLedgerCache();
      return RecurringRuleItem.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '创建周期账单失败');
  }

  Future<RecurringRuleItem> updateRecurringRule(
    String ruleId, {
    String? name,
    String? txType,
    String? accountId,
    String? toAccountId,
    bool includeToAccountId = false,
    String? categoryId,
    bool includeCategoryId = false,
    Decimal? amount,
    String? currency,
    String? cronExpr,
    bool? isActive,
  }) {
    return guard(() async {
      final body = <String, dynamic>{
        if (name != null) 'name': name.trim(),
        'tx_type': ?txType,
        'account_id': ?accountId,
        if (includeToAccountId || toAccountId != null)
          'to_account_id': toAccountId,
        if (includeCategoryId || categoryId != null) 'category_id': categoryId,
        if (amount != null)
          'amount': MoneyUtils.toApiString(amount, maxFractionDigits: 2),
        if (currency != null) 'currency': currency.toUpperCase(),
        if (cronExpr != null) 'cron_expr': cronExpr.trim(),
        'is_active': ?isActive,
      };
      final resp = await dio.patch<Map<String, dynamic>>(
        '/recurring-rules/$ruleId',
        data: body,
      );
      await invalidateLedgerCache();
      return RecurringRuleItem.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '更新周期账单失败');
  }

  Future<void> deleteRecurringRule(String ruleId) {
    return guard(() async {
      await dio.delete<void>('/recurring-rules/$ruleId');
      await invalidateLedgerCache();
    }, fallback: '删除周期账单失败');
  }

  Future<CsvPreviewResponse> previewCsvImport({
    required List<int> bytes,
    required String filename,
  }) {
    return guard(() async {
      final formData = FormData.fromMap(<String, dynamic>{
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final resp = await dio.post<Map<String, dynamic>>(
        '/transactions/import/preview',
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return CsvPreviewResponse.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
    }, fallback: '解析 CSV 账单失败');
  }

  Future<CsvConfirmResult> confirmCsvImport({
    required List<Map<String, dynamic>> items,
  }) {
    return guard(() async {
      final resp = await dio.post<Map<String, dynamic>>(
        '/transactions/import/confirm',
        data: <String, dynamic>{'items': items},
      );
      await invalidateLedgerCache();
      return CsvConfirmResult.fromJson(resp.data ?? const <String, dynamic>{});
    }, fallback: '导入账单失败');
  }
}

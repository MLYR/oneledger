part of 'ledger_models.dart';

/// CSV 导入预览单条记录（对齐后端 `CsvImportPreviewItem`）。
@immutable
class CsvPreviewItem {
  const CsvPreviewItem({
    required this.rowIndex,
    required this.provider,
    required this.txType,
    required this.amount,
    this.currency = 'CNY',
    required this.occurredAt,
    required this.counterparty,
    required this.itemDesc,
    required this.paymentMethod,
    this.suggestedAccountId,
    this.suggestedCategoryId,
    required this.note,
    this.tags = const <String>[],
    required this.dedupHash,
    this.isDuplicate = false,
    this.isRefund = false,
    this.externalOrderId,
  });

  final int rowIndex;
  final String provider;
  final String txType;
  final Decimal amount;
  final String currency;
  final DateTime occurredAt;
  final String counterparty;
  final String itemDesc;
  final String paymentMethod;
  final String? suggestedAccountId;
  final String? suggestedCategoryId;
  final String note;
  final List<String> tags;
  final String dedupHash;
  final bool isDuplicate;
  final bool isRefund;
  final String? externalOrderId;

  String get source => provider == 'wechat' ? 'csv_wechat' : 'csv_alipay';

  Map<String, dynamic> toConfirmJson({required String fallbackAccountId}) =>
      <String, dynamic>{
        'tx_type': txType,
        'account_id': suggestedAccountId ?? fallbackAccountId,
        'category_id': suggestedCategoryId,
        'amount': MoneyUtils.toApiString(amount),
        'currency': currency,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'note': note,
        'tags': tags,
        'dedup_hash': dedupHash,
        'source': source,
      };

  factory CsvPreviewItem.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    return CsvPreviewItem(
      rowIndex: (json['row_index'] as num?)?.toInt() ?? 0,
      provider: json['provider']?.toString() ?? 'alipay',
      txType: json['tx_type']?.toString() ?? 'expense',
      amount: MoneyUtils.parse(json['amount']),
      currency: (json['currency']?.toString() ?? 'CNY').toUpperCase(),
      occurredAt: _parseLocalDateTime(json['occurred_at']),
      counterparty: json['counterparty']?.toString() ?? '',
      itemDesc: json['item_desc']?.toString() ?? '',
      paymentMethod: json['payment_method']?.toString() ?? '',
      suggestedAccountId: json['suggested_account_id']?.toString(),
      suggestedCategoryId: json['suggested_category_id']?.toString(),
      note: json['note']?.toString() ?? '',
      tags: rawTags is List
          ? rawTags.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
      dedupHash: json['dedup_hash']?.toString() ?? '',
      isDuplicate: json['is_duplicate'] == true,
      isRefund: json['is_refund'] == true,
      externalOrderId: json['external_order_id']?.toString(),
    );
  }
}

/// CSV 导入预览响应（对齐后端 `CsvImportPreviewResponse`）。
@immutable
class CsvPreviewResponse {
  const CsvPreviewResponse({
    required this.provider,
    required this.encoding,
    required this.totalRows,
    required this.parsedCount,
    required this.skippedCount,
    required this.duplicateCount,
    this.skippedReasons = const <String>[],
    required this.items,
  });

  final String provider;
  final String encoding;
  final int totalRows;
  final int parsedCount;
  final int skippedCount;
  final int duplicateCount;
  final List<String> skippedReasons;
  final List<CsvPreviewItem> items;

  String get providerLabel => provider == 'wechat' ? '微信账单' : '支付宝账单';

  factory CsvPreviewResponse.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final rawReasons = json['skipped_reasons'];
    return CsvPreviewResponse(
      provider: json['provider']?.toString() ?? 'alipay',
      encoding: json['encoding']?.toString() ?? 'utf-8',
      totalRows: (json['total_rows'] as num?)?.toInt() ?? 0,
      parsedCount: (json['parsed_count'] as num?)?.toInt() ?? 0,
      skippedCount: (json['skipped_count'] as num?)?.toInt() ?? 0,
      duplicateCount: (json['duplicate_count'] as num?)?.toInt() ?? 0,
      skippedReasons: rawReasons is List
          ? rawReasons.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(CsvPreviewItem.fromJson)
              .toList(growable: false)
          : const <CsvPreviewItem>[],
    );
  }
}

/// CSV 确认导入结果（对齐后端 `CsvImportConfirmResponse`）。
@immutable
class CsvConfirmResult {
  const CsvConfirmResult({
    required this.importedCount,
    required this.skippedDuplicateCount,
    required this.transactionIds,
  });

  final int importedCount;
  final int skippedDuplicateCount;
  final List<String> transactionIds;

  factory CsvConfirmResult.fromJson(Map<String, dynamic> json) {
    final rawIds = json['transaction_ids'];
    return CsvConfirmResult(
      importedCount: (json['imported_count'] as num?)?.toInt() ?? 0,
      skippedDuplicateCount:
          (json['skipped_duplicate_count'] as num?)?.toInt() ?? 0,
      transactionIds: rawIds is List
          ? rawIds.map((e) => e.toString()).toList(growable: false)
          : const <String>[],
    );
  }
}

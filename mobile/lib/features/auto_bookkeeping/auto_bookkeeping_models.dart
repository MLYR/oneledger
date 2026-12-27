import 'dart:convert';

import 'package:decimal/decimal.dart';

import '../../core/money/money_utils.dart';

/// 自动记账采集通道类型。
enum AutoCaptureChannel {
  accessibility('accessibility', '无障碍服务'),
  notification('notification', '通知栏监听'),
  simulation('simulation', '模拟捕获');

  const AutoCaptureChannel(this.wireName, this.displayName);
  final String wireName;
  final String displayName;

  static AutoCaptureChannel fromWire(String? raw) => switch (raw) {
        'accessibility' => AutoCaptureChannel.accessibility,
        'notification' => AutoCaptureChannel.notification,
        'simulation' => AutoCaptureChannel.simulation,
        _ => AutoCaptureChannel.notification,
      };
}

/// 自动记账收支方向。
enum AutoTxDirection {
  expense('expense', '支出'),
  income('income', '收入');

  const AutoTxDirection(this.wireName, this.displayName);
  final String wireName;
  final String displayName;

  static AutoTxDirection fromWire(String? raw) =>
      raw == 'income' ? AutoTxDirection.income : AutoTxDirection.expense;
}

/// 命中规则后的处理动作。
enum AutoRuleAction {
  confirmOverlay('confirm_overlay', '悬浮窗确认'),
  silentAutoSave('silent_auto_save', '白名单直写'),
  recordOnly('record_only', '仅记录');

  const AutoRuleAction(this.wireName, this.displayName);
  final String wireName;
  final String displayName;

  static AutoRuleAction fromWire(String? raw) => switch (raw) {
        'silent_auto_save' => AutoRuleAction.silentAutoSave,
        'record_only' => AutoRuleAction.recordOnly,
        _ => AutoRuleAction.confirmOverlay,
      };
}

/// 捕获记录的最终处理状态。
enum AutoCaptureStatus {
  pendingConfirm('待确认'),
  savedOnline('已入账'),
  queuedOffline('离线暂存'),
  ignored('已忽略'),
  unmatched('未匹配');

  const AutoCaptureStatus(this.displayName);
  final String displayName;
}

/// Android 原生权限与通道可用状态。
class AutoPermissionsState {
  const AutoPermissionsState({
    required this.supported,
    required this.accessibilityEnabled,
    required this.notificationListenerEnabled,
    required this.overlayEnabled,
  });

  const AutoPermissionsState.unsupported()
      : supported = false, accessibilityEnabled = false,
        notificationListenerEnabled = false, overlayEnabled = false;

  const AutoPermissionsState.initial()
      : supported = true, accessibilityEnabled = false,
        notificationListenerEnabled = false, overlayEnabled = false;

  final bool supported;
  final bool accessibilityEnabled;
  final bool notificationListenerEnabled;
  final bool overlayEnabled;

  bool get anyCaptureChannelReady =>
      accessibilityEnabled || notificationListenerEnabled;

  bool get allReady =>
      accessibilityEnabled && notificationListenerEnabled && overlayEnabled;

  factory AutoPermissionsState.fromMap(Map<Object?, Object?>? map) {
    if (map == null) return const AutoPermissionsState.initial();
    return AutoPermissionsState(
      supported: true,
      accessibilityEnabled: map['accessibilityEnabled'] == true,
      notificationListenerEnabled: map['notificationListenerEnabled'] == true,
      overlayEnabled: map['overlayEnabled'] == true,
    );
  }
}

/// 原生或模拟捕获到的单次原始动账事件。
class AutoCaptureEvent {
  const AutoCaptureEvent({
    required this.id, required this.channel, required this.sourceApp,
    required this.packageName, required this.title, required this.rawText,
    required this.txTypeHint, required this.timestamp,
    this.amountHint, this.merchantHint,
  });

  final String id;
  final AutoCaptureChannel channel;
  final String sourceApp;
  final String packageName;
  final String title;
  final String rawText;
  final Decimal? amountHint;
  final String? merchantHint;
  final AutoTxDirection txTypeHint;
  final DateTime timestamp;

  String get sourceAppLabel => switch (sourceApp) {
        'wechat' => '微信支付',
        'alipay' => '支付宝',
        'unionpay' => '云闪付',
        'bank' => '银行通知',
        _ => sourceApp.isEmpty ? '其他来源' : sourceApp,
      };

  factory AutoCaptureEvent.fromMap(Map<Object?, Object?> map) {
    final tsRaw = map['timestampMs'];
    final tsMs = tsRaw is int ? tsRaw : DateTime.now().millisecondsSinceEpoch;
    return AutoCaptureEvent(
      id: map['id']?.toString() ?? 'evt_$tsMs',
      channel: AutoCaptureChannel.fromWire(map['channel']?.toString()),
      sourceApp: map['sourceApp']?.toString() ?? 'other',
      packageName: map['packageName']?.toString() ?? '',
      title: map['title']?.toString() ?? '动账事件',
      rawText: map['rawText']?.toString() ?? '',
      amountHint: MoneyUtils.tryParse(map['amountHint']?.toString()),
      merchantHint: _cleanOptional(map['merchantHint']?.toString()),
      txTypeHint: AutoTxDirection.fromWire(map['txTypeHint']?.toString()),
      timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'channel': channel.wireName,
        'sourceApp': sourceApp,
        'packageName': packageName,
        'title': title,
        'rawText': rawText,
        'amountHint':
            amountHint != null ? MoneyUtils.toApiString(amountHint!) : null,
        'merchantHint': merchantHint,
        'txTypeHint': txTypeHint.wireName,
        'timestampMs': timestamp.millisecondsSinceEpoch,
      };
}

/// 本地 JSON 规则定义（金额上限严格使用 [Decimal] 序列化）。
class AutoRule {
  const AutoRule({
    required this.ruleId,
    required this.name,
    required this.channelFilter,
    required this.sourceAppFilter,
    required this.keywords,
    required this.txType,
    required this.action,
    required this.enabled,
    required this.updatedAt,
    this.excludeKeywords = const <String>[],
    this.maxAmount,
    this.defaultAccountId,
    this.defaultCategoryId,
    this.defaultCategoryName,
    this.noteTemplate,
  });

  final String ruleId;
  final String name;
  final String channelFilter; // 通道过滤：any | accessibility | notification
  final String sourceAppFilter; // 来源过滤：any | wechat | alipay | bank | unionpay
  final List<String> keywords;
  final List<String> excludeKeywords;
  final AutoTxDirection txType;
  final AutoRuleAction action;
  final bool enabled;
  final Decimal? maxAmount;
  final String? defaultAccountId;
  final String? defaultCategoryId;
  final String? defaultCategoryName;
  final String? noteTemplate;
  final DateTime updatedAt;

  String get channelLabel => switch (channelFilter) {
        'accessibility' => '无障碍',
        'notification' => '通知栏',
        _ => '双通道',
      };

  String get sourceAppLabel => switch (sourceAppFilter) {
        'wechat' => '微信',
        'alipay' => '支付宝',
        'bank' => '银行',
        'unionpay' => '云闪付',
        _ => '任意来源',
      };

  AutoRule copyWith({
    String? ruleId, String? name, String? channelFilter,
    String? sourceAppFilter, List<String>? keywords,
    List<String>? excludeKeywords, AutoTxDirection? txType,
    AutoRuleAction? action, bool? enabled, Decimal? maxAmount,
    bool clearMaxAmount = false, String? defaultAccountId,
    String? defaultCategoryId, String? defaultCategoryName,
    String? noteTemplate, DateTime? updatedAt,
  }) =>
      AutoRule(
        ruleId: ruleId ?? this.ruleId, name: name ?? this.name,
        channelFilter: channelFilter ?? this.channelFilter,
        sourceAppFilter: sourceAppFilter ?? this.sourceAppFilter,
        keywords: keywords ?? this.keywords,
        excludeKeywords: excludeKeywords ?? this.excludeKeywords,
        txType: txType ?? this.txType, action: action ?? this.action,
        enabled: enabled ?? this.enabled,
        maxAmount: clearMaxAmount ? null : (maxAmount ?? this.maxAmount),
        defaultAccountId: defaultAccountId ?? this.defaultAccountId,
        defaultCategoryId: defaultCategoryId ?? this.defaultCategoryId,
        defaultCategoryName: defaultCategoryName ?? this.defaultCategoryName,
        noteTemplate: noteTemplate ?? this.noteTemplate,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'rule_id': ruleId,
        'name': name,
        'channel_filter': channelFilter,
        'source_app_filter': sourceAppFilter,
        'keywords': keywords,
        'exclude_keywords': excludeKeywords,
        'tx_type': txType.wireName,
        'action': action.wireName,
        'enabled': enabled,
        'max_amount': maxAmount != null
            ? MoneyUtils.toApiString(maxAmount!, maxFractionDigits: 2)
            : null,
        'default_account_id': defaultAccountId,
        'default_category_id': defaultCategoryId,
        'default_category_name': defaultCategoryName,
        'note_template': noteTemplate,
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  String toRuleJsonString() => jsonEncode(toJson());

  factory AutoRule.fromJson(Map<String, dynamic> json) {
    final updatedRaw = json['updated_at']?.toString();
    return AutoRule(
      ruleId: json['rule_id']?.toString() ?? 'rule_unknown',
      name: json['name']?.toString() ?? '未命名规则',
      channelFilter: json['channel_filter']?.toString() ?? 'any',
      sourceAppFilter: json['source_app_filter']?.toString() ?? 'any',
      keywords: _stringList(json['keywords']),
      excludeKeywords: _stringList(json['exclude_keywords']),
      txType: AutoTxDirection.fromWire(json['tx_type']?.toString()),
      action: AutoRuleAction.fromWire(json['action']?.toString()),
      enabled: json['enabled'] != false,
      maxAmount: MoneyUtils.tryParse(json['max_amount']?.toString()),
      defaultAccountId: _cleanOptional(json['default_account_id']?.toString()),
      defaultCategoryId: _cleanOptional(json['default_category_id']?.toString()),
      defaultCategoryName:
          _cleanOptional(json['default_category_name']?.toString()),
      noteTemplate: _cleanOptional(json['note_template']?.toString()),
      updatedAt: (updatedRaw != null ? DateTime.tryParse(updatedRaw) : null) ??
          DateTime.now(),
    );
  }

  factory AutoRule.fromRuleJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('规则 JSON 格式无效');
    }
    return AutoRule.fromJson(decoded);
  }
}

/// 规则匹配并解析后的待入账草稿。
class AutoParsedDraft {
  const AutoParsedDraft({
    required this.eventId, required this.ruleId, required this.ruleName,
    required this.txType, required this.amount, required this.merchant,
    required this.note, required this.sourceApp, required this.channel,
    required this.action, required this.occurredAt, required this.source,
    this.accountId, this.categoryId, this.categoryName,
  });

  final String eventId;
  final String ruleId;
  final String ruleName;
  final AutoTxDirection txType;
  final Decimal amount;
  final String? merchant;
  final String note;
  final String sourceApp;
  final AutoCaptureChannel channel;
  final AutoRuleAction action;
  final String? accountId;
  final String? categoryId;
  final String? categoryName;
  final DateTime occurredAt;
  final String source;

  String get displayAmount => MoneyUtils.formatCurrency(amount);

  Map<String, dynamic> toTransactionPayload({
    required String resolvedAccountId,
  }) =>
      <String, dynamic>{
        'tx_type': txType.wireName,
        'account_id': resolvedAccountId,
        if (categoryId != null && categoryId!.isNotEmpty)
          'category_id': categoryId,
        'amount': MoneyUtils.toApiString(amount, maxFractionDigits: 2),
        'currency': 'CNY',
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'note': note,
        'tags': <String>['自动记账', sourceApp],
        'source': source,
      };
}

/// 界面展示的最近捕获处理记录。
class AutoCaptureRecord {
  const AutoCaptureRecord({
    required this.event,
    required this.status,
    required this.handledAt,
    this.draft,
    this.message,
  });

  final AutoCaptureEvent event;
  final AutoParsedDraft? draft;
  final AutoCaptureStatus status;
  final String? message;
  final DateTime handledAt;

  AutoCaptureRecord copyWith({
    AutoCaptureStatus? status,
    String? message,
    AutoParsedDraft? draft,
    DateTime? handledAt,
  }) =>
      AutoCaptureRecord(
        event: event,
        draft: draft ?? this.draft,
        status: status ?? this.status,
        message: message ?? this.message,
        handledAt: handledAt ?? this.handledAt,
      );
}

List<String> _stringList(Object? raw) => raw is List
    ? raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
    : const <String>[];

String? _cleanOptional(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

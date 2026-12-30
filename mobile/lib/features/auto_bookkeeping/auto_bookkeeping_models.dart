import 'dart:convert';

import 'package:decimal/decimal.dart';

import '../../core/money/money_utils.dart';

export 'auto_bookkeeping_extra_models.dart';

/// 自动记账采集通道类型（无障碍、通知栏、截屏 OCR 与模拟测试）。
enum AutoCaptureChannel {
  accessibility('accessibility', '无障碍服务'),
  notification('notification', '通知栏监听'),
  ocr('ocr', '截屏 OCR'),
  simulation('simulation', '模拟捕获');

  const AutoCaptureChannel(this.wireName, this.displayName);
  final String wireName;
  final String displayName;

  static AutoCaptureChannel fromWire(String? raw) => switch (raw) {
        'accessibility' => AutoCaptureChannel.accessibility,
        'notification' => AutoCaptureChannel.notification,
        'ocr' => AutoCaptureChannel.ocr,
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

/// 捕获记录的处理状态。
enum AutoCaptureStatus {
  pendingConfirm('待确认'),
  savedOnline('已入账'),
  queuedOffline('离线暂存'),
  ignored('已忽略'),
  unmatched('未匹配');

  const AutoCaptureStatus(this.displayName);
  final String displayName;

  static AutoCaptureStatus fromNative(String? raw) => switch (raw) {
        'saved_online' => AutoCaptureStatus.savedOnline,
        'queued_native' || 'queued_offline' => AutoCaptureStatus.queuedOffline,
        'ignored' => AutoCaptureStatus.ignored,
        'unmatched' => AutoCaptureStatus.unmatched,
        _ => AutoCaptureStatus.pendingConfirm,
      };
}

/// Android 原生权限、通知与保活状态。
class AutoPermissionsState {
  const AutoPermissionsState({
    required this.supported,
    required this.accessibilityEnabled,
    required this.notificationListenerEnabled,
    required this.overlayEnabled,
    this.notificationsEnabled = false,
    this.batteryOptimizedIgnored = false,
    this.floatingBallRunning = false,
  });

  const AutoPermissionsState.unsupported()
      : supported = false, accessibilityEnabled = false,
        notificationListenerEnabled = false, overlayEnabled = false,
        notificationsEnabled = false, batteryOptimizedIgnored = false,
        floatingBallRunning = false;

  const AutoPermissionsState.initial()
      : supported = true, accessibilityEnabled = false,
        notificationListenerEnabled = false, overlayEnabled = false,
        notificationsEnabled = false, batteryOptimizedIgnored = false,
        floatingBallRunning = false;

  final bool supported;
  final bool accessibilityEnabled;
  final bool notificationListenerEnabled;
  final bool overlayEnabled;
  final bool notificationsEnabled;
  final bool batteryOptimizedIgnored;
  final bool floatingBallRunning;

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
      notificationsEnabled: map['notificationsEnabled'] == true,
      batteryOptimizedIgnored: map['batteryOptimizedIgnored'] == true,
      floatingBallRunning: map['floatingBallRunning'] == true,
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
        'meituan' => '美团',
        'jd' => '京东',
        'taobao' => '淘宝/天猫',
        'pdd' => '拼多多',
        'douyin' => '抖音',
        _ => sourceApp.isEmpty ? '其他来源' : sourceApp,
      };

  factory AutoCaptureEvent.fromMap(Map<Object?, Object?> map) {
    final tsRaw = map['timestampMs'] ?? map['occurredAtMs'];
    final tsMs = tsRaw is int ? tsRaw : DateTime.now().millisecondsSinceEpoch;
    return AutoCaptureEvent(
      id: (map['id'] ?? map['eventId'])?.toString() ?? 'evt_$tsMs',
      channel: AutoCaptureChannel.fromWire(map['channel']?.toString()),
      sourceApp: map['sourceApp']?.toString() ?? 'other',
      packageName: map['packageName']?.toString() ?? '',
      title: map['title']?.toString() ?? '动账事件',
      rawText: map['rawText']?.toString() ?? '',
      amountHint: MoneyUtils.tryParse((map['amountHint'] ?? map['amount'])?.toString()),
      merchantHint: _cleanOptional((map['merchantHint'] ?? map['merchant'])?.toString()),
      txTypeHint: AutoTxDirection.fromWire((map['txTypeHint'] ?? map['txType'])?.toString()),
      timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
    );
  }
}

/// 本地 JSON 规则定义（金额上限严格使用 [Decimal] 序列化）。
class AutoRule {
  const AutoRule({
    required this.ruleId, required this.name, required this.channelFilter,
    required this.sourceAppFilter, required this.keywords, required this.txType,
    required this.action, required this.enabled, required this.updatedAt,
    this.excludeKeywords = const <String>[], this.maxAmount,
    this.defaultAccountId, this.defaultCategoryId, this.defaultCategoryName,
    this.noteTemplate,
  });

  final String ruleId;
  final String name;
  final String channelFilter; // any | accessibility | notification | ocr
  final String sourceAppFilter; // any | wechat | alipay | bank | unionpay | meituan | jd | taobao | pdd | douyin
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
        'ocr' => '截屏 OCR',
        _ => '全通道',
      };

  String get sourceAppLabel => switch (sourceAppFilter) {
        'wechat' => '微信',
        'alipay' => '支付宝',
        'bank' => '银行',
        'unionpay' => '云闪付',
        'meituan' => '美团',
        'jd' => '京东',
        'taobao' => '淘宝/天猫',
        'pdd' => '拼多多',
        'douyin' => '抖音',
        _ => '任意来源',
      };

  AutoRule copyWith({
    String? ruleId, String? name, String? channelFilter,
    String? sourceAppFilter, List<String>? keywords,
    List<String>? excludeKeywords, AutoTxDirection? txType,
    AutoRuleAction? action, bool? enabled, Decimal? maxAmount,
    bool clearMaxAmount = false, String? defaultAccountId,
    bool clearDefaultAccount = false, String? defaultCategoryId,
    bool clearDefaultCategory = false, String? defaultCategoryName,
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
        defaultAccountId: clearDefaultAccount ? null : (defaultAccountId ?? this.defaultAccountId),
        defaultCategoryId: clearDefaultCategory ? null : (defaultCategoryId ?? this.defaultCategoryId),
        defaultCategoryName: clearDefaultCategory ? null : (defaultCategoryName ?? this.defaultCategoryName),
        noteTemplate: noteTemplate ?? this.noteTemplate,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'rule_id': ruleId, 'name': name,
        'channel_filter': channelFilter, 'source_app_filter': sourceAppFilter,
        'keywords': keywords, 'exclude_keywords': excludeKeywords,
        'tx_type': txType.wireName, 'action': action.wireName,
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
      defaultCategoryName: _cleanOptional(json['default_category_name']?.toString()),
      noteTemplate: _cleanOptional(json['note_template']?.toString()),
      updatedAt: (updatedRaw != null ? DateTime.tryParse(updatedRaw) : null) ?? DateTime.now(),
    );
  }

  factory AutoRule.fromRuleJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) throw const FormatException('规则 JSON 格式无效');
    return AutoRule.fromJson(decoded);
  }
}

/// 规则匹配并完成账户/分类推导后的待确认或待入账草稿。
class AutoParsedDraft {
  const AutoParsedDraft({
    required this.eventId, required this.ruleId, required this.ruleName,
    required this.txType, required this.amount, required this.merchant,
    required this.note, required this.sourceApp, required this.channel,
    required this.action, required this.occurredAt, required this.source,
    this.idempotencyKey, this.accountId, this.accountName,
    this.categoryId, this.categoryName, this.paymentMethod,
    this.isPossibleDuplicate = false, this.duplicateHint,
  });

  final String eventId;
  final String? idempotencyKey;
  final String ruleId;
  final String ruleName;
  final AutoTxDirection txType;
  final Decimal amount;
  final String? merchant;
  final String? paymentMethod;
  final String note;
  final String sourceApp;
  final AutoCaptureChannel channel;
  final AutoRuleAction action;
  final String? accountId;
  final String? accountName;
  final String? categoryId;
  final String? categoryName;
  final DateTime occurredAt;
  final String source;
  final bool isPossibleDuplicate;
  final String? duplicateHint;

  String get displayAmount => MoneyUtils.formatCurrency(amount);

  factory AutoParsedDraft.fromNativeMap(Map<Object?, Object?> map) {
    final tsRaw = map['occurredAtMs'] ?? map['timestampMs'];
    final tsMs = tsRaw is int ? tsRaw : DateTime.now().millisecondsSinceEpoch;
    return AutoParsedDraft(
      eventId: (map['eventId'] ?? map['id'])?.toString() ?? 'evt_$tsMs',
      idempotencyKey: _cleanOptional(map['idempotencyKey']?.toString()),
      ruleId: map['ruleId']?.toString() ?? 'native_rule',
      ruleName: map['ruleName']?.toString() ?? '原生规则',
      txType: AutoTxDirection.fromWire(map['txType']?.toString()),
      amount: MoneyUtils.tryParse(map['amount']?.toString()) ?? Decimal.zero,
      merchant: _cleanOptional(map['merchant']?.toString()),
      paymentMethod: _cleanOptional(map['paymentMethod']?.toString()),
      note: map['note']?.toString() ?? '',
      sourceApp: map['sourceAppLabel']?.toString() ?? map['sourceApp']?.toString() ?? '其他来源',
      channel: AutoCaptureChannel.fromWire(map['channel']?.toString()),
      action: AutoRuleAction.fromWire(map['action']?.toString()),
      accountId: _cleanOptional(map['accountId']?.toString()),
      accountName: _cleanOptional(map['accountName']?.toString()),
      categoryId: _cleanOptional(map['categoryId']?.toString()),
      categoryName: _cleanOptional(map['categoryName']?.toString()),
      occurredAt: DateTime.fromMillisecondsSinceEpoch(tsMs),
      source: map['source']?.toString() ?? 'auto_rule',
      isPossibleDuplicate: map['isPossibleDuplicate'] == true,
      duplicateHint: _cleanOptional(map['duplicateHint']?.toString()),
    );
  }
}

/// 界面展示的最近捕获处理记录。
class AutoCaptureRecord {
  const AutoCaptureRecord({
    required this.event, required this.status, required this.handledAt,
    this.draft, this.message,
  });

  final AutoCaptureEvent event;
  final AutoParsedDraft? draft;
  final AutoCaptureStatus status;
  final String? message;
  final DateTime handledAt;

  AutoCaptureRecord copyWith({
    AutoCaptureStatus? status, String? message,
    AutoParsedDraft? draft, DateTime? handledAt,
  }) =>
      AutoCaptureRecord(
        event: event, draft: draft ?? this.draft,
        status: status ?? this.status, message: message ?? this.message,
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

import 'dart:convert';

import 'package:decimal/decimal.dart';

import '../../core/money/money_utils.dart';
import 'auto_bookkeeping_models.dart';

/// 本地自动记账规则引擎（纯 [Decimal] 解析、匹配与旧预置迁移，零 `double` 运算）。
class AutoRuleEngine {
  const AutoRuleEngine._();

  static final RegExp _anchoredAmountPattern = RegExp(
    r'(?:¥|￥|RMB|CNY|人民币|金额|实付|支付|付款|扣款|消费|收款|到账|入账|退款)\s*[:：]?\s*([0-9]{1,9}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  static final RegExp _yuanAmountPattern = RegExp(
    r'([0-9]{1,9}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?)\s*元',
  );
  static final RegExp _decimalAmountPattern = RegExp(
    r'([0-9]{1,9}(?:,[0-9]{3})*\.[0-9]{2})',
  );
  static final List<RegExp> _merchantPatterns = <RegExp>[
    RegExp(r'向([^\s，,。；;：:]{1,24}?)(?:付款|支付|转账)'),
    RegExp(r'在([^\s，,。；;：:]{1,24}?)(?:消费|支付|下单)'),
    RegExp(r'(?:商户|收款方|交易对象)\s*[:：]\s*([^\n，,。；;]{1,24})'),
  ];
  static const List<String> _incomeKeywords = <String>[
    '收款', '到账', '入账', '退款', '转入', '返现', '收益', '收入',
  ];
  static const List<String> _expenseKeywords = <String>[
    '付款', '支付', '扣款', '消费', '支出', '转出', '实付', '下单',
  ];
  static const List<String> _directionNoisePhrases = <String>[
    '微信支付收款助手', '微信支付', '支付宝', '收款方', '付款方', '收款码', '付款码',
  ];

  /// 预置默认规则集：全部主流渠道放开为 `any` 全通道，修复旧版微信/支付宝通道错配问题。
  static List<AutoRule> defaultRules({DateTime? now}) {
    final ts = now ?? DateTime.now();
    return <AutoRule>[
      AutoRule(
        ruleId: 'preset_meituan_whitelist',
        name: '美团外卖小额白名单',
        channelFilter: 'any',
        sourceAppFilter: 'any',
        keywords: const <String>['美团', '外卖'],
        excludeKeywords: const <String>['退款', '取消'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.silentAutoSave,
        enabled: false,
        maxAmount: Decimal.parse('50.00'),
        defaultCategoryName: '餐饮外卖',
        noteTemplate: '美团外卖自动记账',
        updatedAt: ts,
      ),
      AutoRule(
        ruleId: 'preset_wechat_pay',
        name: '微信支付全通道识别',
        channelFilter: 'any',
        sourceAppFilter: 'wechat',
        keywords: const <String>[],
        excludeKeywords: const <String>['验证码', '动态码'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.confirmOverlay,
        enabled: true,
        updatedAt: ts,
      ),
      AutoRule(
        ruleId: 'preset_alipay_page',
        name: '支付宝全通道识别',
        channelFilter: 'any',
        sourceAppFilter: 'alipay',
        keywords: const <String>[],
        excludeKeywords: const <String>['验证码', '动态码'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.confirmOverlay,
        enabled: true,
        updatedAt: ts,
      ),
      AutoRule(
        ruleId: 'preset_bank_unionpay',
        name: '招行/云闪付/银行通知',
        channelFilter: 'notification',
        sourceAppFilter: 'any',
        keywords: const <String>[
          '招商银行', '招行', '工商银行', '建设银行', '农业银行', '中国银行', '交通银行',
          '云闪付', '信用卡', '借记卡', '扣款', '消费', '到账', '入账', '退款',
        ],
        excludeKeywords: const <String>['验证码', '动态码'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.confirmOverlay,
        enabled: true,
        updatedAt: ts,
      ),
      AutoRule(
        ruleId: 'preset_ecommerce_pay',
        name: '电商/外卖订单识别',
        channelFilter: 'any',
        sourceAppFilter: 'any',
        keywords: const <String>['美团', '京东', '淘宝', '天猫', '拼多多', '抖音'],
        excludeKeywords: const <String>['验证码', '动态码'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.confirmOverlay,
        enabled: true,
        updatedAt: ts,
      ),
      AutoRule(
        ruleId: 'preset_ocr_capture',
        name: '截屏离线 OCR 记账',
        channelFilter: 'ocr',
        sourceAppFilter: 'any',
        keywords: const <String>[],
        excludeKeywords: const <String>['验证码', '动态码'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.confirmOverlay,
        enabled: true,
        updatedAt: ts,
      ),
    ];
  }

  /// 幂等迁移老版本 SQLite 中被错误限定单通道的预置规则，并补齐电商/OCR 新预置规则。
  static ({List<AutoRule> rules, bool changed}) migrateLegacyPresets(
    List<AutoRule> existing, {
    DateTime? now,
  }) {
    var changed = false;
    final defaultsById = <String, AutoRule>{
      for (final r in defaultRules(now: now)) r.ruleId: r,
    };
    final result = <AutoRule>[];
    final seenIds = <String>{};

    for (final rule in existing) {
      seenIds.add(rule.ruleId);
      if (rule.ruleId == 'preset_wechat_pay' &&
          (rule.channelFilter == 'notification' || rule.keywords.isNotEmpty)) {
        result.add(
          rule.copyWith(
            name: defaultsById['preset_wechat_pay']!.name,
            channelFilter: 'any',
            keywords: const <String>[],
            excludeKeywords: defaultsById['preset_wechat_pay']!.excludeKeywords,
          ),
        );
        changed = true;
      } else if (rule.ruleId == 'preset_alipay_page' &&
          (rule.channelFilter == 'accessibility' || rule.keywords.isNotEmpty)) {
        result.add(
          rule.copyWith(
            name: defaultsById['preset_alipay_page']!.name,
            channelFilter: 'any',
            keywords: const <String>[],
            excludeKeywords: defaultsById['preset_alipay_page']!.excludeKeywords,
          ),
        );
        changed = true;
      } else if (rule.ruleId == 'preset_bank_unionpay' && rule.channelFilter == 'any') {
        result.add(
          rule.copyWith(
            channelFilter: 'notification',
            keywords: defaultsById['preset_bank_unionpay']!.keywords,
          ),
        );
        changed = true;
      } else {
        result.add(rule);
      }
    }

    for (final id in const <String>['preset_ecommerce_pay', 'preset_ocr_capture']) {
      if (!seenIds.contains(id)) {
        result.add(defaultsById[id]!);
        changed = true;
      }
    }
    return (rules: result, changed: changed);
  }

  /// 使用正则提取首个正数 [Decimal] 金额。
  static Decimal? extractAmount(String text) {
    for (final pattern in <RegExp>[_anchoredAmountPattern, _yuanAmountPattern, _decimalAmountPattern]) {
      final raw = pattern.firstMatch(text)?.group(1);
      if (raw == null) continue;
      final parsed = MoneyUtils.tryParse(raw);
      if (parsed != null && parsed > Decimal.zero) return MoneyUtils.roundHalfUp(parsed, 2);
    }
    return null;
  }

  /// 判定收支方向（剥离渠道/角色噪声词）。
  static AutoTxDirection detectDirection(
    String text, {
    AutoTxDirection fallback = AutoTxDirection.expense,
  }) {
    var cleaned = text;
    for (final phrase in _directionNoisePhrases) {
      cleaned = cleaned.replaceAll(phrase, '');
    }
    final hasIncome = _incomeKeywords.any(cleaned.contains);
    final hasExpense = _expenseKeywords.any(cleaned.contains);
    if (hasIncome && !hasExpense) return AutoTxDirection.income;
    if (hasExpense && !hasIncome) return AutoTxDirection.expense;
    return fallback;
  }

  /// 提取商户简称（优先采用原生提示）。
  static String? extractMerchant(String text, {String? hint}) {
    final cleanHint = hint?.trim();
    if (cleanHint != null && cleanHint.isNotEmpty) {
      return cleanHint.length > 40 ? cleanHint.substring(0, 40) : cleanHint;
    }
    for (final pattern in _merchantPatterns) {
      final value = pattern.firstMatch(text)?.group(1)?.trim();
      if (value != null && value.isNotEmpty) {
        return value.length > 40 ? value.substring(0, 40) : value;
      }
    }
    return null;
  }

  /// 将捕获事件与本地规则列表匹配（白名单静默直写 > 悬浮窗确认 > 仅记录）。
  static AutoParsedDraft? matchEvent(AutoCaptureEvent event, List<AutoRule> rules) {
    final combined = '${event.title} ${event.rawText}'.trim();
    final amount = event.amountHint ?? extractAmount(combined);
    if (amount == null || amount <= Decimal.zero) return null;

    final sorted = rules.where((r) => r.enabled).toList()
      // 先按动作优先级，再按来源应用/渠道特异度排序，避免泛化银行/电商规则抢先命中指定 App 规则。
      ..sort((a, b) {
        final actionCmp = _actionPriority(a.action).compareTo(_actionPriority(b.action));
        if (actionCmp != 0) return actionCmp;
        final appCmp = (a.sourceAppFilter == 'any' ? 1 : 0).compareTo(b.sourceAppFilter == 'any' ? 1 : 0);
        if (appCmp != 0) return appCmp;
        return (a.channelFilter == 'any' ? 1 : 0).compareTo(b.channelFilter == 'any' ? 1 : 0);
      });

    for (final rule in sorted) {
      if (event.channel != AutoCaptureChannel.simulation &&
          rule.channelFilter != 'any' &&
          rule.channelFilter != event.channel.wireName) {
        continue;
      }
      if (rule.sourceAppFilter != 'any' && rule.sourceAppFilter != event.sourceApp) {
        continue;
      }
      if (rule.excludeKeywords.any(combined.contains)) continue;
      if (rule.keywords.isNotEmpty && !rule.keywords.any(combined.contains)) continue;
      if (rule.maxAmount != null && amount > rule.maxAmount!) continue;

      final direction = detectDirection(
        combined,
        fallback: event.txTypeHint == AutoTxDirection.income
            ? AutoTxDirection.income
            : rule.txType,
      );
      final merchant = extractMerchant(combined, hint: event.merchantHint);
      final note = merchant != null && merchant.isNotEmpty
          ? '${event.sourceAppLabel} · $merchant'
          : (rule.noteTemplate?.trim().isNotEmpty == true
              ? rule.noteTemplate!.trim()
              : '${event.sourceAppLabel}自动识别');
      final source = switch (event.sourceApp) {
        'wechat' => 'auto_wechat',
        'alipay' => 'auto_alipay',
        'unionpay' => 'auto_unionpay',
        'bank' => 'auto_bank',
        _ => event.channel == AutoCaptureChannel.ocr ? 'auto_ocr' : 'auto_rule',
      };
      return AutoParsedDraft(
        eventId: event.id,
        ruleId: rule.ruleId,
        ruleName: rule.name,
        txType: direction,
        amount: MoneyUtils.roundHalfUp(amount, 2),
        merchant: merchant,
        note: note,
        sourceApp: event.sourceAppLabel,
        channel: event.channel,
        action: rule.action,
        accountId: rule.defaultAccountId,
        categoryId: rule.defaultCategoryId,
        categoryName: rule.defaultCategoryName,
        occurredAt: event.timestamp,
        source: source,
      );
    }
    return null;
  }

  /// 构造一键测试使用的微信支付 ¥38.50 模拟事件。
  static AutoCaptureEvent buildSimulatedWechatEvent({DateTime? now}) {
    final ts = now ?? DateTime.now();
    return AutoCaptureEvent(
      id: 'sim_wechat_${ts.microsecondsSinceEpoch}',
      channel: AutoCaptureChannel.simulation,
      sourceApp: 'wechat',
      packageName: 'com.tencent.mm',
      title: '微信支付凭证',
      rawText: '微信支付：你已向星巴克咖啡付款 ¥38.50，零钱扣款成功',
      amountHint: Decimal.parse('38.50'),
      merchantHint: '星巴克咖啡',
      txTypeHint: AutoTxDirection.expense,
      timestamp: ts,
    );
  }

  static String exportRulesJson(List<AutoRule> rules) =>
      jsonEncode(rules.map((r) => r.toJson()).toList());

  static List<AutoRule> importRulesJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List) throw const FormatException('规则导出 JSON 必须为数组');
    return decoded.whereType<Map<String, dynamic>>().map(AutoRule.fromJson).toList();
  }

  static int _actionPriority(AutoRuleAction action) => switch (action) {
        AutoRuleAction.silentAutoSave => 0,
        AutoRuleAction.confirmOverlay => 1,
        AutoRuleAction.recordOnly => 2,
      };
}

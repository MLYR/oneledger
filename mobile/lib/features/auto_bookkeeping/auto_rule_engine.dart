import 'dart:convert';

import 'package:decimal/decimal.dart';

import '../../core/money/money_utils.dart';
import 'auto_bookkeeping_models.dart';

/// 本地自动记账规则引擎（纯 [Decimal] 解析与匹配，零 `double` 运算）。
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
    '收款',
    '到账',
    '入账',
    '退款',
    '转入',
    '返现',
    '收益',
    '收入',
  ];

  static const List<String> _expenseKeywords = <String>[
    '付款',
    '支付',
    '扣款',
    '消费',
    '支出',
    '转出',
    '实付',
    '下单',
  ];

  /// 预置默认规则集（含美团外卖小额白名单，默认关闭）。
  static List<AutoRule> defaultRules({DateTime? now}) {
    final timestamp = now ?? DateTime.now();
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
        updatedAt: timestamp,
      ),
      AutoRule(
        ruleId: 'preset_wechat_pay',
        name: '微信支付扣款通知',
        channelFilter: 'notification',
        sourceAppFilter: 'wechat',
        keywords: const <String>['微信支付', '付款', '支付成功', '扣款', '消费'],
        excludeKeywords: const <String>['验证码', '密码'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.confirmOverlay,
        enabled: true,
        updatedAt: timestamp,
      ),
      AutoRule(
        ruleId: 'preset_alipay_page',
        name: '支付宝动账页面识别',
        channelFilter: 'accessibility',
        sourceAppFilter: 'alipay',
        keywords: const <String>['支付成功', '付款成功', '已支付', '向商家付款', '转账成功'],
        excludeKeywords: const <String>['验证码', '密码'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.confirmOverlay,
        enabled: true,
        updatedAt: timestamp,
      ),
      AutoRule(
        ruleId: 'preset_bank_unionpay',
        name: '招行/云闪付短信通知',
        channelFilter: 'notification',
        sourceAppFilter: 'any',
        keywords: const <String>[
          '招商银行',
          '招行',
          '云闪付',
          '信用卡',
          '借记卡',
          '扣款',
          '消费',
          '到账',
        ],
        excludeKeywords: const <String>['验证码', '动态码', '密码'],
        txType: AutoTxDirection.expense,
        action: AutoRuleAction.confirmOverlay,
        enabled: true,
        updatedAt: timestamp,
      ),
    ];
  }

  /// 使用正则提取首个正数 [Decimal] 金额（优先匹配带币种/业务前缀的金额）。
  static Decimal? extractAmount(String text) {
    final patterns = <RegExp>[
      _anchoredAmountPattern,
      _yuanAmountPattern,
      _decimalAmountPattern,
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      final raw = match?.group(1);
      if (raw == null) continue;
      final parsed = MoneyUtils.tryParse(raw);
      if (parsed != null && parsed > Decimal.zero) {
        return MoneyUtils.roundHalfUp(parsed, 2);
      }
    }
    return null;
  }

  // 判定方向前先剔除含「收款」「付款」子串的应用名与字段标签，防把微信/支付宝付款误判为收入。
  static const List<String> _directionNoisePhrases = <String>[
    '微信支付收款助手',
    '微信支付',
    '支付宝',
    '收款方',
    '付款方',
    '收款码',
    '付款码',
  ];

  /// 根据动账关键词判断收支方向（先剔除含同名子串的应用名与标签词）。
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
    // 仅当单侧方向词明确出现时覆盖 fallback，双侧并存时保守沿用提示方向。
    if (hasIncome && !hasExpense) return AutoTxDirection.income;
    if (hasExpense && !hasIncome) return AutoTxDirection.expense;
    return fallback;
  }

  /// 提取商户简称（优先采用原生给出的提示）。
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

  /// 将捕获事件与本地规则列表匹配，优先命中已启用的白名单规则。
  static AutoParsedDraft? matchEvent(
    AutoCaptureEvent event,
    List<AutoRule> rules,
  ) {
    final combined = '${event.title} ${event.rawText}'.trim();
    final amount = event.amountHint ?? extractAmount(combined);
    if (amount == null || amount <= Decimal.zero) return null;

    final sortedRules = rules.where((r) => r.enabled).toList()
      ..sort((a, b) => _actionPriority(a.action).compareTo(_actionPriority(b.action)));

    for (final rule in sortedRules) {
      if (!_matchesChannel(rule, event.channel)) continue;
      if (!_matchesSourceApp(rule, event.sourceApp)) continue;
      if (rule.excludeKeywords.any(combined.contains)) continue;
      if (rule.keywords.isNotEmpty && !rule.keywords.any(combined.contains)) {
        continue;
      }
      if (rule.maxAmount != null && amount > rule.maxAmount!) continue;

      final direction = detectDirection(
        combined,
        fallback: event.txTypeHint == AutoTxDirection.income
            ? AutoTxDirection.income
            : rule.txType,
      );
      final merchant = extractMerchant(combined, hint: event.merchantHint);
      final note = _buildNote(rule: rule, event: event, merchant: merchant);
      final source = switch (event.sourceApp) {
        'wechat' => 'auto_wechat',
        'alipay' => 'auto_alipay',
        'unionpay' => 'auto_unionpay',
        'bank' => 'auto_bank',
        _ => 'auto_rule',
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

  /// 导出规则列表为标准 JSON 字符串。
  static String exportRulesJson(List<AutoRule> rules) {
    return jsonEncode(rules.map((r) => r.toJson()).toList());
  }

  /// 从 JSON 字符串反序列化规则列表。
  static List<AutoRule> importRulesJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List) {
      throw const FormatException('规则导出 JSON 必须为数组');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(AutoRule.fromJson)
        .toList();
  }

  // 规则匹配优先级：白名单静默直写 > 悬浮窗确认 > 仅记录。
  static int _actionPriority(AutoRuleAction action) {
    return switch (action) {
      AutoRuleAction.silentAutoSave => 0,
      AutoRuleAction.confirmOverlay => 1,
      AutoRuleAction.recordOnly => 2,
    };
  }

  static bool _matchesChannel(AutoRule rule, AutoCaptureChannel channel) {
    // 模拟事件用于全链路验收，允许穿透通道过滤命中所有已启用规则。
    if (channel == AutoCaptureChannel.simulation) return true;
    if (rule.channelFilter == 'any') return true;
    return rule.channelFilter == channel.wireName;
  }

  static bool _matchesSourceApp(AutoRule rule, String sourceApp) {
    if (rule.sourceAppFilter == 'any') return true;
    return rule.sourceAppFilter == sourceApp;
  }

  static String _buildNote({
    required AutoRule rule,
    required AutoCaptureEvent event,
    required String? merchant,
  }) {
    if (merchant != null && merchant.isNotEmpty) {
      return '${event.sourceAppLabel} · $merchant';
    }
    final template = rule.noteTemplate?.trim();
    if (template != null && template.isNotEmpty) {
      return template;
    }
    return '${event.sourceAppLabel}自动识别';
  }
}
